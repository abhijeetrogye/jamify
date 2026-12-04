import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/env.dart';
import '../../core/logging/app_log.dart';
import '../../data/call_service.dart';
import '../../data/push_service.dart';

enum CallPhase { idle, incoming, outgoing, inCall }

/// Signaling plus the Agora engine for one group voice or video call.
class CallController extends ChangeNotifier {
  CallController({
    required SupabaseClient client,
    this.onHoldMusic,
    this.onReleaseMusic,
  }) : _calls = CallService(client),
       _client = client;

  static const _tag = 'call';
  static const _screen = MethodChannel('com.jamify.jamify/notifications');

  final CallService _calls;
  final SupabaseClient _client;
  final Future<void> Function()? onHoldMusic;
  final Future<void> Function()? onReleaseMusic;

  LiveCall? call;
  List<CallRosterEntry> roster = const [];
  final Set<int> speaking = {};
  final Set<int> remoteVideo = {};
  bool micOn = true;
  bool cameraOn = false;
  bool speakerOn = false;
  bool joining = false;
  bool inChannel = false;
  String? banner;

  bool _watching = false;
  bool _joining = false;
  bool _heldMusic = false;
  bool _wantCamera = false;
  RealtimeChannel? _userChannel;
  RealtimeChannel? _rosterChannel;
  String? _rosterCallId;
  Timer? _ringTimer;
  Timer? _refreshDebounce;
  StreamSubscription<AuthState>? _authSub;
  RtcEngine? _engine;
  RtcConnection? _connection;
  String? _userListenId;

  String? get me => _client.auth.currentUser?.id;

  RtcEngine? get engine => _engine;

  /// Remote views must be bound to this exact connection (channel + our uid);
  /// a connection with localUid 0 never receives frames.
  RtcConnection? get connection => _connection;

  CallPhase get phase {
    final current = call;
    if (current == null) return CallPhase.idle;
    if (current.myState == 'invited') return CallPhase.incoming;
    if (current.status == 'ringing' && current.startedBy == me) {
      return CallPhase.outgoing;
    }
    if (current.myState == 'joined') return CallPhase.inCall;
    return CallPhase.idle;
  }

  void startWatching() {
    if (_watching) return;
    _watching = true;
    _authSub = _client.auth.onAuthStateChange.listen((state) {
      final id = state.session?.user.id;
      if (id == null) {
        unawaited(_dropEngine());
        call = null;
        roster = const [];
        _listenForMe(null);
        notifyListeners();
        return;
      }
      _listenForMe(id);
      unawaited(refresh());
    });
    final id = me;
    if (id != null) _listenForMe(id);
    unawaited(refresh());
  }

