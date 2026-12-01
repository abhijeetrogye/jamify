import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logging/app_log.dart';
import '../domain/sync_math.dart';

/// Server clock offset (logic.md 6). Playback and expiry use [serverNowMs].
/// If no sample has ever succeeded, the offset is 0 and drift checks take over.
class ClockService {
  ClockService(this._client, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const _tag = 'clock';

  final SupabaseClient _client;
  final DateTime Function() _now;
  final List<ClockSample> _samples = [];
  int? _offsetMs;

  int get serverNowMs => _now().millisecondsSinceEpoch + (_offsetMs ?? 0);

  /// One measurement. Returns false when the round trip was too slow or the call failed.
  Future<bool> measure() async {
    try {
      final t0 = _now().millisecondsSinceEpoch;
      final serverMs = (await _client.rpc('get_server_time') as num).toInt();
      final t1 = _now().millisecondsSinceEpoch;
      final sample = clockSampleFrom(t0: t0, t1: t1, serverMs: serverMs);
      if (sample == null) return false;
      _samples.add(sample);
      _samples.removeWhere((s) => t1 - s.takenAtMs > offsetSampleMaxAgeMs);
      _offsetMs = bestOffsetMs(_samples, t1) ?? _offsetMs;
      return true;
    } catch (error) {
      AppLog.warn(_tag, 'Clock measurement failed', error: error);
      return false;
    }
  }
}
