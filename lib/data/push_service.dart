import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';
import '../core/logging/app_log.dart';

/// Background messages are shown by the system. Nothing to do here.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {}

/// What the app can tell the user about notifications on this device.
enum PushStatus {
  /// Firebase is not configured on this build, or the platform is not Android.
  unsupported,

  /// Permission was never requested. Show the in-app card (ux.md 2.7).
  notDetermined,

  granted,

  /// Requested and refused. Only the system settings can turn it on now.
  denied,
}

/// Push (Phase 5). Off unless Firebase is configured with --dart-define values.
/// Never prompts on first launch (ux.md 2.7): [start] initializes handlers and
/// registers if already authorized; [requestPermissionAndRegister] asks only
/// after the user agrees to the in-app prompt inside a room.
class PushService {
  PushService({
    required this.client,
    required this.prefs,
    required this.onOpenRoom,
    this.onOpenPath,
  });

  static const _tag = 'push';
  static const _channelId = 'messages';
  static const _dismissedKey = 'push_prompt_dismissed';
  static const _askedKey = 'push_permission_asked';
  static const _notificationsChannel = MethodChannel(
    'com.jamify.jamify/notifications',
  );

  final SupabaseClient client;
  final SharedPreferences prefs;
  final void Function(String roomId) onOpenRoom;

  /// Opens an app route (friend requests and room invites open the friends screen).
  final void Function(String path)? onOpenPath;

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<String>? _refresh;
  StreamSubscription<RemoteMessage>? _foreground;
  StreamSubscription<RemoteMessage>? _opened;

  bool _started = false;

  bool get isSupported =>
      Env.isFirebaseConfigured &&
      defaultTargetPlatform == TargetPlatform.android;

