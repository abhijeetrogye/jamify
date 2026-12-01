import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../app/services.dart';
import '../core/logging/app_log.dart';
import 'chat_service.dart';
import 'local/app_database.dart';
import 'media_service.dart';

/// Number of bars stored with a voice note and drawn in its bubble (features.md 6.4).
const int kWaveformBars = 48;

/// "3,9,22,..." -> [3, 9, 22, ...]. Empty when the note has no waveform.
List<int> parseWaveform(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  return raw.split(',').map((s) => int.tryParse(s) ?? 0).toList();
}

/// Reduces any number of 0..31 level samples to [kWaveformBars] bars (peak per bucket).
List<int> downsampleLevels(List<int> samples, {int bars = kWaveformBars}) {
  if (samples.isEmpty) return List.filled(bars, 2);
  final out = <int>[];
  for (var i = 0; i < bars; i++) {
    final start = (i * samples.length / bars).floor();
    final end = max(start + 1, ((i + 1) * samples.length / bars).floor());
    var peak = 0;
    for (var j = start; j < min(end, samples.length); j++) {
      peak = max(peak, samples[j]);
    }
    out.add(peak.clamp(1, 31));
  }
  return out;
}

/// One voice note on this phone at a time: playback of a received or sent note.
///
/// While a note plays, the shared music pauses on this device only; the room keeps
/// playing for everyone else, and this device resyncs to the live position afterwards
/// (features.md 6.4).
class VoicePlayback extends ChangeNotifier {
  VoicePlayback({required this.media, required this.chat});

  static const _tag = 'voice_playback';
  static const speeds = [1.0, 1.5, 2.0];

  final MediaService media;
  final ChatService chat;

  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  bool _held = false;

  String? currentId;
  bool playing = false;
  bool loading = false;
  Duration position = Duration.zero;
  Duration total = Duration.zero;
  double speed = 1.0;

  /// Set by the recorder so a note never plays while someone is recording.
  bool Function() isRecording = () => false;

  bool isCurrent(String id) => currentId == id;

  /// Play, pause, or resume. Returns false when the file could not be loaded.
  Future<bool> toggle(LocalMessage message) async {
    if (isRecording()) return true;
    if (currentId == message.id && _player != null) {
      if (playing) {
        await _player!.pause();
      } else {
        await _hold();
        await _player!.play();
      }
      return true;
    }
    await stop();
    currentId = message.id;
    loading = true;
    position = Duration.zero;
    total = Duration(milliseconds: message.mediaDurationMs ?? 0);
    notifyListeners();
    final file = await media.ensureLocal(message);
    if (file == null || currentId != message.id) {
      if (currentId == message.id) await stop();
      return false;
    }
    try {
      final player = AudioPlayer();
      _player = player;
      final length = await player.setFilePath(file.path);
      if (length != null) total = length;
      await player.setSpeed(speed);
      _stateSub = player.playerStateStream.listen((state) {
        final nowPlaying =
            state.playing && state.processingState != ProcessingState.completed;
        if (state.processingState == ProcessingState.completed) {
          unawaited(stop());
          return;
        }
        if (nowPlaying != playing) {
          playing = nowPlaying;
          if (!nowPlaying) {
            unawaited(_release());
          }
          notifyListeners();
        }
      });
      _posSub = player.positionStream.listen((value) {
        position = value;
        notifyListeners();
      });
      loading = false;
      await _hold();
      unawaited(chat.markPlayed(message.id));
      await player.play();
      return true;
    } catch (error) {
      AppLog.warn(_tag, 'playback failed', error: error);
      await stop();
      return false;
    }
  }

  Future<void> seekFraction(double fraction) async {
    final player = _player;
    if (player == null || total == Duration.zero) return;
    await player.seek(total * fraction.clamp(0.0, 1.0));
  }

  Future<void> cycleSpeed() async {
    speed = speeds[(speeds.indexOf(speed) + 1) % speeds.length];
    await _player?.setSpeed(speed);
    notifyListeners();
  }

  Future<void> stop() async {
    await _stateSub?.cancel();
    await _posSub?.cancel();
    _stateSub = null;
    _posSub = null;
    final player = _player;
    _player = null;
    currentId = null;
    playing = false;
    loading = false;
    position = Duration.zero;
    total = Duration.zero;
    await _release();
    notifyListeners();
    try {
      await player?.dispose();
    } catch (error) {
      AppLog.warn(_tag, 'dispose failed', error: error);
    }
  }

  Future<void> _hold() async {
    if (_held) return;
    _held = true;
    await activePlayerHost?.holdForVoice();
  }

  Future<void> _release() async {
    if (!_held) return;
    _held = false;
    await activePlayerHost?.releaseForVoice();
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }
}

enum RecorderPhase {
  idle,

  /// Finger is down on the microphone button.
  recording,

  /// Slid up: hands-free, until send or delete.
  locked,

  /// Stopped (time limit or an interruption); waiting for send or delete.
  review,
}

/// A finished recording, ready to send.
class VoiceClip {
  const VoiceClip({
    required this.path,
    required this.durationMs,
    required this.waveform,
    required this.size,
  });

  final String path;
  final int durationMs;
  final List<int> waveform;
  final int size;
}

/// Records a voice note: about 24 to 32 kbps mono AAC, two minutes at most.
///
/// While recording, the shared music pauses on this device so the microphone does not pick it
/// up. It resumes and resyncs when the recording is sent, canceled, or interrupted.
class VoiceRecorder extends ChangeNotifier {
  VoiceRecorder({required this.playback}) {
    playback.isRecording = () => phase != RecorderPhase.idle;
  }

