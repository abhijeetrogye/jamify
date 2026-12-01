import 'package:material_ui/material_ui.dart';

/// Modern classic palette: warm neutrals (paper and ink by day, night and chalk after dark)
/// with one accent, a classic navy. Hierarchy comes from tone, not extra hues.
/// Keep style.md in sync when adding colors.
abstract final class AppColors {
  static const white = Color(0xFFFFFFFF);

  // Light neutrals
  static const paper = Color(0xFFF7F6F2);
  static const paperRaised = Color(0xFFFFFFFF);
  static const paperSunken = Color(0xFFEFEDE7);
  static const paperHigh = Color(0xFFE7E4DC);
  static const hairline = Color(0xFFE2DED5);
  static const ink = Color(0xFF1A1917);
  static const inkSoft = Color(0xFF66635C);

  // Dark neutrals
  static const night = Color(0xFF111110);
  static const nightRaised = Color(0xFF1A1A18);
  static const nightHigh = Color(0xFF242422);
  static const nightHighest = Color(0xFF2E2E2B);
  static const chalk = Color(0xFFEDEBE5);
  static const chalkSoft = Color(0xFFA19E97);

  // The one accent
  static const navy = Color(0xFF1F3B6E);
  static const navyDusk = Color(0xFF2A4677);
  static const navyMist = Color(0xFFA9BCE3);

  // Semantic (light / dark)
  static const errorLight = Color(0xFFB3362F);
  static const errorDark = Color(0xFFE8776F);
  static const successLight = Color(0xFF2E6B4A);
  static const successDark = Color(0xFF7CC39B);
  static const warningLight = Color(0xFF8C5E14);
  static const warningDark = Color(0xFFD9A852);
}
