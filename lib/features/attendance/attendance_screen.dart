// ignore_for_file: unawaited_futures

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/repositories/attendance_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/services/movement_service.dart';
import 'package:intl/intl.dart';
import 'dart:async';

import 'package:network_info_plus/network_info_plus.dart';
import '../../data/services/admin_settings_provider.dart';
import '../../core/utils/responsive_util.dart';


class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final _attendanceRepo = AttendanceRepository();
  final _supabase = Supabase.instance.client;
  bool _loading = false;
  bool _isInitLoading = true;
  String _message = "Check your location before marking attendance";
  Stream<List<Map<String, dynamic>>>? _attendanceStream;
  Map<String, dynamic>? _todayAttendance;
  bool? _isAdmin;
  bool _onLeave = false;
  bool _isHoliday = false;
  String? _restrictionMessage;
  String? _halfDayMessage;

  Timer? _liveTimer;
  Duration _workedDuration = Duration.zero;

  // WiFi attendance config (should be loaded from settings in future)
  String allowedSsid = 'YOUR_CAMPUS_WIFI_SSID';
  String allowedBssid = 'YOUR_CAMPUS_WIFI_BSSID';
  bool useBssid = false; // true = check BSSID, false = check SSID
  double allowedLat = 25.8617;
  double allowedLng = 84.9575;
  double allowedRadius = 100.0;

  @override
  void initState() {
    super.initState();
    _loadAdminSettings();
    _fetchTodayStatus();
  }

  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  Future<void> _loadAdminSettings() async {
    final settings = await AdminSettingsProvider.loadSettings();
    _safeSetState(() {
      allowedLat = settings['latitude'] ?? allowedLat;
      allowedLng = settings['longitude'] ?? allowedLng;
      allowedRadius = settings['radius'] ?? allowedRadius;
      allowedSsid = settings['ssid'] ?? allowedSsid;
      allowedBssid = settings['bssid'] ?? allowedBssid;
      useBssid = settings['useBssid'] ?? useBssid;
    });
  }

  Future<bool> _isOnAllowedWifi() async {
    final wifi = NetworkInfo();
    String? currentSsid;
    String? currentBssid;
    try {
      currentSsid = await wifi.getWifiName();
      currentBssid = await wifi.getWifiBSSID();
    } catch (e) {
      _safeSetState(() => _message = "WiFi Info Error: $e");
      return false;
    }
    if (useBssid) {
      return currentBssid != null && currentBssid == allowedBssid;
    } else {
      return currentSsid != null && currentSsid == allowedSsid;
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _liveTimer?.cancel();
    _liveTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_todayAttendance != null && _todayAttendance!['check_in'] != null) {
        final checkInStr = _todayAttendance!['check_in'];
        // Ensure check_in includes today's date so DateTime.parse works correctly with Z.
        // Assuming check_in is like '08:30:00' or similar, we should construct full DateTime.
        try {
           final now = DateTime.now();
           DateTime checkInTime;
           
           if (checkInStr.contains('T')) {
             checkInTime = DateTime.parse(checkInStr).toLocal();
           } else {
             final timeParts = checkInStr.split(':');
             if (timeParts.length >= 2) {
               final h = int.parse(timeParts[0]);
               final m = int.parse(timeParts[1]);
               final s = timeParts.length >= 3 ? int.parse(timeParts[2].split('.')[0]) : 0;
               checkInTime = DateTime(now.year, now.month, now.day, h, m, s);
             } else {
               checkInTime = now;
             }
           }
             
           _safeSetState(() {
             _workedDuration = now.difference(checkInTime);
             if (_workedDuration.isNegative) _workedDuration = Duration.zero;
           });
        } catch (e) {
          debugPrint("Timer parse error: $e");
        }
      }
    });
  }

  Future<void> _fetchTodayStatus() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    final todayStr = DateTime.now().toIso8601String().split('T')[0];
    try {
      final profile = await _supabase.from('profiles').select('role').eq('id', user.id).maybeSingle();
      
      // Check for approved leave
      final leave = await _supabase.from('leave_requests')
          .select('id, leave_type, is_half_day, half_day_period')
          .eq('user_id', user.id)
          .eq('status', 'approved')
          .lte('start_date', todayStr)
          .gte('end_date', todayStr)
          .maybeSingle();

      final isHoliday = await _attendanceRepo.isHoliday(DateTime.now());
      
      String? halfDayMessageCalculated;
      bool isHalf = false;
      String period = '';
      if (leave != null) {
        isHalf = leave['is_half_day'] ?? false;
        period = leave['half_day_period'] ?? '';
        
        if (isHalf) {
          String timingMsg = "";
          try {
            final shift = await _attendanceRepo.resolveActiveShift(user.id, DateTime.now());
            if (shift != null) {
              final String startStr = shift['start_time'];
              final String endStr = shift['end_time'];
              final DateTime now = DateTime.now();
              final DateTime start = _attendanceRepo.parseShiftTime(startStr, now);
              final DateTime end = _attendanceRepo.parseShiftTime(endStr, now);
              final Duration diff = end.difference(start);
              final DateTime midPoint = start.add(Duration(minutes: diff.inMinutes ~/ 2));
              
              if (period == 'first_half') {
                timingMsg = "\nRequired Login Time: ${DateFormat('hh:mm a').format(midPoint)}";
              } else if (period == 'second_half') {
                timingMsg = "\nRequired Logout Time: ${DateFormat('hh:mm a').format(midPoint)}";
              }
            }
          } catch (e) {
             debugPrint('Error calculating half day shift time: $e');
          }
          
          final prefix = period == 'first_half' ? "1st Half" : (period == 'second_half' ? "2nd Half" : "Half Day");
          halfDayMessageCalculated = "$prefix Leave Approved.$timingMsg";
        }
      }

      if (!mounted) return;

      _safeSetState(() {
        _isAdmin = profile?['role'] == 'admin';
        _onLeave = leave != null;
        _isHoliday = isHoliday;
        
        if (_onLeave) {
          if (isHalf) {
            _halfDayMessage = halfDayMessageCalculated;
          } else {
            final isCL = leave?['leave_type'] == 'casual';
            _restrictionMessage = isCL 
              ? "Access Restricted: You are currently ON_LEAVE today. Portal attendance is disabled."
              : "Access Restricted: You are on UNPAID APPROVED LEAVE today. Portal attendance is disabled.";
          }
        } else if (_isHoliday) {
          _restrictionMessage = "Portal Attendance Disabled: Today is a non-working day (Sunday or Holiday).";
        }

        _attendanceStream = _supabase
            .from('attendance')
            .stream(primaryKey: ['id'])
            .eq('user_id', user.id);
        _isInitLoading = false;
      });
    } catch (e) {
      debugPrint('Error fetching status: $e');
      _safeSetState(() => _isInitLoading = false);
    }
  }

  Future<Position?> _getCurrentAndVerifyLocation() async {
    _safeSetState(() {
      _loading = true;
      _message = "Checking location and WiFi...";
    });

    try {
      // 1. GPS check
      final pos = await _attendanceRepo.getCurrentPosition();
      final distance = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        allowedLat,
        allowedLng,
      );
      if (distance > allowedRadius) {
        _safeSetState(() => _message = "Error: Outside Campus.\nDistance: ${distance.toStringAsFixed(1)}m (Limit: ${allowedRadius.toInt()}m)");
        return null;
      }

      // 2. WiFi check
      final onAllowedWifi = await _isOnAllowedWifi();
      if (!onAllowedWifi) {
        _safeSetState(() => _message = useBssid
            ? "Error: Not connected to allowed WiFi (BSSID mismatch)"
            : "Error: Not connected to allowed WiFi (SSID mismatch)");
        return null;
      }
      return pos;
    } catch (e) {
      _safeSetState(() => _message = "Location/WiFi Error: $e");
      return null;
    } finally {
      _safeSetState(() => _loading = false);
    }
  }

  Future<bool> _refreshSession() async {
    try {
      final response = await _supabase.auth.refreshSession();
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
    if (_restrictionMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_restrictionMessage!), backgroundColor: Colors.red));
      return;
    }
    final pos = await _getCurrentAndVerifyLocation();
    if (pos == null) return;

    _safeSetState(() => _loading = true);
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      await _refreshSession();

      final activeYear = await _supabase
          .from('academic_years')
          .select('id')
          .eq('is_active', true)
          .single();

      await _attendanceRepo.checkIn(user.id, activeYear['id'], pos.latitude, pos.longitude);
      MovementService().startTracking();
      
      _safeSetState(() => _message = "Check-in Successful!");
    } catch (e) {
      _safeSetState(() => _message = _formatErrorMessage(e));
    } finally {
      _safeSetState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    
    final primaryColor = Theme.of(context).colorScheme.primary;

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _attendanceStream,
      builder: (context, snapshot) {
        final records = snapshot.data ?? [];
        final dateStr = DateTime.now().toIso8601String().split('T')[0];
        final todayRecs = records.where((r) => r['date'] == dateStr).toList();
        final todayAttendance = todayRecs.isNotEmpty ? todayRecs.first : null;

        // Sync to state for handleCheckOut
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _todayAttendance != todayAttendance) {
            _safeSetState(() {
              _todayAttendance = todayAttendance;
            });
            
            if (todayAttendance != null) {
              if (todayAttendance['check_out'] != null) {
                // Static calculation
                _liveTimer?.cancel();
                final checkInStr = todayAttendance['check_in'];
                final checkOutStr = todayAttendance['check_out'];
                try {
                  final now = DateTime.now();
                  DateTime tIn;
                  DateTime tOut;

                  if (checkInStr.contains('T')) {
                    tIn = DateTime.parse(checkInStr).toLocal();
                  } else {
                    final inParts = checkInStr.split(':');
                    tIn = DateTime(now.year, now.month, now.day, int.parse(inParts[0]), int.parse(inParts[1]), inParts.length >= 3 ? int.parse(inParts[2].split('.')[0]) : 0);
                  }

                  if (checkOutStr.contains('T')) {
                    tOut = DateTime.parse(checkOutStr).toLocal();
                  } else {
                    final outParts = checkOutStr.split(':');
                    tOut = DateTime(now.year, now.month, now.day, int.parse(outParts[0]), int.parse(outParts[1]), outParts.length >= 3 ? int.parse(outParts[2].split('.')[0]) : 0);
                  }
                  
                  _safeSetState(() {
                    _workedDuration = tOut.difference(tIn);
                  });
                } catch(e) {
                  debugPrint('Time parse error: $e');
                }
              } else {
                // Not checked out yet, start live timer
                _startTimer();
              }
            } else {
               _liveTimer?.cancel();
               _safeSetState(() => _workedDuration = Duration.zero);
            }
          }
        });
        
        final canCheckIn = todayAttendance == null && _restrictionMessage == null;
        final canCheckOut = todayAttendance != null && todayAttendance['check_out'] == null && _restrictionMessage == null;
        
        String dynamicMessage = _message;
        if (todayAttendance != null) {
          if (todayAttendance['check_out'] != null) {
            dynamicMessage = "Complete for today. Have a great day!";
          } else {
            dynamicMessage = "Checked in. Don't forget to check out!";
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: Text('Campus Attendance', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          ),
          body: _buildBody(context, primaryColor, canCheckIn, canCheckOut, dynamicMessage, todayAttendance),
        );
      }
    );
  }

  Widget _buildBody(BuildContext context, Color primaryColor, bool canCheckIn, bool canCheckOut, String message, Map<String, dynamic>? todayAttendance) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final compact = ResponsiveUtil.isCompactWidth(width);
        final ultraCompact = ResponsiveUtil.isUltraCompactWidth(width);
        final padding = ultraCompact ? 12.0 : (compact ? 16.0 : 24.0);
        final iconPadding = ultraCompact ? 20.0 : (compact ? 24.0 : 32.0);
        final iconSize = ultraCompact ? 64.0 : (compact ? 80.0 : 100.0);
        final titleSize = ultraCompact ? 20.0 : 24.0;
        final buttonFontSize = ultraCompact ? 14.0 : 16.0;

        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(padding),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.all(iconPadding),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isAdmin == true ? Icons.admin_panel_settings_rounded : Icons.location_history_rounded,
                    size: iconSize,
                    color: primaryColor,
                  ),
                ),
                SizedBox(height: ultraCompact ? 24 : 40),
                Text(
                  _isAdmin == true ? 'Administrative Role' : 'Ready to begin?',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: titleSize,
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(horizontal: ultraCompact ? 14 : 20, vertical: ultraCompact ? 14 : 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      )
                    ],
                  ),
                  child: Text(
                    _isAdmin == true 
                      ? "Administrators are not required to mark attendance records." 
                      : (_restrictionMessage ?? _halfDayMessage ?? message),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      fontSize: compact ? 14 : 15,
                      color: _restrictionMessage != null ? Colors.redAccent : (_halfDayMessage != null ? Colors.blueAccent : Colors.black87),
                      fontWeight: FontWeight.w500,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (todayAttendance != null && _todayAttendance?['check_in'] != null)
                  _buildLiveTimer(),
                const SizedBox(height: 24),
                if (_isAdmin == true)
                  const SizedBox.shrink()
                else if (_restrictionMessage != null)
                  Container(
                    padding: EdgeInsets.all(ultraCompact ? 12 : 16),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.2)),
                    ),
                    child: ultraCompact
                        ? Column(
                            children: [
                              const Icon(Icons.info_outline_rounded, color: Colors.redAccent),
                              const SizedBox(height: 8),
                              Text(
                                'Marking attendance is disabled during leave or holidays.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.outfit(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              const Icon(Icons.info_outline_rounded, color: Colors.redAccent),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Marking attendance is disabled during leave or holidays.',
                                  style: GoogleFonts.outfit(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                  )
                else ...[
                  SizedBox(
                    width: double.infinity,
                    height: 60,
                    child: ElevatedButton(
                      onPressed: (canCheckIn && !_loading) ? _handleCheckIn : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE2FF00),
                        disabledBackgroundColor: Colors.grey.shade200,
                        foregroundColor: Colors.black,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      child: _loading
                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.login_rounded, size: 24),
                                  const SizedBox(width: 12),
                                  Text(
                                    'CLOCK IN',
                                    style: GoogleFonts.outfit(
                                      fontSize: buttonFontSize,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1.1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 60,
                    child: ElevatedButton(
                      onPressed: (canCheckOut && !_loading) ? () => _handleCheckOutWithData(todayAttendance) : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE2FF00),
                        disabledBackgroundColor: Colors.grey.shade200,
                        foregroundColor: Colors.black,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      child: _loading
                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.logout_rounded, size: 24),
                                  const SizedBox(width: 12),
                                  Text(
                                    'CLOCK OUT',
                                    style: GoogleFonts.outfit(
                                      fontSize: buttonFontSize,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1.1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                if (ultraCompact)
                  Column(
                    children: [
                      Icon(Icons.lock_clock_rounded, size: 14, color: Colors.black26),
                      const SizedBox(height: 6),
                      Text(
                        'Precision required within 50m of campus',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(fontSize: 12, color: Colors.black26),
                      ),
                    ],
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_clock_rounded, size: 14, color: Colors.black26),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Precision required within 50m of campus',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.outfit(fontSize: 12, color: Colors.black26),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleCheckOutWithData(Map<String, dynamic>? todayAttendance) async {
    if (todayAttendance == null) return;
    
    final pos = await _getCurrentAndVerifyLocation();
    if (pos == null) return;

    _safeSetState(() => _loading = true);
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      await _refreshSession();

      await _attendanceRepo.checkOut(todayAttendance['id'], pos.latitude, pos.longitude);
      MovementService().stopTracking();

      _safeSetState(() => _message = "Check-out Successful!");
    } catch (e) {
      _safeSetState(() => _message = _formatErrorMessage(e));
    } finally {
      _safeSetState(() => _loading = false);
    }
  }

  Widget _buildLiveTimer() {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(_workedDuration.inHours);
    final minutes = twoDigits(_workedDuration.inMinutes.remainder(60));
    final seconds = twoDigits(_workedDuration.inSeconds.remainder(60));

    final isRequiredMet = _workedDuration.inHours >= 8;
    final isHalfMet = _workedDuration.inHours >= 4 && !isRequiredMet;

    Color timerColor = Colors.white70;
    if (isRequiredMet) { timerColor = Colors.greenAccent; }
    else if (isHalfMet) { timerColor = Colors.orangeAccent; }

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = ResponsiveUtil.isCompactWidth(constraints.maxWidth);
        final ultraCompact = ResponsiveUtil.isUltraCompactWidth(constraints.maxWidth);
        return Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(vertical: compact ? 20 : 24, horizontal: compact ? 16 : 32),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1210),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 15,
                offset: const Offset(0, 8),
              )
            ],
          ),
          child: Column(
            children: [
              Text(
                'TOTAL WORKED HOURS',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: ultraCompact ? 10 : 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: ultraCompact ? 1.2 : 2,
                  color: Colors.white38,
                ),
              ),
              const SizedBox(height: 12),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$hours:$minutes:$seconds',
                  style: GoogleFonts.redHatMono(
                    fontSize: ultraCompact ? 32 : (compact ? 40 : 48),
                    fontWeight: FontWeight.bold,
                    color: timerColor,
                    letterSpacing: ultraCompact ? 1.5 : (compact ? 2.5 : 4),
                  ),
                ),
              ),
              if (isRequiredMet) ...[
                const SizedBox(height: 8),
                Text('Full Day Logged ✓', textAlign: TextAlign.center, style: GoogleFonts.outfit(color: Colors.greenAccent, fontSize: 13, fontWeight: FontWeight.bold)),
              ] else if (isHalfMet) ...[
                const SizedBox(height: 8),
                Text('Half Day Reached (4h)', textAlign: TextAlign.center, style: GoogleFonts.outfit(color: Colors.orangeAccent, fontSize: 13, fontWeight: FontWeight.bold)),
              ]
            ],
          ),
        );
      },
    );
  }
}
