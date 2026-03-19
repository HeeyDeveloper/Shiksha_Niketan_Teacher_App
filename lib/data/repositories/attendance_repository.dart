import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../services/whatsapp_service.dart';
import '../services/sync_service.dart';
import './audit_log_repository.dart';
import '../../core/config/backend_config.dart';

class AttendanceRepository {
  final _supabase = Supabase.instance.client;
  static bool _nightlyAbsentsProcessed = false;
  static const Duration _holidayCacheTtl = Duration(minutes: 10);
  static const Duration _shiftCacheTtl = Duration(minutes: 5);
  static final Map<String, _HolidayCacheEntry> _holidayCache = {};
  static final Map<String, _ShiftCacheEntry> _shiftCache = {};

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


  Future<T> _retry<T>(Future<T> Function() action, {int maxAttempts = 4}) async {
    int attempts = 0;
    while (true) {
      try {
        attempts++;
        return await action();
      } catch (e) {
        final errorStr = e.toString();
        final isTimeout = errorStr.contains('121') || errorStr.contains('semaphore') || errorStr.contains('SocketException') || errorStr.contains('Timeout');
        if (isTimeout && attempts < maxAttempts) {
          final delay = Duration(seconds: (attempts * 2) + (attempts * 0.5).toInt());
          debugPrint('F22 Resilience: Network timeout (O121). Retrying attempt $attempts in ${delay.inSeconds}s...');
          await Future.delayed(delay);
          continue;
        }
        rethrow;
      }
    }
  }

  /// Safely parse time string "HH:mm:ss" into a DateTime for the given reference date
  DateTime parseShiftTime(String timeStr, DateTime reference) {
    try {
      final parts = timeStr.split(':');
      if (parts.length < 2) throw Exception('Invalid format');
      return DateTime(
        reference.year,
        reference.month,
        reference.day,
        int.parse(parts[0]),
        int.parse(parts[1]),
        parts.length > 2 ? int.parse(parts[2]) : 0,
      );
    } catch (e) {
      debugPrint('Error parsing time $timeStr: $e. Falling back to reference time.');
      return reference;
    }
  }

  /// Mandatory Sunday & Holiday Governance:
  /// 1. Checks campus_calendar for explicit 'Holiday' or 'Working' type.
  /// 2. If no record, defaults Sunday to Holiday.
  /// 3. Otherwise, defaults to Working Day.
  Future<bool> isHoliday(DateTime date) async {
    final dateStr = date.toIso8601String().split('T')[0];
    final cachedHoliday = _holidayCache[dateStr];
    if (cachedHoliday != null &&
        DateTime.now().difference(cachedHoliday.fetchedAt) < _holidayCacheTtl) {
      return cachedHoliday.value;
    }
    
    // Check Calendar Single Source of Truth
    final calendarEntry = await _supabase.from('campus_calendar')
        .select('day_type')
        .eq('date', dateStr)
        .maybeSingle();

    if (calendarEntry != null) {
      // Admin Override or Explicit Entry logic
      final isHoliday = calendarEntry['day_type'] == 'Holiday';
      _holidayCache[dateStr] = _HolidayCacheEntry(
        value: isHoliday,
        fetchedAt: DateTime.now(),
      );
      return isHoliday;
    }

    // 2. Check Campus Events marked as Holiday (Range Check)
    final eventEntry = await _supabase.from('campus_events')
        .select('id')
        .eq('is_holiday', true)
        .lte('start_date', dateStr)
        .gte('end_date', dateStr)
        .maybeSingle();
    
    if (eventEntry != null) {
      _holidayCache[dateStr] = _HolidayCacheEntry(
        value: true,
        fetchedAt: DateTime.now(),
      );
      return true;
    }

    // Mandatory Sunday Rule: Sunday is Always a Holiday by default
    final isHoliday = date.weekday == DateTime.sunday;
    _holidayCache[dateStr] = _HolidayCacheEntry(
      value: isHoliday,
      fetchedAt: DateTime.now(),
    );
    return isHoliday;
  }