  /// Current state for the card and the settings screen.
  ///
  /// On Android, Firebase reports `denied` until notifications are allowed, and it
  /// never reports "not asked". So we remember whether we have asked ourselves.
  Future<PushStatus> status() async {
    if (!isSupported || !_started) return PushStatus.unsupported;
    try {
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        return PushStatus.granted;
      }
    } catch (error) {
      AppLog.warn(_tag, 'status check failed', error: error);
      return PushStatus.unsupported;
    }
    return prefs.getBool(_askedKey) == true
        ? PushStatus.denied
        : PushStatus.notDetermined;
  }

  /// The status to show in the in-room card, or null when no card should appear.
  /// A "Not now" choice is kept across launches; settings always offers the switch.
  Future<PushStatus?> promptToShow() async {
    if (prefs.getBool(_dismissedKey) == true) return null;
    final current = await status();
    return current == PushStatus.notDetermined || current == PushStatus.denied
        ? current
        : null;
  }

  /// "Not now" on the in-room card. Saved, so the card does not come back on every launch.
  Future<void> dismissPrompt() => prefs.setBool(_dismissedKey, true);

  /// Opens this app's notification settings (for the denied state).
  Future<void> openSystemNotificationSettings() async {
    try {
      await _notificationsChannel.invokeMethod<void>(
        'openAppNotificationSettings',
      );
    } on PlatformException catch (error) {
      AppLog.warn(_tag, 'could not open settings', error: error);
    }
  }

  /// Opens this app's system settings page (to re-allow a denied microphone or camera).
  Future<void> openAppSettings() async {
    try {
      await _notificationsChannel.invokeMethod<void>('openAppSettings');
    } on PlatformException catch (error) {
      AppLog.warn(_tag, 'could not open app settings', error: error);
    }
  }

  /// Opens the battery optimization list (optional tip when pushes arrive late).
  Future<void> openBatterySettings() async {
    try {
      await _notificationsChannel.invokeMethod<void>('openBatterySettings');
    } on PlatformException catch (error) {
      AppLog.warn(_tag, 'could not open battery settings', error: error);
    }
  }

  /// Initializes Firebase and notification handlers without triggering a system
  /// permission prompt. If permission is already granted, registers the token.
  Future<void> start() async {
    if (_started || !isSupported) return;
    _started = true;

    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: Env.firebaseApiKey,
          appId: Env.firebaseAppId,
          messagingSenderId: Env.firebaseSenderId,
          projectId: Env.firebaseProjectId,
        ),
      );
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload == null || payload.isEmpty) return;
          if (payload.startsWith('/')) {
            onOpenPath?.call(payload);
          } else {
            onOpenRoom(payload);
          }
        },
      );
      await _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              _channelId,
              'Messages',
              description: 'New messages in your rooms',
              importance: Importance.high,
            ),
          );

      final messaging = FirebaseMessaging.instance;
      _foreground = FirebaseMessaging.onMessage.listen(_showForeground);
      _opened = FirebaseMessaging.onMessageOpenedApp.listen(_openFrom);
      final initial = await messaging.getInitialMessage();
      if (initial != null) _openFrom(initial);

      final settings = await messaging.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await _registerCurrentToken(messaging);
      }
    } catch (error) {
      AppLog.warn(_tag, 'push disabled', error: error);
    }
  }

  /// Called after the user taps "Enable" on the in-app card, or in settings.
  Future<void> requestPermissionAndRegister() async {
    if (!isSupported) return;
    if (!_started) await start();
    try {
      await prefs.setBool(_askedKey, true);
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await _registerCurrentToken(messaging);
      }
    } catch (error) {
      AppLog.warn(_tag, 'permission request failed', error: error);
    }
  }

  Future<void> _registerCurrentToken(FirebaseMessaging messaging) async {
    // send-push needs the FCM registration token (HTTP v1 `token` target). The newer
    // onRegistered stream yields the Installation ID, which is a different identifier.
    // ignore: deprecated_member_use
    final token = await messaging.getToken();
    if (token != null) await _register(token);
    // ignore: deprecated_member_use
    _refresh ??= messaging.onTokenRefresh.listen(_register);
  }

  /// Signing out: this phone must stop getting the account's notifications.
  Future<void> unregister() async {
    if (!isSupported || !_started) return;
    try {
      final messaging = FirebaseMessaging.instance;
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) {
        await client.rpc('unregister_device_token', params: {'p_token': token});
      }
      // ignore: deprecated_member_use
      await messaging.deleteToken();
    } catch (error) {
      AppLog.warn(_tag, 'token removal failed', error: error);
    }
  }

  Future<void> _register(String token) async {
    try {
      await client.rpc(
        'register_device_token',
        params: {'p_token': token, 'p_platform': 'android'},
      );
    } catch (error) {
      AppLog.warn(_tag, 'token registration failed', error: error);
    }
  }

  /// Foreground messages get the same per-room notification slot as background ones
  /// (one conversation, updated in place, with the sender's name).
  Future<void> _showForeground(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    final roomId = message.data['room_id'] as String?;
    final path = _socialPath(message.data);
    final slot = roomId ?? path ?? message.messageId;
    final sender = message.data['sender_name'] as String?;
    final roomLabel = message.data['room_label'] as String?;
    final body = notification.body ?? '';
    await _local.show(
      id: slot?.hashCode ?? message.hashCode,
      title: notification.title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Messages',
          channelDescription: 'New messages in your rooms',
          importance: Importance.max,
          priority: Priority.max,
          tag: slot,
          category: AndroidNotificationCategory.message,
          styleInformation: sender == null
              ? null
              : MessagingStyleInformation(
                  Person(name: sender, key: sender),
                  conversationTitle: roomLabel,
                  groupConversation: roomLabel != null,
                  messages: [
                    Message(
                      body,
                      DateTime.now(),
                      Person(name: sender, key: sender),
                    ),
                  ],
                ),
        ),
      ),
      payload: roomId ?? path,
    );
  }

  /// Friend requests, accepted requests, and room invites all open the friends screen.
  static String? _socialPath(Map<String, dynamic> data) {
    final type = data['type'] as String?;
    return type == 'friend_request' ||
            type == 'friend_accepted' ||
            type == 'room_invite'
        ? '/friends'
        : null;
  }

  void _openFrom(RemoteMessage message) {
    final roomId = message.data['room_id'] as String?;
    if (roomId != null && roomId.isNotEmpty) {
      onOpenRoom(roomId);
      return;
    }
    final path = _socialPath(message.data);
    if (path != null) onOpenPath?.call(path);
  }

  Future<void> dispose() async {
    await _refresh?.cancel();
    await _foreground?.cancel();
    await _opened?.cancel();
  }
}
