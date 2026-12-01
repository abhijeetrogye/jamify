import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logging/app_log.dart';

/// Who has the app open right now, on any screen (ux.md 4.7).
///
/// One shared realtime channel. A phone is tracked only while the app is in the foreground:
/// going to the background (or closing the app) removes it at once, so "online" is accurate.
class PresenceService {
  PresenceService({required this.client, required this.userId});

  static const _tag = 'presence';
  static const _channelName = 'online';

  final SupabaseClient client;
  final String userId;

  final StreamController<Set<String>> _controller =
      StreamController.broadcast();
  RealtimeChannel? _channel;
  bool _foreground = true;
  bool _subscribed = false;
  Set<String> _online = const {};
  Timer? _retry;

  /// False until the first sync arrives, so screens can fall back to something else.
  bool get ready => _subscribed;

  Set<String> get online => _online;
  Stream<Set<String>> get stream => _controller.stream;

  Future<void> start() async {
    if (_channel != null || userId.isEmpty) return;
    final channel = client.channel(_channelName);
    channel.onPresenceSync((_) => _emit());
    channel.subscribe((status, error) async {
      if (error != null) AppLog.warn(_tag, 'subscribe error', error: error);
      if (status == RealtimeSubscribeStatus.subscribed) {
        _subscribed = true;
        await _applyTracking();
      } else if (status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        _subscribed = false;
      }
    });
    _channel = channel;
  }

  Future<void> setForeground(bool foreground) async {
    _foreground = foreground;
    await _applyTracking();
  }

  Future<void> _applyTracking() async {
    final channel = _channel;
    if (channel == null || !_subscribed) return;
    try {
      if (_foreground) {
        await channel.track({
          'user_id': userId,
          'at': DateTime.now().millisecondsSinceEpoch,
        });
      } else {
        await channel.untrack();
      }
    } catch (error) {
      AppLog.warn(_tag, 'track failed', error: error);
    }
  }

  void _emit() {
    final channel = _channel;
    if (channel == null) return;
    final ids = <String>{};
    for (final state in channel.presenceState()) {
      for (final presence in state.presences) {
        final id = presence.payload['user_id'] as String?;
        if (id != null) ids.add(id);
      }
    }
    _online = ids;
    if (!_controller.isClosed) _controller.add(ids);
  }

  Future<void> dispose() async {
    _retry?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      try {
        await channel.untrack();
      } catch (_) {}
      await client.removeChannel(channel);
    }
    await _controller.close();
  }
}
