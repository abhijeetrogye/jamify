import 'package:material_ui/material_ui.dart';

/// Three bouncing bars: "playing now". Still bars when [playing] is false.
class EqualizerBars extends StatefulWidget {
  const EqualizerBars({
    super.key,
    this.size = 12,
    this.color = Colors.white,
    this.playing = true,
  });

  final double size;
  final Color color;
  final bool playing;

  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(EqualizerBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) _c.repeat();
    if (!widget.playing && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        double h(double phase) {
          if (!widget.playing) return s * (0.35 + phase * 0.4);
          final t = (_c.value + phase) % 1.0;
          return s * (0.3 + 0.7 * (t < 0.5 ? t * 2 : (1 - t) * 2));
        }

        return SizedBox(
          width: s,
          height: s,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final phase in const [0.0, 0.35, 0.7])
                Container(
                  width: s / 4.5,
                  height: h(phase),
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
