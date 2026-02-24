import 'dart:io';
import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _mobileNotifier = FlutterLocalNotificationsPlugin();
  final _supabase = Supabase.instance.client;
  StreamSubscription? _notificationSubscription;
  late StreamSubscription<AuthState> _authSubscription;
  
  // Track IDs shown in this session to prevent duplicates
  final Set<String> _shownNotificationIds = {};

  Future<void> initialize() async {
    // 1. Initialize Desktop Notifier (Windows/Linux)
    if (Platform.isWindows || Platform.isLinux) {
      await localNotifier.setup(
        appName: 'Shiksha Niketan',
        shortcutPolicy: ShortcutPolicy.requireCreate,
      );
    }

    // 2. Initialize Mobile & macOS Notifier
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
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
          debugPrint('Notification clicked: ${details.payload}');
        },
      );
    }

    // 3. Listen to Auth State
    if (_supabase.auth.currentUser != null) {
      _listenToNotifications();
    }

    _authSubscription = _supabase.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn) {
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

    _notificationSubscription = _supabase
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .listen((List<Map<String, dynamic>> data) {
          if (data.isEmpty) return;

          final now = DateTime.now();
          
          for (final notification in data) {
            final String id = notification['id'].toString();
            final bool isRead = notification['is_read'] == true;
            
            if (isRead || _shownNotificationIds.contains(id)) continue;

            final createdAt = DateTime.tryParse(notification['created_at'] ?? '') ?? now;
            // Only show if created in the last 60 seconds to avoid burst on login
            if (now.difference(createdAt).inSeconds.abs() < 60) {
              _shownNotificationIds.add(id);
              showPushNotification(
                id: id.hashCode,
                title: notification['title'] ?? 'Campus Alert',
                body: notification['message'] ?? '',
              );
            } else {
              // Mark as "seen" but don't show toast for old notifications
              _shownNotificationIds.add(id);
            }
          }
        });
  }

  Future<void> showPushNotification({required int id, required String title, required String body}) async {
    try {
      if (Platform.isWindows || Platform.isLinux) {
        LocalNotification notification = LocalNotification(
          title: title,
          body: body,
          silent: false,
        );
        notification.show();
      } else if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
        const androidDetails = AndroidNotificationDetails(
          'campus_alerts',
          'Campus Alerts',
          importance: Importance.max,
          priority: Priority.high,
          showWhen: true,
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
        );
      }
    } catch (e) {
      debugPrint('Error showing push notification: $e');
    }
  }
}
