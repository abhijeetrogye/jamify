import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../core/logging/app_log.dart';
import '../../data/clock_service.dart';
import '../../data/music_service.dart';
import '../../data/room_channel.dart';
import '../../domain/playback_state.dart';
import '../../domain/sync_math.dart';

/// Owns the one YouTube player for the app and keeps it in sync with the listening room
/// (architecture 8, logic 7 and 8). Pure rules live in sync_math.dart.
class PlayerHost extends ChangeNotifier {
  PlayerHost({
    required this.client,
    required this.music,
    required this.clock,
    required this.sessions,
    required this.userId,
    required this.deviceId,
  }) : controller = YoutubePlayerController(
         params: const YoutubePlayerParams(
           showControls: false,
           showFullscreenButton: false,
           // Taps on the video must not pause it; controls are ours.
           pointerEvents: PointerEvents.none,
         ),
       ) {
    _errorSub = controller.stream.listen(_onPlayerValue);
    _listenOwnSession();
  }

  static const _tag = 'player_host';
  static const _loadedStates = {
    PlayerState.cued,
    PlayerState.playing,
    PlayerState.paused,
    PlayerState.buffering,
  };

  final SupabaseClient client;
  final MusicService music;
  final ClockService clock;
  final RoomSessions sessions;
  final String userId;
  final String deviceId;
  final YoutubePlayerController controller;

  String? listeningRoomId;
  PlaybackState? playback;

  /// Local "Listening along" switch. Off means local pause only (logic 7.7).
  bool following = true;

  /// Nobody else is listening, so Play must be pressed to start (logic 7.9).
  bool waitingForPlay = false;

  /// Browser autoplay blocked: show "Tap to join the music".
  bool needsTap = false;

  /// What the play button should show: the room is playing and so is this phone.
  bool get playingHere =>
      (playback?.isPlaying ?? false) && !waitingForPlay && !needsTap;

  /// This video cannot play for this user (logic 7.8). Room is not skipped.
  bool unavailableForMe = false;

  bool othersListening = false;
  String? notice;

  /// "735 657", for the full player's header. Loaded when listening starts.
  String? roomLabel;

  /// True while a voice note is recording or playing on this device. The music is paused
  /// locally (the room is untouched) and resyncs to the live position afterwards.
  bool get voiceHeld => _voiceHolds > 0;
  int _voiceHolds = 0;

  /// Full player (true) or mini bar (false). Only the overlay reads it.
  bool expanded = false;

  void setExpanded(bool value) {
    expanded = value;
    notifyListeners();
  }

  RoomChannel? _channel;
  int _lastApplied = -1;
  int _myWritten = -1;
  String? _loadedVideo;
  bool _advancing = false;

  /// Ignores "ended" while a new video is loading, so the old surface cannot skip it.
  DateTime? _suppressEndedUntil;
  DateTime? _cooldownUntil;
  Timer? _driftTimer;
  Timer? _offsetTimer;
  StreamSubscription<PlaybackState>? _playbackSub;
  StreamSubscription<PresenceSnapshot>? _presenceSub;
  StreamSubscription<void>? _queueSub;
  StreamSubscription<YoutubePlayerValue>? _errorSub;

  /// The listening room's queue, for Up next in the full player.
  List<QueueItem> queue = const [];

  Future<void> _loadQueue() async {
    final roomId = listeningRoomId;
    if (roomId == null) return;
    try {
      final items = await music.fetchQueue(roomId);
      if (listeningRoomId != roomId) return;
      queue = items;
      notifyListeners();
    } catch (error) {
      AppLog.warn(_tag, 'queue failed', error: error);
    }
  }

  /// Songs after the current one.
  List<QueueItem> get upNext {
    final currentId = playback?.queueItemId;
    if (currentId == null) return queue;
    final current = queue.where((q) => q.id == currentId).firstOrNull;
    return queue.where((q) => q.position > (current?.position ?? -1)).toList();
  }

  Future<void> removeFromQueue(String itemId) async {
    queue = queue.where((q) => q.id != itemId).toList();
    notifyListeners();
    try {
      await music.removeQueueItem(itemId);
    } finally {
      await _loadQueue();
    }
  }

