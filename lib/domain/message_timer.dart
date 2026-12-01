/// Disappearing-messages setting (CHAT-9). Only these values exist server-side.
enum MessageTimer {
  off(null, 'Off'),
  oneHour(Duration(hours: 1), '1 hour'),
  oneDay(Duration(hours: 24), '24 hours'),
  sevenDays(Duration(days: 7), '7 days');

  const MessageTimer(this.duration, this.label);

  final Duration? duration;
  final String label;

  /// Reads a Postgres interval as PostgREST returns it: "01:00:00", "24:00:00", "7 days".
  static MessageTimer fromInterval(String? raw) {
    if (raw == null || raw.isEmpty) return MessageTimer.off;
    var days = 0;
    var rest = raw.trim();
    final dayMatch = RegExp(r'^(\d+) days?').firstMatch(rest);
    if (dayMatch != null) {
      days = int.parse(dayMatch.group(1)!);
      rest = rest.substring(dayMatch.end).trim();
    }
    var hours = 0;
    final clock = RegExp(r'^(\d+):(\d+)').firstMatch(rest);
    if (clock != null) hours = int.parse(clock.group(1)!);
    final total = Duration(hours: days * 24 + hours);
    for (final option in MessageTimer.values) {
      if (option.duration == total) return option;
    }
    return MessageTimer.off;
  }

  /// Value for the set_room_ttl RPC.
  Duration? get ttl => duration;
}
