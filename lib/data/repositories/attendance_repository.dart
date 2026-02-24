import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../services/whatsapp_service.dart';
import './audit_log_repository.dart';

class AttendanceRepository {
  final _supabase = Supabase.instance.client;
  static bool _nightlyAbsentsProcessed = false;

  Future<Position> getCurrentPosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled.');
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permissions are denied');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permissions are permanently denied.');
    }

    return await Geolocator.getCurrentPosition();
  }

  Future<bool> isWithinGeofence(Position pos, double centerLat, double centerLng, double radius) async {
    final distance = Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      centerLat,
      centerLng,
    );
    return distance <= radius;
  }


  Future<T> _retry<T>(Future<T> Function() action, {int maxAttempts = 2}) async {
    int attempts = 0;
    while (true) {
      try {
        attempts++;
        return await action();
      } catch (e) {
        final errorStr = e.toString();
        final isTimeout = errorStr.contains('121') || errorStr.contains('semaphore') || errorStr.contains('SocketException');
        if (isTimeout && attempts < maxAttempts) {
          debugPrint('Network timeout detected. Retrying attempt $attempts...');
          await Future.delayed(Duration(seconds: 1 * attempts));
          continue;
        }
        rethrow;
      }
    }
  }

  Future<void> checkIn(String userId, String academicYearId, double lat, double lng) async {
    await _retry(() async {
      final now = DateTime.now();
      final dateStr = now.toIso8601String().split('T')[0];
      
      // Check if today is a holiday
      final holiday = await _supabase.from('calendar')
          .select()
          .eq('date', dateStr)
          .eq('type', 'holiday')
          .maybeSingle();
          
      if (holiday != null) {
        throw Exception('Today is a campus holiday: ${holiday['title']}. Attendance not allowed.');
      }

      // 1. Fetch assigned shift for user
      String status = 'present';
      bool isLate = false;
      try {
        final profile = await _supabase.from('profiles').select('assigned_shift_id, shifts(*)').eq('id', userId).single();
        final shift = profile['shifts'];
        
        if (shift != null) {
          final lateAfterTimeStr = shift['late_after_time']; // Format "HH:mm:ss"
          
          final lateTime = DateTime(now.year, now.month, now.day, 
              int.parse(lateAfterTimeStr.split(':')[0]), 
              int.parse(lateAfterTimeStr.split(':')[1]),
              int.parse(lateAfterTimeStr.split(':')[2]));
          
          if (now.isAfter(lateTime)) {
            status = 'late';
            isLate = true;
          }
        }
      } catch (e) {
        debugPrint('Shift not assigned or error: $e. Defaulting to present.');
      }

      await _supabase.from('attendance').insert({
        'user_id': userId,
        'academic_year_id': academicYearId,
        'date': now.toIso8601String().split('T')[0],
        'check_in': now.toUtc().toIso8601String(), // Store as UTC
        'status': status,
        'is_late': isLate,
        'check_in_lat': lat,
        'check_in_lng': lng,
      });
    });
  }

  Future<void> checkOut(String attendanceId, double lat, double lng) async {
    await _retry(() async {
      final now = DateTime.now();
      final record = await _supabase.from('attendance').select('check_in, user_id').eq('id', attendanceId).single();
      
      // Ensure check-in is treated as UTC (since we store it as such)
      final checkInTime = DateTime.parse(record['check_in']).toUtc();
      final userId = record['user_id'];
      
      // Calculate difference using UTC to UTC
      final workedHours = now.toUtc().difference(checkInTime).inSeconds / 3600.0;

      // Determine finalized status based on shift thresholds
      String finalizedStatus = 'present'; 
      bool isEarlyExit = false;
      try {
        final profile = await _supabase.from('profiles').select('assigned_shift_id, shifts(*)').eq('id', userId).single();
        final shift = profile['shifts'];

        if (shift != null) {
          final double minFull = (shift['minimum_full_day_hours'] as num?)?.toDouble() ?? 8.0;
          final double minHalf = (shift['minimum_half_day_hours'] as num?)?.toDouble() ?? 4.0;
          final endTimeStr = shift['end_time'];

          final shiftEndTime = DateTime(now.year, now.month, now.day,
              int.parse(endTimeStr.split(':')[0]),
              int.parse(endTimeStr.split(':')[1]),
              int.parse(endTimeStr.split(':')[2]));
          
          if (workedHours < minHalf) {
            finalizedStatus = 'absent';
          } else if (workedHours < minFull) {
            finalizedStatus = 'half_day';
          }

          if (now.isBefore(shiftEndTime)) {
            isEarlyExit = true;
          }
        }
      } catch (e) {
        debugPrint('Error calculating final status: $e');
      }

      await _supabase.from('attendance').update({
        'check_out': now.toUtc().toIso8601String(), // Store as UTC
        'check_out_lat': lat,
        'check_out_lng': lng,
        'worked_hours': workedHours,
        'status': finalizedStatus,
        'is_early_exit': isEarlyExit,
        'remarks': finalizedStatus == 'absent' ? 'Insufficient worked hours' : (isEarlyExit ? 'Early Exit' : null),
      }).eq('id', attendanceId);
    });
  }

  /// CRITICAL RULE: Mark as Absent if teacher failed to check out yesterday
  /// AND process missing attendance for all active staff.
  Future<void> autoProcessNightlyAbsents() async {
    if (_nightlyAbsentsProcessed) return;
    
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final dateStr = yesterday.toIso8601String().split('T')[0];
    
    // Check if yesterday was a holiday
    final holiday = await _supabase.from('calendar')
        .select()
        .eq('date', dateStr)
        .eq('type', 'holiday')
        .maybeSingle();

    if (holiday != null) return;

    // Fetch all profiles
    final profiles = await _supabase.from('profiles').select('id, role');
    final allUserIds = profiles.map((p) => p['id'] as String).toList();

    // Fetch all attendance for yesterday
    final allAttendance = await _supabase.from('attendance')
        .select('user_id, id, check_out, status')
        .eq('date', dateStr);
    
    final attendanceMap = {for (var a in allAttendance) a['user_id']: a};

    // Fetch all approved leaves for yesterday
    final allLeaves = await _supabase.from('leave_requests')
        .select('user_id, reason')
        .eq('status', 'approved')
        .lte('start_date', dateStr)
        .gte('end_date', dateStr);
    
    final leavesMap = {for (var l in allLeaves) l['user_id']: l};

    final List<Map<String, dynamic>> inserts = [];
    final List<String> sandwichCheckUserIds = [];

    for (var profile in profiles) {
      final userId = profile['id'];
      final attendance = attendanceMap[userId];
      final leave = leavesMap[userId];

      if (leave != null) {
        if (attendance == null) {
          inserts.add({
            'user_id': userId,
            'date': dateStr,
            'status': 'absent',
            'remarks': 'Approved Leave: ${leave['reason']}',
          });
        }
        continue;
      }

      if (attendance == null) {
        inserts.add({
          'user_id': userId,
          'date': dateStr,
          'status': 'absent',
          'remarks': 'Auto-marked absent: No record found.',
        });
        sandwichCheckUserIds.add(userId);
      } else if (attendance['check_out'] == null && attendance['status'] != 'absent') {
        await _supabase.from('attendance').update({
          'status': 'absent',
          'worked_hours': 0,
          'remarks': 'Auto-marked absent: Failed to check-out.',
        }).eq('id', attendance['id']);
      }
    }

    if (inserts.isNotEmpty) {
      await _supabase.from('attendance').insert(inserts);
    }

    // Process Sandwich Rule for those marked absent
    for (var userId in sandwichCheckUserIds) {
      _applySandwichRule(userId, yesterday); // Run in background/concurrently
    }
    
    _nightlyAbsentsProcessed = true;
  }

  /// Sandwich Rule Logic:
  /// If absent before AND after a block of 3+ holidays, the holidays are also absent.
  Future<void> _applySandwichRule(String userId, DateTime absentDate) async {
    // This is complex. Let's look for a block of holidays preceding this absence.
    // 1. Find the most recent working day before this absence.
    // 2. Count the holiday days between them.
    // 3. Check if the user was absent on that working day too.
    
    // Simplified logic: Look back 5 days.
    for (int i = 1; i <= 5; i++) {
       final prevDate = absentDate.subtract(Duration(days: i));
       final prevDateStr = prevDate.toIso8601String().split('T')[0];
       
       final isHoliday = await _supabase.from('calendar').select().eq('date', prevDateStr).eq('type', 'holiday').maybeSingle();
       if (isHoliday == null) {
         // This was a working day. Check if they were absent.
         final prevAttendance = await _supabase.from('attendance').select('status').eq('user_id', userId).eq('date', prevDateStr).maybeSingle();
         if (prevAttendance != null && prevAttendance['status'] == 'absent') {
           // Both working days are absences. Now check if the gap had 3+ holidays.
           if (i - 1 >= 3) {
             // GAP of 3+ days! Apply Sandwich Rule.
             for (int j = 1; j < i; j++) {
               final gapDateStr = absentDate.subtract(Duration(days: j)).toIso8601String().split('T')[0];
               await _supabase.from('attendance').upsert({
                 'user_id': userId,
                 'date': gapDateStr,
                 'status': 'absent',
                 'is_sandwich_applied': true,
                 'remarks': 'Sandwich Rule applied: Consecutive holidays between absences.',
               });

               // Rule 6: Notify user of Sandwich Rule Application
               await WhatsAppService().sendNotification(
                 userId: userId,
                 message: 'Rule 6 ALERT: The Extended Holiday Sandwich Rule has been applied to $gapDateStr due to absences before and after the holiday block. This day is now marked as Absent.',
               );
             }
           }
         }
         break; // Found the previous working day, stop looking back.
       }
    }
  }

  /// Rule 6: Admins must have full authority to modify attendance records.
  /// Any modification must be logged.
  Future<void> updateAttendanceRecord({
    required String userId,
    required String date,
    required String newStatus,
    String? reason,
  }) async {
    final oldRecord = await _supabase.from('attendance')
        .select()
        .eq('user_id', userId)
        .eq('date', date)
        .maybeSingle();

    await _supabase.from('attendance').upsert({
      'user_id': userId,
      'date': date,
      'status': newStatus,
      'remarks': 'Admin Override: $reason',
    });

    // Rule 6: Audit Log
    await AuditLogRepository().logAction(
      actionType: 'UPDATE',
      moduleName: 'ATTENDANCE_MODIFICATION',
      recordId: '$userId-$date',
      oldValue: oldRecord,
      newValue: {'status': newStatus, 'remarks': reason},
      reason: 'Rule 6 Admin Override: $reason',
    );

    // Rule 6: Notify teacher of modification
    await WhatsAppService().sendNotification(
      userId: userId,
      message: 'Rule 6 UPDATE: Your attendance for $date has been modified by the administrator to: ${newStatus.toUpperCase()}. Reason: ${reason ?? "Not provided"}.',
    );
  }

  /// Calculates total absent days for a user in a month, including Sandwich Rule applications.
  Future<Map<String, double>> calculateMonthlyMetrics(String userId, String monthYear) async {
    // monthYear format: "YYYY-MM"
    final records = await _supabase.from('attendance')
        .select()
        .eq('user_id', userId)
        .like('date', '$monthYear%');

    double totalAbsent = 0;
    double totalPresent = 0;
    double totalHalfDay = 0;
    double totalSandwich = 0;

    for (var r in records) {
      final status = r['status'];
      if (status == 'absent') {
        totalAbsent++;
        if (r['is_sandwich_applied'] == true) totalSandwich++;
      } else if (status == 'present' || status == 'late') {
        totalPresent++;
      } else if (status == 'half-day') {
        totalHalfDay++;
      }
    }

    return {
      'absent_days': totalAbsent,
      'present_days': totalPresent,
      'half_days': totalHalfDay,
      'sandwich_days': totalSandwich,
      'deduction_days': totalAbsent + (totalHalfDay * 0.5),
    };
  }
}
