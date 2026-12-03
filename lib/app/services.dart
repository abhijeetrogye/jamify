import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/chat_service.dart';
import '../data/presence_service.dart';
import '../data/push_service.dart';
import '../data/social_service.dart';
import '../features/calls/call_controller.dart';
import 'router.dart';
import '../data/clock_service.dart';
import '../data/local/app_database.dart';
import '../data/media_service.dart';
import '../data/music_service.dart';
import '../data/outbox.dart';
import '../data/voice_service.dart';
import '../data/room_channel.dart';
import '../features/player/auto_join.dart';
import '../features/player/player_host.dart';
import 'preferences.dart';

/// Overridden in main.dart with the opened database.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('appDatabaseProvider is overridden in main.dart');
});

/// Overridden in main.dart with the persisted device id (MUS-19 takeover needs it).
final deviceIdProvider = Provider<String>((ref) {
  throw UnimplementedError('deviceIdProvider is overridden in main.dart');
});

final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// Current signed-in user id. Read only after sign-in (entry screen).
String currentUserId() => Supabase.instance.client.auth.currentUser?.id ?? '';

final clockServiceProvider = Provider<ClockService>((ref) {
  return ClockService(Supabase.instance.client);
});

final chatServiceProvider = Provider<ChatService>((ref) {
  return ChatService(
    db: ref.watch(appDatabaseProvider),
    client: Supabase.instance.client,
    clock: ref.watch(clockServiceProvider),
  );
});

final musicServiceProvider = Provider<MusicService>((ref) {
  return MusicService(Supabase.instance.client);
});

/// Photos, files, and voice notes: picking, compressing, download cache, save, open.
final mediaServiceProvider = Provider<MediaService>((ref) {
  return MediaService(
    client: Supabase.instance.client,
    chat: ref.watch(chatServiceProvider),
  );
});

/// Voice note playback. One note at a time; pauses the shared music on this device while it plays.
final voicePlaybackProvider = Provider<VoicePlayback>((ref) {
  final playback = VoicePlayback(
    media: ref.watch(mediaServiceProvider),
    chat: ref.watch(chatServiceProvider),
  );
  ref.onDispose(playback.dispose);
  return playback;
});

/// Voice note recorder for the room composer.
final voiceRecorderProvider = Provider<VoiceRecorder>((ref) {
  final recorder = VoiceRecorder(playback: ref.watch(voicePlaybackProvider));
  ref.onDispose(recorder.dispose);
  return recorder;
});

/// Active instances once created (so app lifecycle & rooms list don't spin them up early).
RoomSessions? activeRoomSessions;
Outbox? activeOutbox;
PlayerHost? activePlayerHost;

/// Per-room last message and unread count from the local DB (F-103).
/// Returns empty map if the local DB isn't mounted (e.g. Phase 1 widget tests).
final roomPreviewsProvider = StreamProvider<Map<String, RoomPreview>>((ref) {
  try {
    return ref.watch(chatServiceProvider).watchRoomPreviews();
  } on UnimplementedError {
    return Stream.value(const {});
  }
});

final outboxProvider = Provider<Outbox>((ref) {
  final outbox = Outbox(
    db: ref.watch(appDatabaseProvider),
    client: Supabase.instance.client,
    chat: ref.watch(chatServiceProvider),
  );
  outbox.start();
  activeOutbox = outbox;
  ref.onDispose(() {
    if (identical(activeOutbox, outbox)) activeOutbox = null;
    outbox.dispose();
  });
  return outbox;
});

final roomSessionsProvider = Provider<RoomSessions>((ref) {
  final sessions = RoomSessions(
    client: Supabase.instance.client,
    chat: ref.watch(chatServiceProvider),
    outbox: ref.watch(outboxProvider),
    music: ref.watch(musicServiceProvider),
    userId: currentUserId(),
    deviceId: ref.watch(deviceIdProvider),
  );
  activeRoomSessions = sessions;
  ref.onDispose(() {
    if (identical(activeRoomSessions, sessions)) activeRoomSessions = null;
    sessions.dispose();
  });
  return sessions;
});

/// Who has the app open right now. Started on the home screen after sign-in.
PresenceService? activePresence;

final presenceServiceProvider = Provider<PresenceService>((ref) {
  final service = PresenceService(
    client: Supabase.instance.client,
    userId: currentUserId(),
  );
  activePresence = service;
  service.start();
  ref.onDispose(() {
    if (identical(activePresence, service)) activePresence = null;
    service.dispose();
  });
  return service;
});