  /// Resolves the active shift for a given user on a specific date.
  /// 1. Checks Effective Dates (shift_effective_from).
  /// 2. Resolves by Mode (Holiday Working > Saturday > Weekday).
  /// 3. Fallbacks to Weekday Shift if specific ones are null.
  Future<Map<String, dynamic>?> resolveActiveShift(String userId, DateTime date) async {
    try {
      if (_supabase.auth.currentSession == null) return null;
      final dateStr = date.toIso8601String().split('T')[0];
      final cacheKey = '$userId|$dateStr';
      final cachedShift = _shiftCache[cacheKey];
      if (cachedShift != null &&
          DateTime.now().difference(cachedShift.fetchedAt) < _shiftCacheTtl) {
        return cachedShift.value;
      }

      final profile = await _supabase.from('profiles')
          .select('weekday_shift_id, saturday_shift_id, holiday_working_shift_id, shift_effective_from, shifts!weekday_shift_id(*)')
          .eq('id', userId)
          .single();

      final effFromStr = profile['shift_effective_from'];
      if (effFromStr != null) {
        final effFrom = DateTime.parse(effFromStr);
        final compareDate = DateTime(date.year, date.month, date.day);
        final compareEffFrom = DateTime(effFrom.year, effFrom.month, effFrom.day);
        
        if (compareDate.isBefore(compareEffFrom)) {
          final shift = profile['shifts'] as Map<String, dynamic>?;
          _shiftCache[cacheKey] = _ShiftCacheEntry(
            value: shift,
            fetchedAt: DateTime.now(),
          );
          return shift;
        }
      }

      final isHolidayDay = await isHoliday(date);
      String? targetShiftId;

      if (isHolidayDay) {
        final calendar = await _supabase.from('campus_calendar').select('day_type').eq('date', dateStr).maybeSingle();
        if (calendar?['day_type'] == 'Working') {
          targetShiftId = profile['holiday_working_shift_id'];
        }
      } else if (date.weekday == DateTime.saturday) {
        targetShiftId = profile['saturday_shift_id'];
      } else {
        targetShiftId = profile['weekday_shift_id'] ?? profile['assigned_shift_id']; // Backward compatibility handling
      }

      if (targetShiftId != null) {
        if (targetShiftId == profile['weekday_shift_id']) {
          final shift = profile['shifts'] as Map<String, dynamic>?;
          _shiftCache[cacheKey] = _ShiftCacheEntry(
            value: shift,
            fetchedAt: DateTime.now(),
          );
          return shift;
        }
        final shift = await _supabase.from('shifts').select().eq('id', targetShiftId).single();
        final resolvedShift = shift as Map<String, dynamic>?;
        _shiftCache[cacheKey] = _ShiftCacheEntry(
          value: resolvedShift,
          fetchedAt: DateTime.now(),
        );
        return resolvedShift;
      }

      final fallbackShift = profile['shifts'] as Map<String, dynamic>?;
      _shiftCache[cacheKey] = _ShiftCacheEntry(
        value: fallbackShift,
        fetchedAt: DateTime.now(),
      );
      return fallbackShift;
    } catch (e) {
      final errorStr = e.toString();
      if (errorStr.contains('close') || errorStr.contains('NoSuchMethodError')) {
        // Suppress noisy internal Supabase/Flutter lifecycle errors during restarts
        return null;
      }
      debugPrint('Error resolving active shift: $e');
      return null;
    }
  }

