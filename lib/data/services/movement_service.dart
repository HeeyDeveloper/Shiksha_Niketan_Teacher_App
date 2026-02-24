import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:haversine_distance/haversine_distance.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_constants.dart';
import '../repositories/salary_repository.dart';

class MovementService {
  static final MovementService _instance = MovementService._internal();
  factory MovementService() => _instance;
  MovementService._internal();

  StreamSubscription<Position>? _positionStream;
  final _salaryRepo = SalaryRepository();
  final _supabase = Supabase.instance.client;

  void startTracking() {
    if (_positionStream != null) return;

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );

    _positionStream = Geolocator.getPositionStream(locationSettings: locationSettings).listen((Position position) {
      _checkMovement(position);
    });
  }

  void stopTracking() {
    _positionStream?.cancel();
    _positionStream = null;
  }

  Future<void> _checkMovement(Position currentPos) async {
    final now = DateTime.now();
    
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    // 1. Fetch Profile and Assigned Shift
    final profile = await _supabase.from('profiles')
        .select('assigned_shift_id, shifts(start_time, end_time)')
        .eq('id', user.id)
        .maybeSingle();

    if (profile == null || profile['assigned_shift_id'] == null) return;

    final shift = profile['shifts'] as Map<String, dynamic>?;
    if (shift == null) return;

    final startTimeStr = shift['start_time'] as String;
    final endTimeStr = shift['end_time'] as String;

    final startParts = startTimeStr.split(':').map(int.parse).toList();
    final endParts = endTimeStr.split(':').map(int.parse).toList();

    // Working hours with grace period (default 15 mins)
    final grace = AppConstants.gracePeriodMinutes;
    final workingStart = DateTime(now.year, now.month, now.day, startParts[0], startParts[1] + grace);
    final workingEnd = DateTime(now.year, now.month, now.day, endParts[0], endParts[1] - grace);

    if (now.isBefore(workingStart) || now.isAfter(workingEnd)) {
      return; 
    }

    // 2. Already deducted today?
    final dateStr = now.toIso8601String().split('T')[0];
    final attendance = await _supabase
        .from(DatabaseTables.attendance)
        .select()
        .eq('user_id', user.id)
        .eq('date', dateStr)
        .maybeSingle();

    if (attendance == null || attendance['check_in'] == null || attendance['check_out'] != null) {
      // Not checked in or already checked out
      return;
    }

    // Custom flag check (assumes you applied the SQL to add the column)
    // If column doesn't exist, we fallback to audit log check
    bool alreadyDeducted = false;
    try {
      alreadyDeducted = attendance['has_movement_violation'] ?? false;
    } catch (_) {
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

    // 3. Compare with Check-In Location
    final double? startLat = (attendance['check_in_lat'] as num?)?.toDouble();
    final double? startLng = (attendance['check_in_lng'] as num?)?.toDouble();

    if (startLat == null || startLng == null) return;

    final haversine = HaversineDistance();
    final start = Location(startLat, startLng);
    final current = Location(currentPos.latitude, currentPos.longitude);
    
    final distance = haversine.haversine(start, current, Unit.METER);

    if (distance > AppConstants.movementThresholdMeters) {
      // Apply Deduction (Rule 6 Default: 50 INR)
      await _salaryRepo.addDeduction(
        user.id, 
        50.0, 
        'Mobile movement during working hours ($distance meters from desk)'
      );

      // Mark as deducted in attendance record (if possible)
      try {
        await _supabase.from(DatabaseTables.attendance).update({
          'has_movement_violation': true
        }).eq('id', attendance['id']);
      } catch (_) {
        // Silently fail if column doesn't exist, audit log handled it
      }
    }
  }
}
