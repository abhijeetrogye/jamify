import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_tokens.dart';

/// Light and dark themes: warm neutrals, one navy accent, Open Sans for all text.
///
/// Filled buttons are ink on paper (light) and chalk on night (dark); the navy accent is
/// kept for links, selection, focus, badges, and the user's own chat bubbles.
abstract final class AppTheme {
  static const _fontFamily = 'OpenSans';

  /// Same family as body text (headings just use larger weight/size).
  static const displayFont = 'OpenSans';

  static ThemeData get dark => _build(
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.navyMist,
      onPrimary: AppColors.night,
      primaryContainer: AppColors.navyDusk,
      onPrimaryContainer: AppColors.white,
      secondary: AppColors.chalkSoft,
      onSecondary: AppColors.night,
      secondaryContainer: AppColors.nightHigh,
      onSecondaryContainer: AppColors.chalk,
      surface: AppColors.nightRaised,
      onSurface: AppColors.chalk,
      onSurfaceVariant: AppColors.chalkSoft,
      surfaceContainerLowest: AppColors.night,
      surfaceContainerLow: AppColors.nightRaised,
      surfaceContainer: AppColors.nightRaised,
      surfaceContainerHigh: AppColors.nightHigh,
      surfaceContainerHighest: AppColors.nightHighest,
      error: AppColors.errorDark,
      outline: Color(0x29FFFFFF),
      outlineVariant: Color(0x14FFFFFF),
      inverseSurface: AppColors.chalk,
      onInverseSurface: AppColors.night,
    ),
    tokens: AppTokens.dark,
    background: AppColors.night,
    raised: AppColors.nightRaised,
    textPrimary: AppColors.chalk,
    textSecondary: AppColors.chalkSoft,
    action: AppColors.chalk,
    onAction: AppColors.night,
  );

  static ThemeData get light => _build(
    brightness: Brightness.light,
    colorScheme: const ColorScheme.light(
      primary: AppColors.navy,
      onPrimary: AppColors.white,
      primaryContainer: AppColors.navy,
      onPrimaryContainer: AppColors.white,
      secondary: AppColors.inkSoft,
      onSecondary: AppColors.white,
      secondaryContainer: AppColors.paperHigh,
      onSecondaryContainer: AppColors.ink,
      surface: AppColors.paperRaised,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkSoft,
      surfaceContainerLowest: AppColors.paperRaised,
      surfaceContainerLow: AppColors.paper,
      surfaceContainer: AppColors.paperSunken,
      surfaceContainerHigh: AppColors.paperSunken,
      surfaceContainerHighest: AppColors.paperHigh,
      error: AppColors.errorLight,
      outline: Color(0xFFD3CFC5),
      outlineVariant: AppColors.hairline,
      inverseSurface: AppColors.ink,
      onInverseSurface: AppColors.paper,
    ),
    tokens: AppTokens.light,
    background: AppColors.paper,
    raised: AppColors.paperRaised,
    textPrimary: AppColors.ink,
    textSecondary: AppColors.inkSoft,
    action: AppColors.ink,
    onAction: AppColors.paper,
  );

  static ThemeData _build({
    required Brightness brightness,
    required ColorScheme colorScheme,
    required AppTokens tokens,
    required Color background,
    required Color raised,
    required Color textPrimary,
    required Color textSecondary,
    required Color action,
    required Color onAction,
  }) {
    final text = _textTheme(textPrimary, textSecondary);
    final dark = brightness == Brightness.dark;
    const radius = 14.0;

    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      fontFamily: _fontFamily,
      textTheme: text,
      extensions: [tokens],
      splashFactory: InkRipple.splashFactory,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleMedium,
      ),
      iconTheme: IconThemeData(color: textPrimary, size: 22),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: action,
          foregroundColor: onAction,
          disabledBackgroundColor: textPrimary.withValues(alpha: 0.1),
          disabledForegroundColor: textPrimary.withValues(alpha: 0.38),
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          textStyle: text.labelLarge,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          side: BorderSide(color: colorScheme.outline),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: tokens.accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: textPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: raised,
        hintStyle: text.bodyLarge?.copyWith(
          color: textSecondary.withValues(alpha: 0.8),
        ),
        labelStyle: text.bodyMedium,
        floatingLabelStyle: text.bodyMedium?.copyWith(color: textPrimary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: field(tokens.outline),
        enabledBorder: field(dark ? tokens.outline : colorScheme.outline),
        focusedBorder: field(textPrimary, 1.2),
        errorBorder: field(tokens.errorColor),
        focusedErrorBorder: field(tokens.errorColor, 1.2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: raised,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: dark ? 0.6 : 0.35),
        showDragHandle: true,
        dragHandleColor: textSecondary.withValues(alpha: 0.4),
        dragHandleSize: const Size(32, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? AppColors.chalk : AppColors.ink,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: dark ? AppColors.night : AppColors.paper,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: dark ? AppColors.navy : AppColors.navyMist,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: raised,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: tokens.outline),
        ),
        textStyle: text.bodyLarge,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: textPrimary,
        textColor: textPrimary,
        subtitleTextStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.outline,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: raised,
        selectedColor: action,
        secondarySelectedColor: action,
        checkmarkColor: onAction,
        side: BorderSide(color: tokens.outline),
        labelStyle: text.labelMedium?.copyWith(color: textPrimary),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: onAction),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: action,
          selectedForegroundColor: onAction,
          foregroundColor: textPrimary,
          side: BorderSide(color: dark ? tokens.outline : colorScheme.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: text.labelLarge,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? onAction : textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? action : raised,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Colors.transparent
              : colorScheme.outline,
        ),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: tokens.accent,
        textColor: dark ? AppColors.night : AppColors.white,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: textPrimary),
      sliderTheme: SliderThemeData(
        activeTrackColor: textPrimary,
        thumbColor: textPrimary,
        inactiveTrackColor: tokens.outline,
        overlayColor: textPrimary.withValues(alpha: 0.08),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dark ? AppColors.chalk : AppColors.ink,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: text.bodySmall?.copyWith(
          color: dark ? AppColors.night : AppColors.paper,
        ),
      ),
    );
  }

  /// Type scale. Serif display sizes carry slight negative tracking; interface text stays
  /// near zero, with small labels opened up a touch.
  static TextTheme _textTheme(Color primary, Color secondary) {
    TextStyle style(
      double size,
      double height,
      FontWeight weight,
      Color c, {
      double? letterSpacing,
      List<FontFeature>? features,
    }) => TextStyle(
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      color: c,
      letterSpacing: letterSpacing,
      fontFeatures: features,
    );

    TextStyle display(double size, double height, {double letterSpacing = 0}) =>
        TextStyle(
          fontFamily: displayFont,
          fontSize: size,
          height: height / size,
          fontWeight: FontWeight.w600,
          color: primary,
          letterSpacing: letterSpacing,
        );

    return TextTheme(
      displayLarge: display(46, 48, letterSpacing: -0.8),
      displayMedium: display(38, 42, letterSpacing: -0.6),
      displaySmall: display(32, 36, letterSpacing: -0.4),
      headlineSmall: display(26, 30, letterSpacing: -0.2),
      titleLarge: style(20, 26, FontWeight.w600, primary, letterSpacing: -0.3),
      titleMedium: style(17, 22, FontWeight.w600, primary, letterSpacing: -0.2),
      titleSmall: style(15, 20, FontWeight.w600, primary, letterSpacing: -0.1),
      bodyLarge: style(16, 23, FontWeight.w400, primary),
      bodyMedium: style(14, 20, FontWeight.w400, secondary),
      bodySmall: style(12, 16, FontWeight.w400, secondary),
      labelLarge: style(15, 20, FontWeight.w600, primary),
      labelMedium: style(13, 16, FontWeight.w500, secondary),
      labelSmall: style(11, 14, FontWeight.w600, secondary, letterSpacing: 0.9),
      // Room code: tabular figures so digits do not jump.
      headlineMedium: style(
        28,
        32,
        FontWeight.w600,
        primary,
        letterSpacing: 4,
        features: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

extension AppThemeContext on BuildContext {
  /// The app's tokens. Falls back to the matching built-in set when a plain Material theme
  /// is used (for example in tests), so screens never fail on a missing extension.
  AppTokens get tokens {
    final theme = Theme.of(this);
    return theme.extension<AppTokens>() ??
        (theme.brightness == Brightness.dark
            ? AppTokens.dark
            : AppTokens.light);
  }
}
