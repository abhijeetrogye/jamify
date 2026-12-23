import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Theme tokens that Material's ColorScheme does not cover: chat bubbles,
/// accents, and semantic states.
///
/// Read them with `context.tokens` (see app_theme.dart) so both themes stay in sync.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.accent,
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
    required this.panel,
  });

  /// Text and icon accent (navy mist on dark, navy on light).
  final Color accent;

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

  /// Fill for raised panels such as the emoji picker.
  final Color panel;

  static const dark = AppTokens(
    accent: AppColors.navyMist,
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
    panel: AppColors.nightRaised,
  );

  static const light = AppTokens(
    accent: AppColors.navy,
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
    panel: AppColors.paperRaised,
  );

  @override
  AppTokens copyWith({
    Color? accent,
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
    Color? panel,
  }) {
    return AppTokens(
      accent: accent ?? this.accent,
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
      panel: panel ?? this.panel,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppTokens(
      accent: l(accent, other.accent),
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
      panel: l(panel, other.panel),
    );
  }
}
