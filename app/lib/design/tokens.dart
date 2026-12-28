import 'package:flutter/material.dart';

/// Single source for colour, spacing, radius and layout values.
///
/// Spacing follows a 4pt grid. Every page, header and bottom action shares
/// [pageGutter], so text, cards and icon glyphs start on the same line.
abstract final class FutureMintTokens {
  // Brand
  static const mint = Color(0xFF6D5BD0);
  static const mintSoft = Color(0xFFEFECFD);
  static const teal = Color(0xFF4B3FA7);
  static const tealDark = Color(0xFF342B7C);
  static const lavender = Color(0xFFA58CE8);
  static const lavenderInk = Color(0xFF6953A7);
  static const lavenderSoft = Color(0xFFF1EDFD);

  /// Fresh accent for progress and positive fills on the indigo hero.
  static const fresh = Color(0xFF8DF0C6);

  // Neutrals
  static const ink = Color(0xFF1B1B2A);
  static const inkMuted = Color(0xFF5F5D73);
  static const cream = Color(0xFFF6F5FB);
  static const paper = Color(0xFFFFFFFF);
  static const hairline = Color(0xFFE6E4F0);
  static const outline = Color(0xFF7A7890);
  static const canvas = cream;
  static const darkCanvas = Color(0xFF12111C);
  static const darkSurface = Color(0xFF1D1C2A);
  static const darkSurfaceRaised = Color(0xFF29273A);
  static const darkHairline = Color(0xFF35334A);

  // Accents. `*Soft` is the light surface, `*Ink` the readable text colour.
  static const coral = Color(0xFFF96F61);
  static const coralSoft = Color(0xFFFFECE9);
  static const coralInk = Color(0xFFB23A32);
  static const sun = Color(0xFFF7C94C);
  static const sunSoft = Color(0xFFFFF5D6);
  static const sky = Color(0xFF80C5EC);
  static const skyInk = Color(0xFF2B6587);
  static const skySoft = Color(0xFFE8F5FC);
  static const periwinkle = Color(0xFF8EA4E7);
  static const periwinkleSoft = Color(0xFFEAEEFC);
  static const orange = Color(0xFFFFB34D);
  static const orangeSoft = Color(0xFFFFEFD9);
  static const pink = Color(0xFFE879C9);
  static const pinkSoft = Color(0xFFFBE9F5);
  static const neonPurple = Color(0xFF7B6BFF);
  static const neonGlow = Color(0xFF9B8CFF);
  static const amber = Color(0xFF8F4E00);
  static const positive = Color(0xFF117A4B);
  static const positiveSoft = Color(0xFFE2F6EC);
  static const danger = Color(0xFFB42318);
  static const dangerSoft = Color(0xFFFDECEA);

  static const radiusSmall = 12.0;
  static const radiusControl = 16.0;
  static const radiusMedium = 20.0;
  static const radiusLarge = 24.0;

  static const space1 = 4.0;
  static const space2 = 8.0;
  static const space3 = 12.0;
  static const space4 = 16.0;
  static const space5 = 24.0;
  static const space6 = 32.0;
  static const space7 = 48.0;
  static const space8 = 64.0;

  /// Vertical rhythm: between cards of one topic, and between topics.
  static const cardGap = 12.0;
  static const sectionGap = 28.0;

  static const pageMaxWidth = 1200.0;
  static const contentNarrow = 640.0;
  static const contentReading = 840.0;
  static const contentCanvas = 980.0;
  static const railBreakpoint = 720.0;
  static const desktopCanvasBreakpoint = 900.0;
  static const wideBreakpoint = 1100.0;
  static const dashboardBentoWidth = 900.0;
  static const controlHeight = 52.0;
  static const headerHeight = 56.0;
  static const navigationHeight = 64.0;

  static double pageGutter(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 360) return space4;
    if (width < railBreakpoint) return 20;
    if (width < wideBreakpoint) return space5;
    return space6;
  }

  static EdgeInsets cardPadding(BuildContext context) => EdgeInsets.all(
    MediaQuery.sizeOf(context).width < railBreakpoint ? space4 : space5,
  );

  static bool largeText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) >= 1.3;

  // Light-only ink colors fall below 4.5:1 on the dark canvas. These helpers
  // keep the same semantic meaning while switching to readable dark variants.
  static const positiveOnDark = Color(0xFF6FE3A5);
  static const dangerOnDark = Color(0xFFFF9B8F);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Brand ink for labels, income values and first chart series.
  static Color brandInk(BuildContext context) =>
      isDark(context) ? const Color(0xFFB8AEFF) : teal;

  static Color positiveInk(BuildContext context) =>
      isDark(context) ? positiveOnDark : positive;

  static Color dangerInk(BuildContext context) =>
      isDark(context) ? dangerOnDark : danger;

  /// Taiwan market convention: red rises, green falls. Only for quotes and
  /// investment results; budgets and income keep the usual good/bad colours.
  static Color marketInk(BuildContext context, num change) => change > 0
      ? dangerInk(context)
      : change < 0
      ? positiveInk(context)
      : Theme.of(context).colorScheme.onSurfaceVariant;

  /// Lightens a light-surface accent (kicker, label) for the dark canvas.
  static Color accentInk(BuildContext context, Color accent) =>
      isDark(context) ? Color.lerp(accent, Colors.white, .48)! : accent;

  /// A quiet tinted surface: the given light tint, or the raised dark surface.
  static Color softSurface(BuildContext context, Color light) =>
      isDark(context) ? darkSurfaceRaised : light;

  /// Background for a small icon tile in the accent's own hue.
  static Color tint(BuildContext context, Color accent) =>
      accent.withValues(alpha: isDark(context) ? .22 : .16);
}