/// User ids that are online now (app in the foreground).
final onlineUsersProvider = StreamProvider<Set<String>>((ref) async* {
  final service = ref.watch(presenceServiceProvider);
  yield service.online;
  yield* service.stream;
});

final socialServiceProvider = Provider<SocialService>((ref) {
  return SocialService(Supabase.instance.client);
});

/// Ticks whenever a friend request or room invite changes (realtime), so lists refetch.
final socialTickProvider = StreamProvider<int>((ref) {
  final client = Supabase.instance.client;
  final controller = StreamController<int>();
  var tick = 0;
  void bump() {
    if (!controller.isClosed) controller.add(++tick);
  }

  final channel = client.channel('social');
  channel
    ..onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'friendships',
      callback: (_) => bump(),
    )
    ..onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'room_invites',
      callback: (_) => bump(),
    )
    ..subscribe((status, error) {
      // Realtime does not replay: refetch after every (re)subscribe.
      if (status == RealtimeSubscribeStatus.subscribed) bump();
    });
  ref.onDispose(() {
    client.removeChannel(channel);
    controller.close();
  });
  return controller.stream;
});

final friendOverviewProvider = FutureProvider<FriendOverview>((ref) {
  ref.watch(socialTickProvider);
  return ref.watch(socialServiceProvider).overview();
});

final roomInvitesProvider = FutureProvider<List<RoomInviteEntry>>((ref) {
  ref.watch(socialTickProvider);
  return ref.watch(socialServiceProvider).myRoomInvites();
});

final pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService(
    client: Supabase.instance.client,
    prefs: ref.watch(sharedPreferencesProvider),
    onOpenRoom: (roomId) => ref.read(goRouterProvider).push('/rooms/$roomId'),
    onOpenPath: (path) => ref.read(goRouterProvider).push(path),
    onInbox: (roomId) => ref.read(chatServiceProvider).catchUp(roomId),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Set before the first listen so the player overlay (and its host) is only built after sign-in.
final ValueNotifier<bool> playerOverlayActive = ValueNotifier(false);

/// Starts music in [roomId] on this device. Use this instead of calling the host directly.
Future<void> startListeningHere(
  PlayerHost host,
  String roomId, {
  bool othersPlaying = false,
}) {
  playerOverlayActive.value = true;
  if (!othersPlaying) activeAutoJoin?.accept(roomId);
  return host.startListening(roomId, othersPlaying: othersPlaying);
}

/// Stops the music on purpose: auto join leaves that room alone until its music pauses.
Future<void> stopListeningByChoice(PlayerHost host, {bool writePause = true}) {
  final roomId = host.listeningRoomId;
  if (roomId != null) activeAutoJoin?.decline(roomId);
  return host.stopListening(writePause: writePause);
}

AutoJoin? activeAutoJoin;

final autoJoinProvider = Provider<AutoJoin>((ref) {
  final autoJoin = AutoJoin(
    client: Supabase.instance.client,
    userId: currentUserId(),
    enabled: () => ref.read(autoJoinMusicProvider),
    isListening: () => activePlayerHost?.isListening ?? false,
    join: (roomId) => startListeningHere(
      ref.read(playerHostProvider),
      roomId,
      othersPlaying: true,
    ),
  );
  activeAutoJoin = autoJoin;
  autoJoin.start();
  ref.onDispose(() {
    if (identical(activeAutoJoin, autoJoin)) activeAutoJoin = null;
    autoJoin.dispose();
  });
  return autoJoin;
});

final callControllerProvider = Provider<CallController>((ref) {
  final controller = CallController(
    client: Supabase.instance.client,
    onHoldMusic: () => ref.read(playerHostProvider).holdForVoice(),
    onReleaseMusic: () => ref.read(playerHostProvider).releaseForVoice(),
  );
  controller.startWatching();
  ref.onDispose(controller.dispose);
  return controller;
});

final playerHostProvider = Provider<PlayerHost>((ref) {
  final host = PlayerHost(
    client: Supabase.instance.client,
    music: ref.watch(musicServiceProvider),
    clock: ref.watch(clockServiceProvider),
    sessions: ref.watch(roomSessionsProvider),
    userId: currentUserId(),
    deviceId: ref.watch(deviceIdProvider),
  );
  activePlayerHost = host;
  ref.onDispose(() {
    if (identical(activePlayerHost, host)) activePlayerHost = null;
    host.dispose();
  });
  return host;
});