  /// Starts a call in [roomId], or joins the one already going there.
  /// Returns a message when the call did not start.
  Future<String?> start({required String roomId, required bool video}) async {
    if (!Env.isAgoraConfigured) {
      return 'Calling is not set up on this build.';
    }
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) return 'Allow the microphone to start a call.';
    if (video) {
      final cam = await Permission.camera.request();
      if (!cam.isGranted) return 'Allow the camera to start a video call.';
    }
    try {
      final result = await _calls.start(roomId: roomId, video: video);
      switch (result.status) {
        case 'busy':
          return 'You are already in a call.';
        case 'alone':
          return 'Add someone to the room before calling.';
        case 'not_member':
          return 'You are not in this room.';
        case 'no_answer':
          return 'No one can take the call right now.';
        case 'incoming':
          await refresh(reconnect: false);
          return null;
        case 'started':
        case 'joined_existing':
          _wantCamera = video;
          await refresh(reconnect: false);
          await _connect();
          return banner;
        default:
          return 'Could not start the call.';
      }
    } catch (error) {
      AppLog.warn(_tag, 'start failed', error: error);
      return 'Could not start the call.';
    }
  }

  Future<String?> accept({required bool video}) async {
    final id = call?.id;
    if (id == null) return null;
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) return 'Allow the microphone to answer.';
    if (video) {
      final cam = await Permission.camera.request();
      if (!cam.isGranted) {
        video = false;
        banner = 'Camera is off. You joined with voice.';
      }
    }
    try {
      await _calls.respond(callId: id, accept: true, video: video);
      unawaited(dismissIncomingCall(id));
      _wantCamera = video;
      await refresh(reconnect: false);
      await _connect();
      return null;
    } catch (error) {
      AppLog.warn(_tag, 'accept failed', error: error);
      return 'Could not answer the call.';
    }
  }

  Future<void> decline() async {
    final id = call?.id;
    if (id != null) {
      try {
        await _calls.respond(callId: id, accept: false, video: false);
      } catch (error) {
        AppLog.warn(_tag, 'decline failed', error: error);
      }
      unawaited(dismissIncomingCall(id));
    }
    await _dropEngine();
    await refresh(reconnect: false);
  }

  Future<void> hangUp() async {
    final id = call?.id;
    if (id != null) {
      try {
        await _calls.leave(id);
      } catch (error) {
        AppLog.warn(_tag, 'leave failed', error: error);
      }
      unawaited(dismissIncomingCall(id));
    }
    await _dropEngine();
    await refresh(reconnect: false);
  }

  Future<void> toggleMic() async {
    micOn = !micOn;
    notifyListeners();
    try {
      await _engine?.muteLocalAudioStream(!micOn);
      await _pushMedia();
    } catch (error) {
      AppLog.warn(_tag, 'mute failed', error: error);
    }
  }

  Future<void> toggleCamera() async {
    if (!cameraOn) {
      final cam = await Permission.camera.request();
      if (!cam.isGranted) {
        banner = 'Allow the camera to turn video on.';
        notifyListeners();
        return;
      }
    }
    cameraOn = !cameraOn;
    notifyListeners();
    final engine = _engine;
    if (engine != null) {
      if (cameraOn) {
        await _soft('enable video', engine.enableVideo);
        await _soft('preview', engine.startPreview);
        await _soft('unmute video', () => engine.muteLocalVideoStream(false));
      } else {
        await _soft('mute video', () => engine.muteLocalVideoStream(true));
        await _soft('stop preview', engine.stopPreview);
      }
      await _soft(
        'publish camera',
        () => engine.updateChannelMediaOptions(
          ChannelMediaOptions(publishCameraTrack: cameraOn),
        ),
      );
    }
    await _pushMedia();
  }

  Future<void> toggleSpeaker() async {
    speakerOn = !speakerOn;
    notifyListeners();
    try {
      await _engine?.setEnableSpeakerphone(speakerOn);
    } catch (error) {
      AppLog.warn(_tag, 'speaker failed', error: error);
    }
  }

  Future<void> switchCamera() async {
    try {
      await _engine?.switchCamera();
    } catch (error) {
      AppLog.warn(_tag, 'switch camera failed', error: error);
    }
  }

  Future<String?> invite(String userId) async {
    final id = call?.id;
    if (id == null) return null;
    try {
      final status = await _calls.invite(callId: id, userId: userId);
      await refresh(reconnect: false);
      if (status == 'busy') return 'They are on another call.';
      if (status == 'ended') return 'The call has ended.';
      return null;
    } catch (error) {
      AppLog.warn(_tag, 'invite failed', error: error);
      return 'Could not add them to the call.';
    }
  }

  Future<List<CallRosterEntry>> candidates() async {
    final roomId = call?.roomId;
    if (roomId == null) return const [];
    final already = {
      for (final person in roster)
        if (person.inCall || person.ringing) person.userId,
      ?me,
    };
    try {
      return await _calls.candidates(roomId: roomId, already: already);
    } catch (error) {
      AppLog.warn(_tag, 'candidates failed', error: error);
      return const [];
    }
  }

  Future<void> refresh({bool reconnect = true}) async {
    if (me == null) {
      call = null;
      roster = const [];
      _armRing();
      _listenRoster(null);
      await _dropEngine();
      notifyListeners();
      return;
    }
    try {
      final live = await _calls.mine();
      final people = live == null
          ? <CallRosterEntry>[]
          : await _calls.roster(live.id);
      call = live;
      roster = people;
      if (live != null && _engine == null) {
        micOn = live.micOn;
        cameraOn = live.cameraOn;
      }
      _listenRoster(live?.id);
      _armRing();
      notifyListeners();
      final ended = live == null || live.myState == 'left';
      if (ended) {
        await _dropEngine();
        return;
      }
      if (reconnect && live.myState == 'joined') await _connect();
    } catch (error) {
      AppLog.warn(_tag, 'refresh failed', error: error);
    }
  }

  /// Retries Agora join after a token/media failure without leaving the call.
  Future<void> retryConnect() async {
    banner = null;
    notifyListeners();
    await _dropEngine();
    await _connect();
  }

  Future<void> _connect() async {
    final current = call;
    if (current == null ||
        current.myState != 'joined' ||
        _joining ||
        _engine != null) {
      return;
    }
    _joining = true;
    joining = true;
    banner = null;
    notifyListeners();
    try {
      if (!_heldMusic) {
        await onHoldMusic?.call();
        _heldMusic = true;
      }
      final ticket = await _fetchToken(current.id);
      final engine = createAgoraRtcEngine();
      _engine = engine;
      await engine.initialize(
        RtcEngineContext(
          appId: ticket.appId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );
      final joinWait = Completer<void>();
      engine.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (connection, elapsed) {
            inChannel = true;
            if (!joinWait.isCompleted) joinWait.complete();
            notifyListeners();
            // The audio route only accepts changes once the channel is joined
            // (earlier it returns -3, ERR_NOT_READY).
            unawaited(
              _soft('speaker', () => engine.setEnableSpeakerphone(speakerOn)),
            );
          },
          onUserJoined: (connection, remoteUid, elapsed) {
            notifyListeners();
          },
          onUserOffline: (connection, remoteUid, reason) {
            remoteVideo.remove(remoteUid);
            speaking.remove(remoteUid);
            notifyListeners();
          },
          onRemoteVideoStateChanged:
              (connection, remoteUid, state, reason, elapsed) {
                final visible =
                    state == RemoteVideoState.remoteVideoStateDecoding ||
                    state == RemoteVideoState.remoteVideoStateStarting;
                if (visible) {
                  remoteVideo.add(remoteUid);
                } else if (state == RemoteVideoState.remoteVideoStateStopped ||
                    state == RemoteVideoState.remoteVideoStateFailed) {
                  remoteVideo.remove(remoteUid);
                }
                notifyListeners();
              },
          onAudioVolumeIndication:
              (connection, speakers, speakerNumber, totalVolume) {
                speaking.clear();
                for (final speaker in speakers) {
                  final uid = speaker.uid ?? 0;
                  if (uid != 0 && (speaker.volume ?? 0) >= 18) {
                    speaking.add(uid);
                  }
                }
                notifyListeners();
              },
          onTokenPrivilegeWillExpire: (connection, token) {
            unawaited(_renew());
          },
          onRequestToken: (connection) {
            unawaited(_renew());
          },
          onError: (err, msg) {
            AppLog.warn(_tag, 'agora $err $msg');
            if (!joinWait.isCompleted) {
              joinWait.completeError(StateError('agora $err'));
            } else {
              banner = 'Call connection issue. Try Retry.';
              notifyListeners();
            }
          },
        ),
      );
      await engine.enableAudio();
      await _soft(
        'volume indication',
        () => engine.enableAudioVolumeIndication(
          interval: 300,
          smooth: 3,
          reportVad: true,
        ),
      );
      speakerOn = current.kind == 'video';
      await _soft(
        'default route',
        () => engine.setDefaultAudioRouteToSpeakerphone(speakerOn),
      );
      final publishCamera = _wantCamera || current.cameraOn;
      _wantCamera = false;
      cameraOn = publishCamera;
      micOn = true;
      await engine.enableVideo();
      if (publishCamera) {
        await _soft('preview', engine.startPreview);
      } else {
        await _soft('mute video', () => engine.muteLocalVideoStream(true));
      }
      _connection = RtcConnection(
        channelId: ticket.channel,
        localUid: ticket.uid,
      );
      await engine.joinChannel(
        token: ticket.token,
        channelId: ticket.channel,
        uid: ticket.uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileCommunication,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          publishMicrophoneTrack: true,
          publishCameraTrack: publishCamera,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
        ),
      );
      await _screenOn(true);
      await joinWait.future.timeout(const Duration(seconds: 12));
      inChannel = true;
      banner = null;
    } on FunctionException catch (error) {
      AppLog.warn(_tag, 'token failed', error: error);
      banner = _tokenErrorMessage(error);
      // Stay in the signaling call so the other side keeps ringing / talking.
      // Auto-leave was ending active calls within ~200ms of answer.
      await _dropEngine();
    } catch (error) {
      AppLog.warn(_tag, 'join failed', error: error);
      banner = 'Could not connect. Tap Retry or leave the call.';
      await _dropEngine();
    } finally {
      _joining = false;
      joining = false;
      notifyListeners();
    }
  }

  /// Runs an engine setting that must never abort the call when it fails.
  Future<void> _soft(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      AppLog.warn(_tag, '$what failed', error: error);
    }
  }

  String _tokenErrorMessage(FunctionException error) {
    final details = error.details;
    final code = details is Map ? details['error'] as String? : null;
    if (error.status == 404 ||
        error.status == 503 ||
        code == 'agora_not_configured') {
      return 'Calling is not turned on yet.';
    }
    if (error.status == 401 || code == 'not_authenticated') {
      return 'Sign in again to place a call.';
    }
    return 'Could not connect. Tap Retry or leave the call.';
  }

  Future<void> _renew() async {
    final id = call?.id;
    final engine = _engine;
    if (id == null || engine == null) return;
    try {
      final ticket = await _fetchToken(id);
      await engine.renewToken(ticket.token);
    } catch (error) {
      AppLog.warn(_tag, 'token renew failed', error: error);
    }
  }

  Future<_Ticket> _fetchToken(String callId) async {
    // functions.invoke throws [FunctionException] on non-2xx.
    final response = await _client.functions.invoke(
      'agora-token',
      body: {'call_id': callId},
    );
    final raw = response.data;
    final map = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    final token = map['token'] as String?;
    final channel = map['channel'] as String?;
    final appId = map['app_id'] as String?;
    final uid = (map['uid'] as num?)?.toInt();
    if (token == null ||
        token.isEmpty ||
        channel == null ||
        channel.isEmpty ||
        appId == null ||
        appId.isEmpty ||
        uid == null ||
        uid <= 0) {
      throw StateError('incomplete token');
    }
    return _Ticket(token: token, channel: channel, appId: appId, uid: uid);
  }

  Future<void> _pushMedia() async {
    final id = call?.id;
    if (id == null) return;
    try {
      await _calls.setMedia(callId: id, mic: micOn, video: cameraOn);
    } catch (error) {
      AppLog.warn(_tag, 'media state failed', error: error);
    }
  }

  Future<void> _expire() async {
    final id = call?.id;
    if (id == null || call?.status != 'ringing') return;
    try {
      await _calls.expire(id);
    } catch (error) {
      AppLog.warn(_tag, 'expire failed', error: error);
    }
    unawaited(dismissIncomingCall(id));
    await refresh(reconnect: false);
  }

  void _armRing() {
    _ringTimer?.cancel();
    final current = call;
    if (current == null || current.status != 'ringing') return;
    final mine = current.myState == 'invited' || current.startedBy == me;
    if (!mine) return;
    final delay = current.createdAt
        .add(const Duration(seconds: 45))
        .difference(DateTime.now());
    _ringTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      unawaited(_expire());
    });
  }

  void _listenForMe(String? userId) {
    if (userId == _userListenId && (userId == null || _userChannel != null)) {
      return;
    }
    final previous = _userChannel;
    _userChannel = null;
    _userListenId = userId;
    if (previous != null) _client.removeChannel(previous);
    if (userId == null) return;
    _userChannel = _client.channel('calls:$userId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'call_participants',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (_) => _scheduleRefresh(),
      )
      ..subscribe();
  }

  void _listenRoster(String? callId) {
    if (callId == _rosterCallId) return;
    final previous = _rosterChannel;
    _rosterChannel = null;
    _rosterCallId = callId;
    if (previous != null) _client.removeChannel(previous);
    if (callId == null) return;
    _rosterChannel = _client.channel('call-roster:$callId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'call_participants',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'call_id',
          value: callId,
        ),
        callback: (_) => _scheduleRefresh(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'calls',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'id',
          value: callId,
        ),
        callback: (_) => _scheduleRefresh(),
      )
      ..subscribe();
  }

  void _scheduleRefresh() {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(refresh());
    });
  }

  Future<void> _dropEngine() async {
    final engine = _engine;
    _engine = null;
    _connection = null;
    inChannel = false;
    remoteVideo.clear();
    speaking.clear();
    if (engine != null) {
      try {
        await engine.leaveChannel();
      } catch (_) {}
      try {
        await engine.release();
      } catch (_) {}
    }
    await _screenOn(false);
    if (_heldMusic) {
      _heldMusic = false;
      try {
        await onReleaseMusic?.call();
      } catch (error) {
        AppLog.warn(_tag, 'resume music failed', error: error);
      }
    }
  }

  Future<void> _screenOn(bool on) async {
    try {
      await _screen.invokeMethod<void>('setKeepScreenOn', on);
    } catch (_) {}
  }

  @override
  void dispose() {
    _ringTimer?.cancel();
    _refreshDebounce?.cancel();
    unawaited(_authSub?.cancel());
    final userChannel = _userChannel;
    final rosterChannel = _rosterChannel;
    _userChannel = null;
    _rosterChannel = null;
    if (userChannel != null) _client.removeChannel(userChannel);
    if (rosterChannel != null) _client.removeChannel(rosterChannel);
    unawaited(_dropEngine());
    super.dispose();
  }
}

class _Ticket {
  const _Ticket({
    required this.token,
    required this.channel,
    required this.appId,
    required this.uid,
  });

  final String token;
  final String channel;
  final String appId;
  final int uid;
}
