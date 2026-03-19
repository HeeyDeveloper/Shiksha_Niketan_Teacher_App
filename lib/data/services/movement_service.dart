import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:haversine_distance/haversine_distance.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_constants.dart';
import '../repositories/salary_repository.dart';
import '../repositories/attendance_repository.dart';

class MovementService {
  static final MovementService _instance = MovementService._internal();
  factory MovementService() => _instance;
  MovementService._internal();

  static const Duration _attendanceCacheTtl = Duration(seconds: 30);
  StreamSubscription<Position>? _positionStream;
  final _salaryRepo = SalaryRepository();
  final _attendanceRepo = AttendanceRepository();
  final _supabase = Supabase.instance.client;
  bool _isCheckingMovement = false;
  DateTime? _lastAttendanceFetchAt;
  Map<String, dynamic>? _cachedAttendance;
  String? _cachedAttendanceUserId;
  String? _cachedAttendanceDateKey;

  Future<void> startTracking() async {
    if (_positionStream != null) return;

    bool serviceEnabled;
    LocationPermission permission;

    // Test if location services are enabled.
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('Location services are disabled.');
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        debugPrint('Location permissions are denied');
        return;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      debugPrint('Location permissions are permanently denied.');
      return;
    } 

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );

    _positionStream = Geolocator.getPositionStream(locationSettings: locationSettings).listen((Position position) {
      unawaited(_checkMovement(position));
    });
  }

  void stopTracking() {
    _positionStream?.cancel();
    _positionStream = null;
    _cachedAttendance = null;
    _cachedAttendanceUserId = null;
    _cachedAttendanceDateKey = null;
    _lastAttendanceFetchAt = null;
  }

  Future<void> _checkMovement(Position currentPos) async {
    if (_isCheckingMovement) return;
    _isCheckingMovement = true;
    try {
      final now = DateTime.now();

      final user = _supabase.auth.currentUser;
      if (user == null) return;

      // 1. Resolve Active Shift (Weekday vs Saturday vs Holiday Working)
      final shift = await _attendanceRepo.resolveActiveShift(user.id, now);
      if (shift == null) return;

      final endTimeStr = shift['end_time'] as String;
      final endParts = endTimeStr.split(':').map(int.parse).toList();

      // Early exit: outside shift end window (15 min grace before shift ends)
      const grace = AppConstants.gracePeriodMinutes;
      final workingEnd = DateTime(
        now.year,
        now.month,
        now.day,
        endParts[0],
        endParts[1] - grace,
      );
      if (now.isAfter(workingEnd)) return;

      // 2. Fetch today's attendance
      final dateStr = now.toIso8601String().split('T')[0];
      final attendance = await _getTodayAttendance(user.id, dateStr);

      if (attendance == null ||
          attendance['check_in'] == null ||
          attendance['check_out'] != null) {
        // Not checked in or already checked out
        return;
      }

      // 3. Grace period: 15 minutes after actual check-in time
      // No deduction is applied in the first 15 minutes after the teacher logs in.
      final checkInTime = DateTime.parse(attendance['check_in'] as String).toLocal();
      final gracedStart = checkInTime.add(const Duration(minutes: grace));
      if (now.isBefore(gracedStart)) return;

      // 4. Already deducted today?
      bool alreadyDeducted = false;
      if (attendance.containsKey('has_movement_violation')) {
        alreadyDeducted = attendance['has_movement_violation'] == true;
      } else {
        // Fallback: Check Audit Logs
        final log = await _supabase
            .from(DatabaseTables.auditLogs)
            .select()
            .eq('user_id', user.id)
            .eq('module_name', 'SALARY_DEDUCTION')
            .gte('timestamp', dateStr)
            .maybeSingle();
        alreadyDeducted = log != null;
      }

      if (alreadyDeducted) return;

      // 5. Compare with Check-In Location
      final double? startLat = (attendance['check_in_lat'] as num?)?.toDouble();
      final double? startLng = (attendance['check_in_lng'] as num?)?.toDouble();

      if (startLat == null || startLng == null) return;

      final haversine = HaversineDistance();
      final start = Location(startLat, startLng);
      final current = Location(currentPos.latitude, currentPos.longitude);

      final distance = haversine.haversine(start, current, Unit.METER);

      if (distance > AppConstants.movementThresholdMeters) {
        await _salaryRepo.addDeduction(
          user.id,
          AppConstants.movementDeductionAmount,
          'Mobile movement during working hours ($distance meters from check-in location)',
        );

        // Mark as deducted in attendance record (if possible)
        try {
          await _supabase.from(DatabaseTables.attendance).update({
            'has_movement_violation': true
          }).eq('id', attendance['id']);
          _cachedAttendance = {
            ...attendance,
            'has_movement_violation': true,
          };
          _lastAttendanceFetchAt = DateTime.now();
        } catch (_) {
          // Silently fail if column doesn't exist, audit log handled it
        }
      }
    } finally {
      _isCheckingMovement = false;
    }
  }

  Future<Map<String, dynamic>?> _getTodayAttendance(String userId, String dateStr) async {
    final now = DateTime.now();
    final isCacheValid = _cachedAttendanceUserId == userId &&
        _cachedAttendanceDateKey == dateStr &&
        _lastAttendanceFetchAt != null &&
        now.difference(_lastAttendanceFetchAt!) < _attendanceCacheTtl;

    if (isCacheValid) {
      return _cachedAttendance;
    }

    Map<String, dynamic>? attendance;
    try {
      attendance = await _supabase
          .from(DatabaseTables.attendance)
          .select('id, check_in, check_out, check_in_lat, check_in_lng, has_movement_violation')
          .eq('user_id', userId)
          .eq('date', dateStr)
          .maybeSingle();
    } catch (_) {
      attendance = await _supabase
          .from(DatabaseTables.attendance)
          .select('id, check_in, check_out, check_in_lat, check_in_lng')
          .eq('user_id', userId)
          .eq('date', dateStr)
          .maybeSingle();
    }

    _cachedAttendance = attendance;
    _cachedAttendanceUserId = userId;
    _cachedAttendanceDateKey = dateStr;
    _lastAttendanceFetchAt = now;
    return attendance;
  }
}
