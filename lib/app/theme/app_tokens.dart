import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Theme tokens that Material's ColorScheme does not cover: chat bubbles,
/// accents, semantic states, and glass tints (style.md sections 2.4 and 5.2).
///
/// Read them with `context.tokens` (see app_theme.dart) so both themes stay in sync.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.accent,
    required this.secondary,
    required this.secondaryAccent,
    required this.textSecondary,
    required this.surfaceHigh,
    required this.outline,
    required this.bubbleOwn,
    required this.bubbleOwnText,
    required this.bubbleOther,
    required this.bubbleOtherText,
    required this.success,
    required this.warning,
    required this.errorColor,
    required this.glassTopBar,
    required this.glassInput,
    required this.glassMiniPlayer,
    required this.glassSheet,
    required this.glassFallback,
  });

  /// Text and icon accent (navy mist on dark, navy on light).
  final Color accent;

  /// Shared-music and secondary actions.
  final Color secondary;

  /// Lighter grape for accents on dark backgrounds.
  final Color secondaryAccent;

  final Color textSecondary;
  final Color surfaceHigh;
  final Color outline;

  final Color bubbleOwn;
  final Color bubbleOwnText;
  final Color bubbleOther;
  final Color bubbleOtherText;

  final Color success;
  final Color warning;
  final Color errorColor;

  /// Glass tints: translucent colors laid over the backdrop blur.
  final Color glassTopBar;
  final Color glassInput;
  final Color glassMiniPlayer;
  final Color glassSheet;

  /// Solid color used when glass is turned off (reduce transparency).
  final Color glassFallback;

  static const dark = AppTokens(
    accent: AppColors.navyMist,
    secondary: AppColors.chalkSoft,
    secondaryAccent: AppColors.chalkSoft,
    textSecondary: AppColors.chalkSoft,
    surfaceHigh: AppColors.nightHigh,
    outline: Color(0x14FFFFFF), // white at 8%
    bubbleOwn: AppColors.navyDusk,
    bubbleOwnText: AppColors.white,
    bubbleOther: AppColors.nightHigh,
    bubbleOtherText: AppColors.chalk,
    success: AppColors.successDark,
    warning: AppColors.warningDark,
    errorColor: AppColors.errorDark,
    glassTopBar: Color(0xEB111110), // night at 92%
    glassInput: Color(0xF21A1A18), // night raised at 95%
    glassMiniPlayer: Color(0xF5242422), // night high at 96%
    glassSheet: Color(0xFA1A1A18), // night raised at 98%
    glassFallback: AppColors.nightRaised,
  );

  static const light = AppTokens(
    accent: AppColors.navy,
    secondary: AppColors.inkSoft,
    secondaryAccent: AppColors.inkSoft,
    textSecondary: AppColors.inkSoft,
    surfaceHigh: AppColors.paperHigh,
    outline: AppColors.hairline,
    bubbleOwn: AppColors.navy,
    bubbleOwnText: AppColors.white,
    bubbleOther: AppColors.paperRaised,
    bubbleOtherText: AppColors.ink,
    success: AppColors.successLight,
    warning: AppColors.warningLight,
    errorColor: AppColors.errorLight,
    glassTopBar: Color(0xEBF7F6F2), // paper at 92%
    glassInput: Color(0xF5FFFFFF), // white at 96%
    glassMiniPlayer: Color(0xF5FFFFFF), // white at 96%
    glassSheet: Color(0xFAFFFFFF), // white at 98%
    glassFallback: AppColors.paperRaised,
  );

  @override
  AppTokens copyWith({
    Color? accent,
    Color? secondary,
    Color? secondaryAccent,
    Color? textSecondary,
    Color? surfaceHigh,
    Color? outline,
    Color? bubbleOwn,
    Color? bubbleOwnText,
    Color? bubbleOther,
    Color? bubbleOtherText,
    Color? success,
    Color? warning,
    Color? errorColor,
    Color? glassTopBar,
    Color? glassInput,
    Color? glassMiniPlayer,
    Color? glassSheet,
    Color? glassFallback,
  }) {
    return AppTokens(
      accent: accent ?? this.accent,
      secondary: secondary ?? this.secondary,
      secondaryAccent: secondaryAccent ?? this.secondaryAccent,
      textSecondary: textSecondary ?? this.textSecondary,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      outline: outline ?? this.outline,
      bubbleOwn: bubbleOwn ?? this.bubbleOwn,
      bubbleOwnText: bubbleOwnText ?? this.bubbleOwnText,
      bubbleOther: bubbleOther ?? this.bubbleOther,
      bubbleOtherText: bubbleOtherText ?? this.bubbleOtherText,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      errorColor: errorColor ?? this.errorColor,
      glassTopBar: glassTopBar ?? this.glassTopBar,
      glassInput: glassInput ?? this.glassInput,
      glassMiniPlayer: glassMiniPlayer ?? this.glassMiniPlayer,
      glassSheet: glassSheet ?? this.glassSheet,
      glassFallback: glassFallback ?? this.glassFallback,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppTokens(
      accent: l(accent, other.accent),
      secondary: l(secondary, other.secondary),
      secondaryAccent: l(secondaryAccent, other.secondaryAccent),
      textSecondary: l(textSecondary, other.textSecondary),
      surfaceHigh: l(surfaceHigh, other.surfaceHigh),
      outline: l(outline, other.outline),
      bubbleOwn: l(bubbleOwn, other.bubbleOwn),
      bubbleOwnText: l(bubbleOwnText, other.bubbleOwnText),
      bubbleOther: l(bubbleOther, other.bubbleOther),
      bubbleOtherText: l(bubbleOtherText, other.bubbleOtherText),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      errorColor: l(errorColor, other.errorColor),
      glassTopBar: l(glassTopBar, other.glassTopBar),
      glassInput: l(glassInput, other.glassInput),
      glassMiniPlayer: l(glassMiniPlayer, other.glassMiniPlayer),
      glassSheet: l(glassSheet, other.glassSheet),
      glassFallback: l(glassFallback, other.glassFallback),
    );
  }
}