  static const _tag = 'voice_recorder';
  static const maxDuration = Duration(minutes: 2);
  static const minDuration = Duration(milliseconds: 700);

  final VoicePlayback playback;
  final AudioRecorder _recorder = AudioRecorder();

  RecorderPhase phase = RecorderPhase.idle;
  Duration elapsed = Duration.zero;

  /// Live levels (0..31), one per 100 ms, for the animated bars while recording.
  final List<int> levels = [];

  /// True when the system microphone permission was refused.
  bool permissionDenied = false;

  String? _path;
  Timer? _ticker;
  StreamSubscription<Amplitude>? _amplitude;
  StreamSubscription<RecordState>? _stateSub;
  DateTime _startedAt = DateTime.now();
  bool _held = false;
  Directory? _dir;

  /// True for a recording that has not reached [minDuration] yet.
  bool get tooShort => DateTime.now().difference(_startedAt) < minDuration;

  /// Starts recording. False when the microphone is not allowed.
  Future<bool> start() async {
    if (phase != RecorderPhase.idle) return false;
    permissionDenied = false;
    try {
      if (!await _recorder.hasPermission()) {
        permissionDenied = true;
        notifyListeners();
        return false;
      }
      if (playback.currentId != null) await playback.stop();
      // The music pause goes over the WebView bridge and can take a while; waiting for it
      // would clip the start of the note (or lose a short hold entirely).
      _held = true;
      unawaited(activePlayerHost?.holdForVoice());

      final dir = _dir ??= await getTemporaryDirectory();
      _path = p.join(
        dir.path,
        'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 32000,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: _path!,
      );
      levels.clear();
      elapsed = Duration.zero;
      _startedAt = DateTime.now();
      phase = RecorderPhase.recording;
      _ticker = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _onTick(),
      );
      _amplitude = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 100))
          .listen((amp) {
            // dBFS runs from about -60 (quiet) to 0 (loud).
            final level = ((amp.current + 55) / 55 * 31).round().clamp(1, 31);
            levels.add(level);
          });
      // A call or another app taking the microphone stops the recording.
      _stateSub = _recorder.onStateChanged().listen((state) {
        if (state == RecordState.stop &&
            (phase == RecorderPhase.recording ||
                phase == RecorderPhase.locked)) {
          unawaited(_stopToReview());
        }
      });
      notifyListeners();
      return true;
    } catch (error) {
      AppLog.warn(_tag, 'start failed', error: error);
      await _reset(deleteFile: true);
      return false;
    }
  }

  void _onTick() {
    if (phase != RecorderPhase.recording && phase != RecorderPhase.locked) {
      return;
    }
    elapsed = DateTime.now().difference(_startedAt);
    if (elapsed >= maxDuration) {
      unawaited(_stopToReview());
      return;
    }
    notifyListeners();
  }

  /// Slide up: keep recording without holding the button.
  void lock() {
    if (phase != RecorderPhase.recording) return;
    phase = RecorderPhase.locked;
    notifyListeners();
  }

  Future<void> _stopToReview() async {
    if (phase != RecorderPhase.recording && phase != RecorderPhase.locked) {
      return;
    }
    _ticker?.cancel();
    await _amplitude?.cancel();
    await _stateSub?.cancel();
    try {
      final stopped = await _recorder.stop();
      _path = stopped ?? _path;
    } catch (error) {
      AppLog.warn(_tag, 'stop failed', error: error);
    }
    elapsed = DateTime.now().difference(_startedAt);
    phase = RecorderPhase.review;
    await _releaseMusic();
    notifyListeners();
  }

  /// Finishes and returns the clip, or null when it was too short or empty.
  Future<VoiceClip?> finish() async {
    if (phase == RecorderPhase.recording || phase == RecorderPhase.locked) {
      await _stopToReview();
    }
    final path = _path;
    final duration = elapsed;
    final bars = downsampleLevels(levels);
    if (path == null || duration < minDuration || !File(path).existsSync()) {
      await _reset(deleteFile: true);
      return null;
    }
    final size = await File(path).length();
    final clip = VoiceClip(
      path: path,
      durationMs: min(duration.inMilliseconds, maxDuration.inMilliseconds),
      waveform: bars,
      size: size,
    );
    await _reset(deleteFile: false);
    return clip;
  }

  /// Slide left or the bin button: throw the recording away.
  Future<void> cancel() async {
    try {
      if (phase == RecorderPhase.recording || phase == RecorderPhase.locked) {
        await _recorder.cancel();
      }
    } catch (error) {
      AppLog.warn(_tag, 'cancel failed', error: error);
    }
    await _reset(deleteFile: true);
  }

  Future<void> _reset({required bool deleteFile}) async {
    _ticker?.cancel();
    await _amplitude?.cancel();
    await _stateSub?.cancel();
    _ticker = null;
    _amplitude = null;
    _stateSub = null;
    final path = _path;
    _path = null;
    if (deleteFile && path != null) {
      try {
        final file = File(path);
        if (file.existsSync()) await file.delete();
      } catch (_) {}
    }
    phase = RecorderPhase.idle;
    elapsed = Duration.zero;
    levels.clear();
    await _releaseMusic();
    notifyListeners();
  }

  Future<void> _releaseMusic() async {
    if (!_held) return;
    _held = false;
    await activePlayerHost?.releaseForVoice();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _amplitude?.cancel();
    _stateSub?.cancel();
    unawaited(_recorder.dispose());
    super.dispose();
  }
}