  Future<void> checkIn(String userId, String academicYearId, double lat, double lng) async {
    final now = DateTime.now();
    final dateStr = now.toIso8601String().split('T')[0];

    try {
      await _retry(() async {
        if (await isHoliday(now)) {
          throw Exception('Attendance not allowed: Today is a school holiday or non-working Sunday.');
        }

        // Hard Guard: Check for approved leave
        final leave = await _supabase.from('leave_requests')
            .select('id, is_half_day, leave_type, half_day_period')
            .eq('user_id', userId)
            .eq('status', 'approved')
            .lte('start_date', dateStr)
            .gte('end_date', dateStr)
            .maybeSingle();

        if (leave != null && leave['is_half_day'] != true) {
          throw Exception('Attendance not allowed: You are currently on an approved full-day leave.');
        }

        String status = 'present';
        bool isLate = false;
        try {
          final shift = await resolveActiveShift(userId, now);
          
          if (shift != null) {
            final lateAfterTimeStr = shift['late_after_time'];
            final lateTime = parseShiftTime(lateAfterTimeStr, now);
            
            if (now.isAfter(lateTime)) {
              status = 'late';
              isLate = true;
            }
          }
        } catch (e) {
          debugPrint('Shift logic error: $e. Defaulting to present.');
        }

        String? remarks;
        if (leave != null) {
          remarks = "Approved Half-Day Leave (${leave['half_day_period']})";
        }

        await _supabase.from('attendance').insert({
          'user_id': userId,
          'academic_year_id': academicYearId,
          'date': dateStr,
          'check_in': now.toUtc().toIso8601String(),
          'status': status,
          'is_late': isLate,
          'check_in_lat': lat,
          'check_in_lng': lng,
          'leave_type': leave?['leave_type'],
          if (remarks != null) 'remarks': remarks,
        });
      });
    } catch (e) {
      final errorStr = e.toString();
      if (errorStr.contains('SocketException') || errorStr.contains('Timeout') || errorStr.contains('121')) {
        debugPrint('Attendance: Network error caught. Queuing check-in offline.');
        await SyncService().addToQueue(
          table: 'attendance',
          operation: 'INSERT',
          data: {
            'user_id': userId,
            'academic_year_id': academicYearId,
            'date': dateStr,
            'check_in': now.toUtc().toIso8601String(),
            'check_in_lat': lat,
            'check_in_lng': lng,
            'remarks': 'Checked in offline (Pending Sync)',
          },
        );
        return;
      }
      rethrow;
    }
  }

  Future<void> checkOut(String attendanceId, double lat, double lng) async {
    final now = DateTime.now();
    try {
      await _retry(() async {
        final record = await _supabase.from('attendance').select('check_in, user_id').eq('id', attendanceId).single();
        
        final checkInTime = DateTime.parse(record['check_in']).toUtc();
        final userId = record['user_id'];
        final workedHours = now.toUtc().difference(checkInTime).inSeconds / 3600.0;

        String finalizedStatus = 'present'; 
        bool isEarlyExit = false;
        try {
          final shift = await resolveActiveShift(userId, now);

          if (shift != null) {
            final startTimeStr = shift['start_time'];
            final endTimeStr = shift['end_time'];
            
            double minFull = 8.0;
            if (startTimeStr != null && endTimeStr != null) {
              final start = parseShiftTime(startTimeStr, now);
              final end = parseShiftTime(endTimeStr, now);
              minFull = end.difference(start).inSeconds / 3600.0;
            }

            const double minHalf = 4.0;
            final shiftEndTime = endTimeStr != null ? parseShiftTime(endTimeStr, now) : null;
            
            if (workedHours < minHalf) {
              finalizedStatus = 'absent';
            } else if (workedHours < minFull) {
              finalizedStatus = 'half_day';
            }

            if (shiftEndTime != null && now.isBefore(shiftEndTime)) {
              isEarlyExit = true;
            }
          }
        } catch (e) {
          debugPrint('Error calculating final status: $e');
        }

        await _supabase.from('attendance').update({
          'check_out': now.toUtc().toIso8601String(),
          'check_out_lat': lat,
          'check_out_lng': lng,
          'worked_hours': workedHours,
          'status': finalizedStatus,
          'is_early_exit': isEarlyExit,
          'remarks': finalizedStatus == 'absent' ? 'Insufficient worked hours' : (isEarlyExit ? 'Early Exit' : null),
        }).eq('id', attendanceId);
      });
    } catch (e) {
      final errorStr = e.toString();
      if (errorStr.contains('SocketException') || errorStr.contains('Timeout') || errorStr.contains('121')) {
        debugPrint('Attendance: Network error caught. Queuing check-out offline.');
        await SyncService().addToQueue(
          table: 'attendance',
          operation: 'UPDATE',
          data: {
            'id': attendanceId,
            'check_out': now.toUtc().toIso8601String(),
            'check_out_lat': lat,
            'check_out_lng': lng,
            'remarks': 'Checked out offline (Pending Sync)',
          },
        );
        return;
      }
      rethrow;
    }
  }