  RealtimeChannel? _ownSession;

  bool get isListening => listeningRoomId != null;

  /// Position in ms from the local player.
  Future<int> _currentMs() async =>
      ((await controller.currentTime) * 1000).round();

  /// Set when joining because someone just pressed play: they are listening even if their
  /// presence has not reached us yet, so start playing instead of waiting at rest.
  bool _assumeOthers = false;

  Future<void> startListening(
    String roomId, {
    bool othersPlaying = false,
  }) async {
    if (listeningRoomId == roomId) return;
    if (listeningRoomId != null) await stopListening(writePause: true);
    _assumeOthers = othersPlaying;

    listeningRoomId = roomId;
    notice = null;
    roomLabel = null;
    _loadRoomLabel(roomId);
    sessions.setListeningRoom(roomId, true);
    _channel = await sessions.acquire(roomId);
    _playbackSub = _channel!.playback.listen(_onRemote);
    _presenceSub = _channel!.presence.listen(_onPresence);
    _queueSub = _channel!.queueChanged.listen((_) => _loadQueue());
    unawaited(_loadQueue());
    _offsetTimer ??= Timer.periodic(
      const Duration(minutes: 5),
      (_) => clock.measure(),
    );
    _driftTimer ??= Timer.periodic(
      const Duration(seconds: driftCheckIntervalS),
      (_) => _driftCheck(),
    );

    await clock.measure();
    await music.setListening(roomId, deviceId);
    await _channel!.track(userId: userId, deviceId: deviceId, listening: true);
    notifyListeners();

    // Presence needs a moment to arrive before we know who else is listening.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final p = await music.fetchPlayback(roomId);
    if (p == null || listeningRoomId != roomId) return;
    // The fetched row may be older than the play that triggered an auto join.
    playback = p;
    _lastApplied = p.version;
    notifyListeners();
    await _startFromRest(p);
  }

  Future<void> _loadRoomLabel(String roomId) async {
    try {
      final row = await client
          .from('rooms')
          .select('code')
          .eq('id', roomId)
          .maybeSingle();
      final code = row?['code']?.toString();
      if (code == null || listeningRoomId != roomId) return;
      roomLabel = code.replaceAllMapped(
        RegExp(r'^(\d{3})(\d{3})$'),
        (m) => '${m[1]} ${m[2]}',
      );
      notifyListeners();
    } catch (error) {
      AppLog.warn(_tag, 'room label failed', error: error);
    }
  }

  // ---------------------------------------------------------------------------
  // Voice notes (features.md 6.4): recording or playing one pauses the music on THIS
  // device only. The room keeps playing for everyone else; this device resyncs after.
  // ---------------------------------------------------------------------------

  /// Call when a voice recording or playback starts. Safe to call several times; pair each
  /// call with [releaseForVoice].
  Future<void> holdForVoice() async {
    _voiceHolds++;
    if (_voiceHolds != 1 || !isListening) return;
    notifyListeners();
    try {
      await controller.pauseVideo();
    } catch (error) {
      AppLog.warn(_tag, 'voice hold pause failed', error: error);
    }
  }

  /// Call when the voice recording or playback ends or is canceled.
  Future<void> releaseForVoice() async {
    if (_voiceHolds == 0) return;
    _voiceHolds--;
    if (_voiceHolds != 0) return;
    notifyListeners();
    // The recorder or voice player releases audio focus a moment after it stops.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final p = playback;
    if (isListening && following && p != null && !voiceHeld) {
      // Back to the live position, as a late joiner would (logic 7.9).
      needsTap = false;
      _safely(() => _converge(p));
    }
  }

  /// Late join, return, or switch (logic 7.9).
  Future<void> _startFromRest(PlaybackState p) async {
    if (p.videoId == null) {
      waitingForPlay = false;
      return;
    }
    // If the room row says playing, sync to it — even when presence is still empty
    // (leave/rejoin and slow presence were landing in "waitingForPlay" and then
    // rewriting a stale pause for everyone).
    if (p.isPlaying || othersListening || _assumeOthers) {
      waitingForPlay = false;
      await _converge(p);
      return;
    }
    // Nobody else is here and nothing is playing: show the stored position, paused.
    waitingForPlay = true;
    final ready = _nextLoaded();
    _loadedVideo = p.videoId;
    await controller.cueVideoById(
      videoId: p.videoId!,
      startSeconds: p.positionMs / 1000,
    );
    await ready;
    notifyListeners();
  }

