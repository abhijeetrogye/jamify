import 'package:material_ui/material_ui.dart';

/// No brand wash: screens without a song sit on the plain canvas.
const List<Color> kBrandAurora = [];

/// The song's artwork color, or nothing when no song is playing.
List<Color> auroraColorsFor(Color? art) => art == null ? kBrandAurora : [art];

/// Static backdrop: the canvas color, with a soft wash of the song's artwork color fading
/// out from the top when [colors] holds one. No motion, no glow.
class Aurora extends StatelessWidget {
  const Aurora({
    super.key,
    required this.colors,
    this.base,
    this.intensity = 1,
    this.animate = false,
  });

  final List<Color> colors;

  /// Canvas color; the theme's scaffold color when null.
  final Color? base;

  /// 0 to 1: how strong the artwork wash is.
  final double intensity;

  /// Kept for call sites; the backdrop no longer moves.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final canvas = base ?? Theme.of(context).scaffoldBackgroundColor;
    if (colors.isEmpty) {
      return IgnorePointer(
        child: ColoredBox(color: canvas, child: const SizedBox.expand()),
      );
    }
    final wash = Color.lerp(colors.first, canvas, 0.35)!;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.55, 1],
            colors: [
              Color.lerp(canvas, wash, 0.55 * intensity)!,
              Color.lerp(canvas, wash, 0.12 * intensity)!,
              canvas,
            ],
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}
