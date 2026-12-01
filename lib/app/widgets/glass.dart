import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/logging/app_log.dart';
import '../preferences.dart';
import '../theme/app_theme.dart';

/// Quiet material for floating chrome (top bars, the dock, the mini player, sheets): a light
/// backdrop blur under a near-solid tint and a hairline edge. Message bubbles and list rows
/// never use it.
///
/// Falls back to a solid surface when the user turns on "Reduce glass effects", when the OS
/// asks for high contrast, or when frames stay slow (see [GlassPerformance]).
class Glass extends ConsumerWidget {
  const Glass({
    super.key,
    required this.child,
    required this.tint,
    this.tintGradient,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.blur = 16,
    this.shadow = true,
  });

  final Widget child;

  /// Near-solid color laid over the blurred backdrop.
  final Color tint;

  /// Optional gradient over the tint.
  final Gradient? tintGradient;

  final BorderRadius borderRadius;

  /// Blur radius in logical pixels.
  final double blur;

  final bool shadow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduce =
        ref.watch(reduceGlassProvider) || MediaQuery.highContrastOf(context);
    final edge = borderRadius == BorderRadius.zero
        ? null
        : Border.all(color: tokens.outline);

    return RepaintBoundary(
      child: ValueListenableBuilder<bool>(
        valueListenable: GlassPerformance.degraded,
        builder: (context, slow, _) {
          final solid = reduce || slow;
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              boxShadow: shadow
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: dark ? 0.4 : 0.08,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: borderRadius,
              child: Stack(
                children: [
                  if (!solid)
                    Positioned.fill(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  Positioned.fill(
                    child: ColoredBox(
                      color: solid ? tokens.glassFallback : tint,
                    ),
                  ),
                  if (tintGradient != null && !solid)
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(gradient: tintGradient),
                      ),
                    ),
                  if (edge != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: borderRadius,
                            border: edge,
                          ),
                        ),
                      ),
                    ),
                  child,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Frame-time monitor: when frames stay slow across several windows, glass turns into
/// solid surfaces for the rest of the session.
abstract final class GlassPerformance {
  static const _windowFrames = 120;
  static const _slowFrame = Duration(milliseconds: 24);
  static const _slowShare = 0.25;
  static const _badWindowsToDegrade = 3;

  static final ValueNotifier<bool> degraded = ValueNotifier(false);

  static bool _started = false;
  static int _seen = 0;
  static int _slow = 0;
  static int _badWindows = 0;

  static void start() {
    if (_started) return;
    _started = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  static void _onTimings(List<FrameTiming> timings) {
    if (degraded.value) return;
    for (final t in timings) {
      _seen++;
      if (t.totalSpan > _slowFrame) _slow++;
      if (_seen < _windowFrames) continue;
      final share = _slow / _seen;
      _badWindows = share > _slowShare ? _badWindows + 1 : 0;
      _seen = 0;
      _slow = 0;
      if (_badWindows >= _badWindowsToDegrade) {
        AppLog.warn(
          'glass',
          'frames stayed slow; using solid surfaces for this session',
        );
        degraded.value = true;
        return;
      }
    }
  }
}
