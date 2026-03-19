import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/admin/admin_leave_management_screen.dart';
import '../../features/admin/academic_year_screen.dart';
import '../../features/admin/admin_attendance_reports_screen.dart';
import '../../features/admin/financial_report_screen.dart';
import '../../features/attendance/leave_status_screen.dart';
import '../../features/attendance/teacher_attendance_history_screen.dart';
import '../../features/fee/fee_management_screen.dart';
import '../../features/salary/salary_advances_screen.dart';
import '../../features/profile/staff_documents_screen.dart';
import '../../features/calendar/calendar_screen.dart';
import '../../core/utils/stream_resilience.dart';
import '../../features/admin/admin_attendance_correction_review_screen.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _mobileNotifier = FlutterLocalNotificationsPlugin();
  final _supabase = Supabase.instance.client;
  StreamSubscription? _notificationSubscription;
  late StreamSubscription<AuthState> _authSubscription;
  GlobalKey<NavigatorState>? _navigatorKey;

  // Session start time — only show notifications created AFTER the app opened
  DateTime _sessionStart = DateTime.now();

  // Track IDs shown in this session to prevent duplicates
  final Set<String> _shownNotificationIds = {};

  Future<void> initialize(GlobalKey<NavigatorState> navigatorKey) async {
    _navigatorKey = navigatorKey;
    _sessionStart = DateTime.now();

    // 1. Initialize Desktop Notifier (Windows/Linux)
    // 1. Initialize Desktop Notifier (Windows/Linux)
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
      await localNotifier.setup(
        appName: 'Shiksha Niketan',
        shortcutPolicy: ShortcutPolicy.ignore,
      );
    }

    // 2. Initialize Mobile & macOS Notifier
    // 2. Initialize Mobile & macOS Notifier
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      final InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _mobileNotifier.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse details) {
          if (details.payload != null) {
            handleNotificationClick(details.payload!);
          }
        },
      );

      // Request Android 13+ notification permission
      // Request Android 13+ notification permission
      if (!kIsWeb && Platform.isAndroid) {
        final androidPlugin = _mobileNotifier
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      }
      if (!kIsWeb && Platform.isIOS) {
        final iosPlugin = _mobileNotifier
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        await iosPlugin?.requestPermissions(alert: true, badge: true, sound: true);
      }
    }

    // 3. Start listening if already logged in
    if (_supabase.auth.currentUser != null) {
      _listenToNotifications();
    }

    // 4. Re-subscribe on auth changes
    _authSubscription = _supabase.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn) {
        _sessionStart = DateTime.now();
        _shownNotificationIds.clear();
        _listenToNotifications();
      } else if (data.event == AuthChangeEvent.signedOut) {
        _notificationSubscription?.cancel();
        _notificationSubscription = null;
        _shownNotificationIds.clear();
      }
    });
  }

  void _listenToNotifications() {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    _notificationSubscription?.cancel();

    _notificationSubscription = StreamResilience.resilientStream(
      () => _supabase
          .from('notifications')
          .stream(primaryKey: ['id'])
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(20),
      debugLabel: 'PushNotifications',
    ).listen((List<Map<String, dynamic>> data) {
          if (data.isEmpty) return;

          for (final notification in data) {
            final String id = notification['id'].toString();
            final bool isRead = notification['is_read'] == true;

            // Skip already-shown or already-read notifications
            if (isRead || _shownNotificationIds.contains(id)) continue;

            // Only show notifications created AFTER this session started
            final createdAt = DateTime.tryParse(notification['created_at'] ?? '');
            if (createdAt == null || createdAt.isBefore(_sessionStart)) {
              // Mark seen to avoid re-processing but don't pop a toast
              _shownNotificationIds.add(id);
              continue;
            }

            _shownNotificationIds.add(id);
            showPushNotification(
              id: id.hashCode,
              title: notification['title'] ?? 'Campus Alert',
              body: notification['message'] ?? '',
              type: notification['type'] ?? 'info',
            );
          }
        });
  }

  Future<void> showPushNotification({
    required int id,
    required String title,
    required String body,
    String? type,
  }) async {
    try {
      if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
        final notification = LocalNotification(
          title: title,
          body: body,
          silent: false,
        );
        
        notification.onClick = () {
          if (type != null) {
            handleNotificationClick(type);
          }
        };

        await notification.show();
      } else if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
        const androidDetails = AndroidNotificationDetails(
          'campus_alerts',
          'Campus Alerts',
          channelDescription: 'Important school alerts and updates',
          importance: Importance.max,
          priority: Priority.high,
          showWhen: true,
          icon: '@mipmap/ic_launcher',
        );
        const darwinDetails = DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        );
        const details = NotificationDetails(
          android: androidDetails,
          iOS: darwinDetails,
          macOS: darwinDetails,
        );

        await _mobileNotifier.show(
          id: id,
          title: title,
          body: body,
          notificationDetails: details,
          payload: type,
        );
      }
    } catch (e) {
      debugPrint('Error showing push notification: $e');
    }
  }

  // ─── Insert helpers ──────────────────────────────────────────────────────────

  /// Send to all admins
  Future<void> notifyAdmins({
    required String title,
    required String message,
    required String type,
  }) async {
    try {
      final admins = await _supabase.from('profiles').select('id').eq('role', 'admin');
      if (admins.isNotEmpty) {
        final rows = (admins as List).map((a) => {
          'user_id': a['id'],
          'title': title,
          'message': message,
          'type': type,
          'target_role': 'admin',
          'is_read': false,
        }).toList();
        await _supabase.from('notifications').insert(rows);
      }
    } catch (e) {
      debugPrint('notifyAdmins error: $e');
    }
  }

  /// Send to a specific user (e.g. teacher getting leave approved)
  Future<void> notifyUser({
    required String userId,
    required String title,
    required String message,
    required String type,
  }) async {
    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': type,
        'is_read': false,
      });
    } catch (e) {
      debugPrint('notifyUser error ($userId): $e');
    }
  }

  /// Send to all users with a specific role (admin sees only admin msgs, teacher sees only teacher msgs)
  Future<void> notifyRole({
    required String role,
    required String title,
    required String message,
    required String type,
  }) async {
    try {
      final users = await _supabase.from('profiles').select('id').eq('role', role);
      if (users.isNotEmpty) {
        final rows = (users as List).map((u) => {
          'user_id': u['id'],
          'title': title,
          'message': message,
          'type': type,
          'target_role': role,
          'is_read': false,
        }).toList();
        await _supabase.from('notifications').insert(rows);
      }
    } catch (e) {
      debugPrint('notifyRole($role) error: $e');
    }
  }

  /// Broadcast to everyone (all staff)
  Future<void> notifyAll({
    required String title,
    required String message,
    required String type,
  }) async {
    try {
      final users = await _supabase.from('profiles').select('id');
      if (users.isNotEmpty) {
        final rows = (users as List).map((u) => {
          'user_id': u['id'],
          'title': title,
          'message': message,
          'type': type,
          'is_read': false,
        }).toList();
        await _supabase.from('notifications').insert(rows);
      }
    } catch (e) {
      debugPrint('notifyAll error: $e');
    }
  }

  Future<void> handleNotificationClick(String payload) async {
    if (_navigatorKey == null || _navigatorKey?.currentState == null) {
      debugPrint('Navigator key or state is null, cannot redirect.');
      return;
    }

    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final profile = await _supabase.from('profiles').select('role').eq('id', userId).single();
      final role = profile['role'];
      final String type = payload;
      final String typeLower = type.toLowerCase();

      Widget? target;

      if (type == 'leave' || typeLower.contains('leave')) {
        target = (role == 'admin') ? const AdminLeaveManagementScreen() : const LeaveStatusScreen();
      } else if (type == 'attendance_correction' || typeLower.contains('correction')) {
        target = (role == 'admin') ? AdminAttendanceCorrectionReviewScreen() : const TeacherAttendanceHistoryScreen();
      } else if (type == 'salary_alert' || typeLower.contains('salary')) {
        target = (role == 'admin') ? const FinancialReportScreen() : const StaffDocumentsScreen();
      } else if (type == 'attendance_alert' || typeLower.contains('attendance')) {
        target = (role == 'admin') ? const AdminAttendanceReportsScreen() : const TeacherAttendanceHistoryScreen();
      } else if (type == 'advance_status' || type == 'advance_request' || typeLower.contains('advance')) {
        target = const SalaryAdvancesScreen();
      } else if (type == 'fee_reminder' || type == 'fee' || typeLower.contains('fee')) {
        if (role == 'admin') target = const FeeManagementScreen();
      } else if (type == 'academic' || typeLower.contains('session') || typeLower.contains('academic')) {
        target = (role == 'admin') ? const AcademicYearScreen() : null;
      } else if (typeLower.contains('calendar') || typeLower.contains('holiday') || typeLower.contains('event') || typeLower.contains('reminder')) {
        target = const CalendarScreen(initialIndex: 2);
      }

      if (target != null) {
        await _navigatorKey!.currentState!.push(
          MaterialPageRoute(builder: (_) => target!),
        );
      }
    } catch (e) {
      debugPrint('handleNotificationClick error: $e');
    }
  }

  void dispose() {
    _notificationSubscription?.cancel();
    _authSubscription.cancel();
  }
}