  Future<void> stopListening({bool writePause = true}) async {
    final roomId = listeningRoomId;
    if (roomId == null) return;

    final p = playback;
    if (writePause &&
        !othersListening &&
        p != null &&
        p.isPlaying &&
        p.videoId != null &&
        following) {
      try {
        await _write(
          videoId: p.videoId,
          isPlaying: false,
          positionMs: await _currentMs(),
          expected: p.version,
          duration: p.durationMs,
          queueItemId: p.queueItemId,
        );
      } catch (error) {
        AppLog.warn(_tag, 'pause on stop failed', error: error);
      }
    }

    await _playbackSub?.cancel();
    await _presenceSub?.cancel();
    await _queueSub?.cancel();
    _playbackSub = null;
    _presenceSub = null;
    _queueSub = null;
    queue = const [];
    _driftTimer?.cancel();
    _driftTimer = null;
    _offsetTimer?.cancel();
    _offsetTimer = null;
    try {
      await controller.pauseVideo();
    } catch (error) {
      AppLog.warn(_tag, 'pause on stop skipped', error: error);
    }

    try {
      await music.stopListening(deviceId);
    } catch (error) {
      AppLog.warn(_tag, 'stop_listening failed', error: error);
    }
    await _channel?.track(userId: userId, deviceId: deviceId, listening: false);
    sessions.setListeningRoom(roomId, false);
    await sessions.release(roomId);
    _channel = null;

    listeningRoomId = null;
    playback = null;
    _loadedVideo = null;
    _lastApplied = -1;
    _myWritten = -1;
    following = true;
    waitingForPlay = false;
    needsTap = false;
    unavailableForMe = false;
    othersListening = false;
    _assumeOthers = false;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Applying incoming state (logic 7.4)
  // ---------------------------------------------------------------------------

  void _onRemote(PlaybackState p) {
    if (listeningRoomId == null || p.roomId != listeningRoomId) return;
    if (p.version <= _lastApplied) return;
    _lastApplied = p.version;
    if (p.updatedBy == userId && p.version == _myWritten) return; // own echo

    playback = p;
    waitingForPlay = false;
    notifyListeners();
    if (!following) return;
    _safely(() => _converge(p));
  }

  void _onPresence(PresenceSnapshot snap) {
    othersListening = snap.listeningUsers.any((u) => u != userId);
    notifyListeners();
  }

  Future<void> _converge(PlaybackState p) async {
    if (voiceHeld) return; // resynced by releaseForVoice
    if (p.videoId == null) {
      await controller.stopVideo();
      _loadedVideo = null;
      return;
    }
    if (p.isPlaying && p.endedAt(clock.serverNowMs) && !_endedBlocked) {
      await _handleEnded(p);
      return;
    }
    final state = await controller.playerState;
    final restart =
        state == PlayerState.ended && p.isPlaying && p.positionMs < 1500;
    if (p.videoId != _loadedVideo || restart) {
      await _load(p);
      return;
    }
    await _syncTo(p);
  }

  bool get _endedBlocked =>
      _suppressEndedUntil != null &&
      DateTime.now().isBefore(_suppressEndedUntil!);

  void _blockEndedBriefly() {
    _suppressEndedUntil = DateTime.now().add(const Duration(seconds: 8));
  }

  Future<void> _load(PlaybackState p) async {
    _loadedVideo = p.videoId;
    _blockEndedBriefly();
    unavailableForMe = false;
    final ready = _nextLoaded();
    if (p.isPlaying) {
      await controller.loadVideoById(videoId: p.videoId!, startSeconds: 0);
    } else {
      await controller.cueVideoById(videoId: p.videoId!, startSeconds: 0);
    }
    await ready;
    // Recompute now: loading took time (logic 7.4).
    final current = playback;
    if (current != null && current.videoId == p.videoId) {
      await _syncTo(current);
    }
  }

  /// Seek and play or pause to the target. Cooldown prevents seek loops (logic 7.5).
  Future<void> _syncTo(PlaybackState p) async {
    final state = await controller.playerState;
    // Playing an ended video restarts it from the beginning. Advance the queue instead.
    if (state == PlayerState.ended && p.isPlaying && !_endedBlocked) {
      await _handleEnded(p);
      return;
    }
    final target = p.targetMs(clock.serverNowMs);
    final playerMs = await _currentMs();
    final cooling =
        _cooldownUntil != null && DateTime.now().isBefore(_cooldownUntil!);
    if (!cooling &&
        needsSeek(
          playerMs: playerMs,
          targetMs: target,
          isPlaying: p.isPlaying,
        )) {
      await controller.seekTo(seconds: target / 1000, allowSeekAhead: true);
      _cooldownUntil = DateTime.now().add(
        const Duration(milliseconds: seekCooldownMs),
      );
    }
    if (p.isPlaying && !waitingForPlay) {
      await controller.playVideo();
      _checkAutoplay();
    } else if (!p.isPlaying) {
      await controller.pauseVideo();
    }
  }

  /// "Tap to join" only when the player really refused to start: a seek leaves it buffering
  /// for a while on slow networks, which is not a refusal.
  void _checkAutoplay() {
    Future<void>.delayed(const Duration(seconds: 2), () async {
      for (var attempt = 0; attempt < 5; attempt++) {
        if (playback?.isPlaying != true ||
            !following ||
            voiceHeld ||
            !isListening) {
          return;
        }
        final state = await controller.playerState;
        if (state == PlayerState.playing) {
          if (needsTap) {
            needsTap = false;
            notifyListeners();
          }
          return;
        }
        if (state != PlayerState.buffering && state != PlayerState.unStarted) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      }
      final state = await controller.playerState;
      if (state != PlayerState.playing &&
          playback?.isPlaying == true &&
          following &&
          !voiceHeld) {
        needsTap = true;
        notifyListeners();
      }
    });
  }

  void _driftCheck() {
    final p = playback;
    if (p == null ||
        !following ||
        !p.isPlaying ||
        waitingForPlay ||
        listeningRoomId == null) {
      return;
    }
    if (voiceHeld) return;
    if (p.endedAt(clock.serverNowMs)) {
      _safely(() => _handleEnded(p));
      return;
    }
    _safely(() => _syncTo(p));
  }

  /// Runs a sync step from a timer or realtime callback. Errors are logged, never thrown.
  Future<void> _safely(Future<void> Function() step) async {
    try {
      await step();
    } catch (error) {
      AppLog.warn(_tag, 'sync step failed', error: error);
    }
  }

  Future<void> _handleEnded(PlaybackState p) async {
    final roomId = listeningRoomId;
    if (roomId == null || _advancing || _endedBlocked) return;
    _advancing = true;
    try {
      PlaybackState next;
      try {
        // Compare-and-set on the queue item: five devices cause one advance (MUS-21).
        next = await music.advanceQueue(roomId, p.queueItemId);
      } catch (error) {
        AppLog.warn(_tag, 'advance failed', error: error);
        await _playUpcomingFallback();
        return;
      }
      final stuckOnSameSong =
          next.videoId == p.videoId &&
          next.isPlaying &&
          next.queueItemId == p.queueItemId;
      if (stuckOnSameSong && upNext.isNotEmpty) {
        await _playUpcomingFallback();
        return;
      }
      _blockEndedBriefly();
      _adopt(next, expected: p.version);
    } finally {
      _advancing = false;
    }
  }

  /// Starts the first queued song when the server left the ended song in place.
  Future<void> _playUpcomingFallback() async {
    final upcoming = upNext;
    if (upcoming.isEmpty) {
      try {
        await controller.pauseVideo();
      } catch (error) {
        AppLog.warn(_tag, 'pause at end skipped', error: error);
      }
      return;
    }
    final item = upcoming.first;
    _blockEndedBriefly();
    await playSong(videoId: item.videoId, queueItemId: item.id);
  }

  // ---------------------------------------------------------------------------
  // Controls (logic 7.3). Each writes once; the server decides who wins.
  // ---------------------------------------------------------------------------

  Future<void> togglePlay() async {
    final p = playback;
    if (p == null || p.videoId == null) return;
    if (!following) {
      // Rejoin: sets following and resyncs, no write (logic 7.7).
      following = true;
      notifyListeners();
      await _converge(p);
      return;
    }
    // Waiting at rest (nobody else listening): the stored row may still say playing, but this
    // phone is paused, so the press means "start".
    final play = waitingForPlay || !p.isPlaying;
    final position = await _currentMs();
    // Instant: this phone's player and button change now; the room write follows. If the
    // write loses, _adopt converges to whatever the server says.
    playback = p.copyWith(
      isPlaying: play,
      positionMs: position,
      updatedAtMs: clock.serverNowMs,
    );
    waitingForPlay = false;
    needsTap = false;
    notifyListeners();
    unawaited(
      _safely(() => play ? controller.playVideo() : controller.pauseVideo()),
    );
    try {
      await _write(
        videoId: p.videoId,
        isPlaying: play,
        positionMs: position,
        expected: p.version,
        duration: p.durationMs,
        queueItemId: p.queueItemId,
      );
    } catch (error) {
      AppLog.warn(_tag, 'play/pause write failed', error: error);
      playback = p;
      notifyListeners();
      unawaited(_safely(() => _converge(p)));
    }
  }

  /// Stops the song for the whole room; [clearQueue] also empties Up next.
  Future<void> clearSong({bool clearQueue = false}) async {
    final roomId = listeningRoomId;
    if (roomId == null) return;
    final p = playback;
    if (p != null) {
      playback = p.copyWith(clearVideo: true, isPlaying: false, positionMs: 0);
      notifyListeners();
    }
    _loadedVideo = null;
    unawaited(_safely(() => controller.stopVideo()));
    if (clearQueue) {
      queue = const [];
      notifyListeners();
    }
    final result = await music.clearMusic(roomId, clearQueue: clearQueue);
    _myWritten = result.version;
    if (result.version > _lastApplied) _lastApplied = result.version;
    playback = result;
    waitingForPlay = false;
    needsTap = false;
    notifyListeners();
  }

  /// Skips to the next queue item (compare-and-set on the current queue item, MUS-21).
  Future<void> skipNext() async {
    final p = playback;
    final roomId = listeningRoomId;
    if (p == null || roomId == null) return;
    final next = await music.advanceQueue(roomId, p.queueItemId);
    _adopt(next, expected: p.version);
  }

  /// Seek is written only when the slider is released (logic 7.3).
  Future<void> seekTo(int positionMs) async {
    final p = playback;
    if (p == null || p.videoId == null) return;
    await _write(
      videoId: p.videoId,
      isPlaying: p.isPlaying,
      positionMs: positionMs,
      expected: p.version,
      duration: p.durationMs,
      queueItemId: p.queueItemId,
    );
  }

  /// Plays a song now: a search result or a pasted link (queueItemId null).
  Future<void> playSong({
    required String videoId,
    int? durationMs,
    String? queueItemId,
    int startMs = 0,
  }) async {
    final p = playback;
    // Start loading on this phone at once; the write decides the room's song.
    if (isListening && following && !voiceHeld) {
      _loadedVideo = videoId;
      unavailableForMe = false;
      needsTap = false;
      if (p != null) {
        playback = p.copyWith(
          videoId: videoId,
          isPlaying: true,
          positionMs: startMs,
          updatedAtMs: clock.serverNowMs,
          durationMs: durationMs,
        );
      }
      notifyListeners();
      unawaited(
        _safely(
          () => controller.loadVideoById(
            videoId: videoId,
            startSeconds: startMs / 1000,
          ),
        ),
      );
    }
    await _write(
      videoId: videoId,
      isPlaying: true,
      positionMs: startMs,
      expected: p?.version ?? 0,
      duration: durationMs,
      queueItemId: queueItemId,
    );
  }

  /// "Listening along" toggle (logic 7.7). Local only.
  void setFollowing(bool value) {
    following = value;
    notifyListeners();
    if (!value) {
      controller.pauseVideo();
    } else if (playback != null) {
      _converge(playback!);
    }
  }

  void skipForMe() {
    unavailableForMe = false;
    controller.stopVideo();
    notifyListeners();
  }

  void acknowledgeTap() {
    needsTap = false;
    notifyListeners();
    final p = playback;
    if (p != null) _converge(p);
  }

  Future<void> _write({
    required String? videoId,
    required bool isPlaying,
    required int positionMs,
    required int expected,
    int? duration,
    String? queueItemId,
  }) async {
    final roomId = listeningRoomId;
    if (roomId == null) return;
    final result = await music.setPlayback(
      roomId: roomId,
      videoId: videoId,
      isPlaying: isPlaying,
      positionMs: positionMs,
      expectedVersion: expected,
      durationMs: duration,
      queueItemId: queueItemId,
    );
    _adopt(result, expected: expected);
  }

  /// Applies the server's answer: ours if we won, the current state if we lost.
  void _adopt(PlaybackState result, {required int expected}) {
    if (result.updatedBy == userId && result.version == expected + 1) {
      _myWritten = result.version;
    }
    if (result.version > _lastApplied) _lastApplied = result.version;
    playback = result;
    waitingForPlay = false;
    notifyListeners();
    if (following) _safely(() => _converge(result));
  }

  // ---------------------------------------------------------------------------
  // Player events and takeover
  // ---------------------------------------------------------------------------

  void _onPlayerValue(YoutubePlayerValue value) {
    if (value.hasError && playback?.videoId != null && !unavailableForMe) {
      unavailableForMe = true;
      notifyListeners();
    }
    final metaMs = value.metaData.duration.inMilliseconds;
    final current = playback;
    if (metaMs > 0 &&
        current != null &&
        current.durationMs == null &&
        current.videoId != null) {
      playback = current.copyWith(durationMs: metaMs);
      notifyListeners();
    }
    final state = value.playerState;
    if (state == PlayerState.ended) {
      _resumeTimer?.cancel();
      final p = playback;
      if (p != null &&
          p.isPlaying &&
          following &&
          !voiceHeld &&
          listeningRoomId != null) {
        _safely(() => _handleEnded(p));
      }
      _lastPlayerState = state;
      return;
    }
    // Android recreates the video surface when a sheet or route covers it, and the WebView
    // pauses. Resume at once instead of waiting for the next drift check.
    // A pause at the end of the song is the track finishing, not a covered surface.
    if (_lastPlayerState == PlayerState.playing &&
        state == PlayerState.paused) {
      _resumeTimer?.cancel();
      _resumeTimer = Timer(const Duration(milliseconds: 600), () {
        final p = playback;
        if (p == null ||
            !p.isPlaying ||
            !following ||
            voiceHeld ||
            waitingForPlay) {
          return;
        }
        if (listeningRoomId == null) return;
        if (p.endedAt(clock.serverNowMs)) {
          _safely(() => _handleEnded(p));
          return;
        }
        _safely(() => _syncTo(p));
      });
    }
    _lastPlayerState = state;
  }

  PlayerState? _lastPlayerState;
  Timer? _resumeTimer;

  /// Completer for the next "loaded" state (or error), with a timeout (logic 7.4).
  Future<void> _nextLoaded() {
    return controller.stream
        .firstWhere((v) => _loadedStates.contains(v.playerState) || v.hasError)
        .timeout(const Duration(seconds: 8))
        .then<void>((_) {}, onError: (_) {});
  }

  /// Same account on another device takes the listening session (MUS-19).
  void _listenOwnSession() {
    _ownSession = client.channel('listening:$userId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'listening_sessions',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (payload) {
          final device = payload.newRecord['device_id'] as String?;
          if (device != null && device != deviceId && isListening) {
            notice = 'Listening moved to another device';
            stopListening(writePause: false);
          }
        },
      )
      ..subscribe();
  }

  @override
  void dispose() {
    _playbackSub?.cancel();
    _presenceSub?.cancel();
    _queueSub?.cancel();
    _errorSub?.cancel();
    _driftTimer?.cancel();
    _offsetTimer?.cancel();
    _resumeTimer?.cancel();
    final own = _ownSession;
    if (own != null) client.removeChannel(own);
    controller.close();
    super.dispose();
  }
}
