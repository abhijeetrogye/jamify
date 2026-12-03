import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';
import '../core/logging/app_log.dart';
import '../services/supabase/supabase_bootstrap.dart';
import 'chat_service.dart';
import 'clock_service.dart';
import 'local/app_database.dart';

const _pushChannelId = 'messages_v2';
const _callChannelId = 'calls_v1';

FirebaseOptions get _firebaseOptions => FirebaseOptions(
  apiKey: Env.firebaseApiKey,
  appId: Env.firebaseAppId,
  messagingSenderId: Env.firebaseSenderId,
  projectId: Env.firebaseProjectId,
);

/// A data push woke the process. Save the message, then show the banner.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await _ensureFirebase();
    if (message.data['type'] != 'call') {
      await _savePushInbox(message.data);
    }
    await showPushBanner(message.data);
  } catch (error) {
    AppLog.warn('push', 'background ingest failed', error: error);
  }
}

Future<void> _ensureFirebase() async {
  if (!Env.isFirebaseConfigured || Firebase.apps.isNotEmpty) return;
  await Firebase.initializeApp(options: _firebaseOptions);
}

/// Writes undelivered messages for [data]'s room into the local database.
Future<void> _savePushInbox(Map<String, dynamic> data) async {
  final roomId = data['room_id'] as String?;
  if (roomId == null || roomId.isEmpty || !Env.isSupabaseConfigured) return;
  await initSupabase();
  final client = Supabase.instance.client;
  if (client.auth.currentUser == null) return;
  final db = await AppDatabase.open();
  try {
    final chat = ChatService(
      db: db,
      client: client,
      clock: ClockService(client),
    );
    await chat.catchUp(roomId);
  } finally {
    await db.close();
  }
}

/// Banner the app posts itself, after the message is on disk.
Future<void> showPushBanner(
  Map<String, dynamic> data, {
  FlutterLocalNotificationsPlugin? plugin,
}) async {
  final title = data['title'] as String?;
  final body = data['body'] as String?;
  if ((title == null || title.isEmpty) && (body == null || body.isEmpty)) {
    return;
  }
  final local = plugin ?? FlutterLocalNotificationsPlugin();
  final isCall = data['type'] == 'call';
  final channel = isCall
      ? const AndroidNotificationChannel(
          _callChannelId,
          'Calls',
          description: 'Incoming voice and video calls',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        )
      : const AndroidNotificationChannel(
          _pushChannelId,
          'Messages',
          description: 'New messages in your rooms',
          importance: Importance.max,
        );
  if (plugin == null) {
    await local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
  }
  await local
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);

  final roomId = data['room_id'] as String?;
  final path = _socialPathOf(data);
  final slot = (data['tag'] as String?) ?? roomId ?? path ?? title;
  final sender = data['sender_name'] as String?;
  final roomLabel = data['room_label'] as String?;
  await local.show(
    id: slot?.hashCode ?? (title ?? body ?? '').hashCode,
    title: title,
    body: body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        importance: Importance.max,
        priority: Priority.max,
        tag: slot,
        category: isCall
            ? AndroidNotificationCategory.call
            : AndroidNotificationCategory.message,
        fullScreenIntent: isCall,
        audioAttributesUsage: isCall
            ? AudioAttributesUsage.notificationRingtone
            : AudioAttributesUsage.notification,
        styleInformation: sender == null || isCall
            ? null
            : MessagingStyleInformation(
                Person(name: sender, key: sender),
                conversationTitle: roomLabel,
                groupConversation: roomLabel != null,
                messages: [
                  Message(
                    body ?? '',
                    DateTime.now(),
                    Person(name: sender, key: sender),
                  ),
                ],
              ),
      ),
    ),
    payload: (roomId != null && roomId.isNotEmpty) ? roomId : path,
  );
}

/// Clears the ringing banner when the call is answered, declined, or missed.
Future<void> dismissIncomingCall(String callId) async {
  try {
    final tag = 'call_$callId';
    await FlutterLocalNotificationsPlugin().cancel(id: tag.hashCode, tag: tag);
  } catch (_) {}
}

String? _socialPathOf(Map<String, dynamic> data) {
  final type = data['type'] as String?;
  return type == 'friend_request' ||
          type == 'friend_accepted' ||
          type == 'room_invite'
      ? '/friends'
      : null;
}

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
    this.onInbox,
  });

  static const _tag = 'push';
  static const _channelId = _pushChannelId;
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

  /// Saves the pushed room on this process's database before the banner is shown.
  final Future<void> Function(String roomId)? onInbox;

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
      await _ensureFirebase();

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
      final androidPlugin = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          'Messages',
          description: 'New messages in your rooms',
          importance: Importance.max,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _callChannelId,
          'Calls',
          description: 'Incoming voice and video calls',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        ),
      );

      final launched = await _local.getNotificationAppLaunchDetails();
      final launchPayload = launched?.notificationResponse?.payload;
      if ((launched?.didNotificationLaunchApp ?? false) &&
          launchPayload != null &&
          launchPayload.isNotEmpty) {
        if (launchPayload.startsWith('/')) {
          onOpenPath?.call(launchPayload);
        } else {
          onOpenRoom(launchPayload);
        }
      }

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

  /// The app is open. Save on this database, then show the same banner.
  Future<void> _showForeground(RemoteMessage message) async {
    final data = Map<String, dynamic>.from(message.data);
    final notification = message.notification;
    data.putIfAbsent('title', () => notification?.title ?? '');
    data.putIfAbsent('body', () => notification?.body ?? '');
    if (data['type'] == 'call') return;
    final roomId = data['room_id'] as String?;
    if (roomId != null && roomId.isNotEmpty) {
      try {
        await onInbox?.call(roomId);
      } catch (error) {
        AppLog.warn(_tag, 'inbox save failed', error: error);
      }
    }
    await showPushBanner(data, plugin: _local);
  }

  void _openFrom(RemoteMessage message) {
    final roomId = message.data['room_id'] as String?;
    if (roomId != null && roomId.isNotEmpty) {
      onOpenRoom(roomId);
      return;
    }
    final path = _socialPathOf(message.data);
    if (path != null) onOpenPath?.call(path);
  }

  Future<void> dispose() async {
    await _refresh?.cancel();
    await _foreground?.cancel();
    await _opened?.cancel();
  }
}