  Future<void> autoProcessNightlyAbsents() async {
    if (_nightlyAbsentsProcessed) return;

    if (BackendConfig.useEdgeAttendance) {
      await _triggerNightlyProcessViaEdge();
      _nightlyAbsentsProcessed = true;
      return;
    }

    // Resilience: Only attempt if we have a session to avoid immediate RLS failure
    if (_supabase.auth.currentSession == null) return;
    
    try {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final dateStr = yesterday.toIso8601String().split('T')[0];
      
      if (await isHoliday(yesterday)) {
        _nightlyAbsentsProcessed = true;
        return;
      }
      
      // Feature 19: Find active Academic Year for consistency
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      if (activeYear == null) return;
      final ayId = activeYear['id'];

      // 1. Fetch data in bulk
      final profilesFull = await _supabase.from('profiles').select('id, role');
      final allAttendance = await _supabase.from('attendance').select('user_id, id, check_out, status').eq('date', dateStr);
      final allLeaves = await _supabase.from('leave_requests')
          .select('user_id, reason, leave_type, is_half_day, half_day_period')
          .eq('status', 'approved')
          .lte('start_date', dateStr)
          .gte('end_date', dateStr);
      
      final attendanceMap = {for (var a in allAttendance) a['user_id']: a};
      final leavesMap = {for (var l in allLeaves) l['user_id']: l};

      final List<Map<String, dynamic>> missingAttendanceBatched = [];
      final List<String> updateToAbsentIds = [];
      final List<String> sandwichCheckUserIds = [];

      for (var profile in profilesFull) {
        final userId = profile['id'];
        // Admins are exempt from attendance tracking
        if ((profile['role'] as String?)?.toLowerCase() == 'admin') continue;
        final attendance = attendanceMap[userId];
        final leave = leavesMap[userId];

        if (leave != null) {
          if (attendance == null) {
            final bool isHalfDay = leave['is_half_day'] ?? false;
            final String period = leave['half_day_period'] ?? '';
            String remarksPrefix = isHalfDay ? 'Approved Half-Day Leave ($period missed)' : 'Approved Leave';
            
            missingAttendanceBatched.add({
              'user_id': userId,
              'date': dateStr,
              'academic_year_id': ayId,
              'status': 'absent',
              'remarks': '$remarksPrefix: ${leave['reason']}',
              'leave_type': leave['leave_type'],
            });
          }
          continue;
        }

        if (attendance == null) {
          missingAttendanceBatched.add({
            'user_id': userId,
            'date': dateStr,
            'academic_year_id': ayId,
            'status': 'absent',
            'remarks': 'Auto-marked absent: No record found.',
          });
          sandwichCheckUserIds.add(userId);
        } else if (attendance['check_out'] == null && attendance['status'] != 'absent') {
          updateToAbsentIds.add(attendance['id']);
        }
      }

      // 2. Execute writes in optimal batches (resilient against race conditions)
      if (missingAttendanceBatched.isNotEmpty) {
        await _supabase.from('attendance').upsert(
          missingAttendanceBatched, 
          onConflict: 'user_id,date'
        );
      }
      
      if (updateToAbsentIds.isNotEmpty) {
        // Bulk update is possible via .in()
        await _supabase.from('attendance').update({
          'status': 'absent',
          'worked_hours': 0,
          'remarks': 'Auto-marked absent: Failed to check-out.',
        }).inFilter('id', updateToAbsentIds);
      }

      // 3. Process Sandwich Rule (Limited parallelism to avoid overloading)
      if (sandwichCheckUserIds.isNotEmpty) {
        await Future.wait(sandwichCheckUserIds.map((uid) => _applySandwichRule(uid, yesterday)));
      }
      
      _nightlyAbsentsProcessed = true;
    } catch (e) {
      final errorStr = e.toString().toLowerCase();
      if (errorStr.contains('42501') || errorStr.contains('forbidden') || errorStr.contains('security policy')) {
        debugPrint('Attendance: Nightly process skipped due to insufficient permissions (RLS).');
        _nightlyAbsentsProcessed = true; // Don't keep retrying if forbidden
      } else {
        debugPrint('Nightly Absents Error: $e');
      }
    }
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
       
       if (!(await isHoliday(prevDate))) {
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
    DateTime? manualCheckIn,
    DateTime? manualCheckOut,
  }) async {
    final oldRecord = await _supabase.from('attendance')
        .select()
        .eq('user_id', userId)
        .eq('date', date)
        .maybeSingle();

    final Map<String, dynamic> updateData = {
      'user_id': userId,
      'date': date,
      'status': newStatus,
      'remarks': 'Admin Override: $reason',
      'is_admin_override': true,
      'admin_id': _supabase.auth.currentUser?.id,
      'override_timestamp': DateTime.now().toUtc().toIso8601String(),
      'previous_status': oldRecord?['status'],
      'override_reason': reason,
    };

    // Preserve original check-in/out if it's the first override
    if (oldRecord != null) {
      updateData['original_check_in'] = oldRecord['original_check_in'] ?? oldRecord['check_in'];
      updateData['original_check_out'] = oldRecord['original_check_out'] ?? oldRecord['check_out'];
    } else {
      // If new record, try to find active academic year
      try {
        final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
        if (activeYear != null) {
          updateData['academic_year_id'] = activeYear['id'];
        }
      } catch (_) {}
    }

    if (manualCheckIn != null) {
      updateData['check_in'] = manualCheckIn.toUtc().toIso8601String();
    }
    if (manualCheckOut != null) {
      updateData['check_out'] = manualCheckOut.toUtc().toIso8601String();
    }

    // Recalculate worked hours
    if (manualCheckIn != null && manualCheckOut != null) {
      updateData['worked_hours'] = manualCheckOut.difference(manualCheckIn).inSeconds / 3600.0;
    } else if (oldRecord != null && (manualCheckIn != null || manualCheckOut != null)) {
       final DateTime? start = manualCheckIn ?? (oldRecord['check_in'] != null ? DateTime.parse(oldRecord['check_in']) : null);
       final DateTime? end = manualCheckOut ?? (oldRecord['check_out'] != null ? DateTime.parse(oldRecord['check_out']) : null);
       if (start != null && end != null) {
         updateData['worked_hours'] = end.difference(start).inSeconds / 3600.0;
       }
    } else if (newStatus == 'absent') {
      updateData['worked_hours'] = 0;
    }

    await _supabase.from('attendance').upsert(updateData, onConflict: 'user_id,date');

    // Rule 6: Audit Log
    await AuditLogRepository().logAction(
      actionType: 'UPDATE',
      moduleName: 'ATTENDANCE_MODIFICATION',
      recordId: '$userId-$date',
      oldValue: oldRecord,
      newValue: updateData,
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
      } else if (status == 'half_day') {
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

  /// Rule 6: Synchronize approved leaves to attendance records immediately (e.g. for past dates or bulk applications)
  Future<void> syncLeaveToAttendance(String userId, DateTime start, DateTime end, String leaveType, String reason, {bool isHalfDay = false}) async {
    if (isHalfDay) return; // Do not preemptively block attendance for half days

    final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
    final String? ayId = activeYear?['id'];

    DateTime current = start;
    final List<Map<String, dynamic>> batch = [];
    
    while (current.isBefore(end) || current.isAtSameMomentAs(end)) {
      final dateStr = current.toIso8601String().split('T')[0];
      batch.add({
        'user_id': userId,
        'date': dateStr,
        'academic_year_id': ayId,
        'status': 'absent',
        'remarks': 'Approved Leave: $reason',
        'leave_type': leaveType,
      });
      current = current.add(const Duration(days: 1));
    }

    if (batch.isNotEmpty) {
      await _supabase.from('attendance').upsert(batch, onConflict: 'user_id,date');
    }
  }

  /// Enterprise Backend Calculation (Nightly Rule 6 + Edge)
  Future<void> _triggerNightlyProcessViaEdge() async {
    try {
      await _supabase.functions.invoke(
        'nightly-attendance-processor',
        body: {
          'date': DateTime.now().subtract(const Duration(days: 1)).toIso8601String().split('T')[0],
          'force_reprocess': false,
        },
      ).timeout(BackendConfig.functionTimeout);
    } catch (e) {
      // For now, rethrow to ensure visibility of failure during rollout
      rethrow;
    }
  }
}

class _HolidayCacheEntry {
  final bool value;
  final DateTime fetchedAt;

  const _HolidayCacheEntry({
    required this.value,
    required this.fetchedAt,
  });
}

class _ShiftCacheEntry {
  final Map<String, dynamic>? value;
  final DateTime fetchedAt;

  const _ShiftCacheEntry({
    required this.value,
    required this.fetchedAt,
  });
}
