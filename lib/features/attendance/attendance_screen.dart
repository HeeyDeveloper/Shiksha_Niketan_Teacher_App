import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../core/constants/app_constants.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/services/movement_service.dart';
import '../../data/services/whatsapp_service.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final _attendanceRepo = AttendanceRepository();
  bool _loading = false;
  String _message = "Check your location before marking attendance";
  Map<String, dynamic>? _todayAttendance;

  @override
  void initState() {
    super.initState();
    _fetchTodayStatus();
  }

  Future<void> _fetchTodayStatus() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final dateStr = DateTime.now().toIso8601String().split('T')[0];
    try {
      final existing = await Supabase.instance.client
          .from('attendance')
          .select()
          .eq('user_id', user.id)
          .eq('date', dateStr)
          .maybeSingle();

      setState(() {
        _todayAttendance = existing;
        if (existing != null) {
          if (existing['check_out'] != null) {
            _message = "Complete for today. Have a great day!";
          } else {
            _message = "Checked in. Don't forget to check out!";
          }
        }
      });
    } catch (e) {
      debugPrint('Error fetching attendance: $e');
    }
  }

  Future<Position?> _getCurrentAndVerifyLocation() async {
    setState(() {
      _loading = true;
      _message = "Checking location...";
    });

    try {
      final pos = await _attendanceRepo.getCurrentPosition();
      final distance = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        AppConstants.defaultLat,
        AppConstants.defaultLng,
      );

      if (distance > AppConstants.allowedRadius) {
        setState(() => _message = "Error: Outside Campus.\nDistance: ${distance.toStringAsFixed(1)}m (Limit: ${AppConstants.allowedRadius.toInt()}m)");
        return null;
      }
      return pos;
    } catch (e) {
      setState(() => _message = "Location Error: $e");
      return null;
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<bool> _refreshSession() async {
    try {
      final response = await Supabase.instance.client.auth.refreshSession();
      return response.session != null;
    } catch (e) {
      debugPrint('Session refresh failed: $e');
      return false;
    }
  }

  String _formatErrorMessage(Object e) {
    final errorStr = e.toString();
    if (errorStr.contains('121') || errorStr.contains('semaphore') || errorStr.contains('SocketException')) {
      return "Connection Timeout: Please check your internet connection and try again.";
    }
    if (errorStr.contains('Network') || errorStr.contains('Failed host lookup')) {
      return "No Internet: Please verify your data/Wi-Fi connection.";
    }
    return "Error: ${errorStr.replaceAll('Exception: ', '').replaceAll('AuthRetryableFetchException: ', '')}";
  }

  Future<void> _handleCheckIn() async {
    final pos = await _getCurrentAndVerifyLocation();
    if (pos == null) return;

    setState(() => _loading = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      // Ensure session is fresh before critical operation
      await _refreshSession();

      final activeYear = await Supabase.instance.client
          .from('academic_years')
          .select('id')
          .eq('is_active', true)
          .single();

      await _attendanceRepo.checkIn(user.id, activeYear['id'], pos.latitude, pos.longitude);
      MovementService().startTracking();
      
      await WhatsAppService().sendNotification(
        userId: user.id,
        message: "Check-in successful at ${DateFormat('hh:mm a').format(DateTime.now())}",
        scenario: 'ATTENDANCE_CHECK_IN',
      );

      await _fetchTodayStatus();
      setState(() => _message = "Check-in Successful!");
    } catch (e) {
      setState(() => _message = _formatErrorMessage(e));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _handleCheckOut() async {
    if (_todayAttendance == null) return;

    final pos = await _getCurrentAndVerifyLocation();
    if (pos == null) return;

    setState(() => _loading = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      // Ensure session is fresh before critical operation
      await _refreshSession();

      await _attendanceRepo.checkOut(_todayAttendance!['id'], pos.latitude, pos.longitude);
      MovementService().stopTracking();

      await WhatsAppService().sendNotification(
        userId: user.id,
        message: "Check-out successful. Have a great evening!",
        scenario: 'ATTENDANCE_CHECK_OUT',
      );

      await _fetchTodayStatus();
      setState(() => _message = "Check-out Successful!");
    } catch (e) {
      setState(() => _message = _formatErrorMessage(e));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final canCheckIn = _todayAttendance == null;
    final canCheckOut = _todayAttendance != null && _todayAttendance!['check_out'] == null;

    return Scaffold(
      appBar: AppBar(
        title: Text('Campus Attendance', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.location_history_rounded,
                  size: 100,
                  color: primaryColor,
                ),
              ),
              const SizedBox(height: 40),
              Text(
                'Ready to begin?',
                style: GoogleFonts.outfit(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: primaryColor,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                child: Text(
                  _message,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 15,
                    color: Colors.black87,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 50),
              if (_loading)
                const CircularProgressIndicator()
              else ...[
                // CHECK IN BUTTON
                SizedBox(
                  width: double.infinity,
                  height: 60,
                  child: ElevatedButton(
                    onPressed: canCheckIn ? _handleCheckIn : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE2FF00),
                      disabledBackgroundColor: Colors.grey.shade200,
                      foregroundColor: Colors.black,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.login_rounded, size: 24),
                        const SizedBox(width: 12),
                        Text(
                          'CLOCK IN',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // CHECK OUT BUTTON
                SizedBox(
                  width: double.infinity,
                  height: 60,
                  child: ElevatedButton(
                    onPressed: canCheckOut ? _handleCheckOut : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE2FF00),
                      disabledBackgroundColor: Colors.grey.shade200,
                      foregroundColor: Colors.black,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.logout_rounded, size: 24),
                        const SizedBox(width: 12),
                        Text(
                          'CLOCK OUT',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_clock_rounded, size: 14, color: Colors.black26),
                  const SizedBox(width: 6),
                  Text(
                    'Precision required within 50m of campus',
                    style: GoogleFonts.outfit(fontSize: 12, color: Colors.black26),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
