import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../data/avatar_directory.dart';
import '../../../data/local/app_database.dart';

/// For emoji: Inter has its own plain glyphs for some (a gray ❤), so emoji are drawn with the
/// system color emoji font.
const kEmojiStyle = TextStyle(
  fontFamily: 'Noto Color Emoji',
  fontFamilyFallback: ['Noto Color Emoji', 'Apple Color Emoji'],
  height: 1.15,
);

/// One line describing a message, for reply quotes.
String quoteText(LocalMessage m) {
  if (m.deletedMs != null) return 'This message was deleted';
  if (m.viewOnce) return 'Photo (view once)';
  switch (m.type) {
    case 'image':
      return m.body == 'Photo' ? 'Photo' : 'Photo · ${m.body}';
    case 'voice':
      final ms = m.mediaDurationMs;
      return ms == null
          ? 'Voice note'
          : 'Voice note · ${formatDuration(Duration(milliseconds: ms))}';
    case 'file':
      return m.mediaName ?? m.body;
    default:
      return m.body.replaceAll('\n', ' ');
  }
}

IconData? quoteIcon(LocalMessage m) => m.deletedMs != null
    ? Icons.block_rounded
    : m.viewOnce
    ? Icons.filter_1_rounded
    : switch (m.type) {
        'image' => Icons.photo_rounded,
        'voice' => Icons.mic_rounded,
        'file' => Icons.insert_drive_file_rounded,
        _ => null,
      };

/// Initial on a muted solid tone. The same user always gets the same tone.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.name,
    required this.userId,
    this.size = 32,
    this.online,
    this.ringColor,
  });

  final String name;
  final String userId;
  final double size;

  /// null: no presence dot. true: online. false: offline.
  final bool? online;

  /// Background color of whatever sits behind, so the dot's ring blends in.
  final Color? ringColor;

  static const _tones = <Color>[
    AppColors.navy,
    Color(0xFF5A6B5D), // sage
    Color(0xFF8A5A44), // clay
    Color(0xFF4F5D73), // slate
    Color(0xFF6E5A73), // plum
    Color(0xFF3F6A6A), // teal
  ];

  Widget _initial(String initial) => Text(
    initial,
    style: TextStyle(
      color: Colors.white,
      fontWeight: FontWeight.w700,
      fontSize: size * 0.42,
      height: 1,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tone = _tones[userId.hashCode.abs() % _tones.length];
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();
    final ring = ringColor ?? Theme.of(context).scaffoldBackgroundColor;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ListenableBuilder(
            listenable: AvatarDirectory.instance,
            builder: (context, _) {
              final url = AvatarDirectory.instance.urlFor(
                AvatarDirectory.instance.pathOf(userId),
              );
              return Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(shape: BoxShape.circle, color: tone),
                child: url == null
                    ? _initial(initial)
                    : Image.network(
                        url,
                        key: ValueKey(url),
                        width: size,
                        height: size,
                        fit: BoxFit.cover,
                        cacheWidth: (size * 3).round(),
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => _initial(initial),
                      ),
              );
            },
          ),
          if (online != null)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: size * 0.34,
                height: size * 0.34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: online!
                      ? const Color(0xFF4FAF7A)
                      : AppColors.chalkSoft,
                  border: Border.all(color: ring, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Voice note waveform: rounded bars, with the played part in [active].
class WaveformBars extends StatelessWidget {
  const WaveformBars({
    super.key,
    required this.levels,
    required this.active,
    required this.inactive,
    this.progress = 0,
    this.height = 30,
  });

  /// 0..31 per bar. Empty draws a quiet placeholder.
  final List<int> levels;
  final double progress;
  final Color active;
  final Color inactive;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        size: Size.infinite,
        painter: _WaveformPainter(
          levels: levels.isEmpty ? List.filled(40, 6) : levels,
          progress: progress.clamp(0.0, 1.0),
          active: active,
          inactive: inactive,
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.levels,
    required this.progress,
    required this.active,
    required this.inactive,
  });

  final List<int> levels;
  final double progress;
  final Color active;
  final Color inactive;

  @override
  void paint(Canvas canvas, Size size) {
    final count = levels.length;
    if (count == 0) return;
    final slot = size.width / count;
    final barWidth = (slot * 0.6).clamp(1.5, 4.0);
    final playedBars = (progress * count).floor();
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barWidth;
    for (var i = 0; i < count; i++) {
      final level = levels[i].clamp(1, 31) / 31;
      final h = (size.height * (0.14 + 0.86 * level)).clamp(
        barWidth,
        size.height,
      );
      final x = slot * i + slot / 2;
      paint.color = i < playedBars ? active : inactive;
      canvas.drawLine(
        Offset(x, (size.height - h) / 2),
        Offset(x, (size.height + h) / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.progress != progress ||
      old.levels != levels ||
      old.active != active ||
      old.inactive != inactive;
}

/// "2:08 PM" or "14:08", following the phone's clock setting.
String formatClock(BuildContext context, DateTime time) {
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay.fromDateTime(time),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

/// "Today", "Yesterday", or "12 Mar" (with the year when it is not this year).
String formatDayLabel(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final that = DateTime(day.year, day.month, day.day);
  final diff = today.difference(that).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final label = '${day.day} ${months[day.month - 1]}';
  return day.year == now.year ? label : '$label ${day.year}';
}

/// "1.2 MB", "340 KB".
String formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

/// "0:07", "1:32".
String formatDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
}
