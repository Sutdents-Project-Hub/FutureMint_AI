import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

abstract final class FutureMintTheme {
  static ThemeData light() => _theme(Brightness.light);
  static ThemeData dark() => _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final canvas = dark ? FutureMintTokens.darkCanvas : FutureMintTokens.canvas;
    final raised = dark
        ? FutureMintTokens.darkSurfaceRaised
        : FutureMintTokens.mintSoft;
    final scheme = ColorScheme.fromSeed(
      seedColor: FutureMintTokens.mint,
      brightness: brightness,
      primary: dark ? const Color(0xFFB8AEFF) : FutureMintTokens.mint,
      onPrimary: dark ? FutureMintTokens.ink : Colors.white,
      primaryContainer: dark
          ? const Color(0xFF393368)
          : const Color(0xFFE4DFFC),
      onPrimaryContainer: dark ? const Color(0xFFFBF9FF) : FutureMintTokens.ink,
      secondary: dark ? const Color(0xFFC3BCFF) : FutureMintTokens.teal,
      onSecondary: dark ? FutureMintTokens.ink : Colors.white,
      secondaryContainer: dark
          ? const Color(0xFF64302C)
          : FutureMintTokens.coralSoft,
      onSecondaryContainer: dark
          ? const Color(0xFFFFF4F2)
          : FutureMintTokens.ink,
      surface: dark ? FutureMintTokens.darkSurface : FutureMintTokens.paper,
      onSurface: dark ? const Color(0xFFF6F4FF) : FutureMintTokens.ink,
      onSurfaceVariant: dark
          ? const Color(0xFFB6B3CA)
          : FutureMintTokens.inkMuted,
      outline: dark ? const Color(0xFF8E8BA6) : FutureMintTokens.outline,
      outlineVariant: dark
          ? FutureMintTokens.darkHairline
          : FutureMintTokens.hairline,
      error: dark ? const Color(0xFFFFB4AB) : FutureMintTokens.danger,
      errorContainer: dark
          ? const Color(0xFF4C2422)
          : FutureMintTokens.dangerSoft,
      onErrorContainer: dark ? const Color(0xFFFFDAD5) : FutureMintTokens.ink,
    );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      visualDensity: VisualDensity.standard,
    );
    final text = base.textTheme;
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(FutureMintTokens.radiusControl),
    );
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(FutureMintTokens.radiusControl),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      splashFactory: InkSparkle.splashFactory,
      textTheme: text.copyWith(
        displaySmall: text.displaySmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -1,
          height: 1.1,
        ),
        headlineMedium: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -.4,
          height: 1.2,
          fontSize: 28,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -.2,
          height: 1.25,
          fontSize: 22,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
          height: 1.3,
          fontSize: 19,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
          height: 1.35,
          fontSize: 16,
        ),
        bodyLarge: text.bodyLarge?.copyWith(height: 1.5, letterSpacing: 0),
        bodyMedium: text.bodyMedium?.copyWith(
          height: 1.5,
          letterSpacing: 0,
          fontSize: 15,
        ),
        bodySmall: text.bodySmall?.copyWith(
          height: 1.45,
          letterSpacing: 0,
          fontSize: 13,
          color: scheme.onSurfaceVariant,
        ),
        labelLarge: text.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        ),
      ),
      appBarTheme: AppBarTheme(
        toolbarHeight: FutureMintTokens.headerHeight,
        backgroundColor: canvas,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleMedium?.copyWith(
          color: scheme.onSurface,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        ),
        systemOverlayStyle:
            (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                .copyWith(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: Colors.transparent,
                ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        },
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FutureMintTokens.radiusMedium),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: FutureMintTokens.space4,
        ),
        minVerticalPadding: FutureMintTokens.space3,
        horizontalTitleGap: FutureMintTokens.space3,
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: text.bodyLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        subtitleTextStyle: text.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontSize: 13,
          height: 1.45,
          letterSpacing: 0,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.w700,
        ),
        hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: .8),
        ),
        helperMaxLines: 3,
        errorMaxLines: 3,
        border: inputBorder(scheme.outlineVariant),
        enabledBorder: inputBorder(scheme.outlineVariant),
        focusedBorder: inputBorder(scheme.primary, 2),
        errorBorder: inputBorder(scheme.error),
        focusedErrorBorder: inputBorder(scheme.error, 2),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: FutureMintTokens.space4,
          vertical: FutureMintTokens.space4,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, FutureMintTokens.controlHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: FutureMintTokens.space5,
            vertical: FutureMintTokens.space3,
          ),
          shape: controlShape,
          textStyle: text.labelLarge!.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, FutureMintTokens.controlHeight),
          foregroundColor: scheme.onSurface,
          backgroundColor: scheme.surface,
          padding: const EdgeInsets.symmetric(
            horizontal: FutureMintTokens.space5,
            vertical: FutureMintTokens.space3,
          ),
          side: BorderSide(color: scheme.outlineVariant),
          shape: controlShape,
          textStyle: text.labelLarge!.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: scheme.primary,
          padding: const EdgeInsets.symmetric(
            horizontal: FutureMintTokens.space3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FutureMintTokens.radiusSmall),
          ),
          textStyle: text.labelLarge!.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        // A lighter pill on phones; the padded tap target stays 48dp.
        padding: const EdgeInsets.symmetric(
          horizontal: FutureMintTokens.space2,
          vertical: FutureMintTokens.space1,
        ),
        backgroundColor: scheme.surface,
        selectedColor: scheme.primaryContainer,
        showCheckmark: false,
        side: BorderSide(color: scheme.outlineVariant),
        shape: const StadiumBorder(),
        labelStyle: text.labelLarge!.copyWith(
          color: scheme.onSurface,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: FutureMintTokens.navigationHeight,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: raised,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return text.labelMedium!.copyWith(
            fontSize: 12,
            height: 1.2,
            letterSpacing: 0,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: raised,
        indicatorShape: const StadiumBorder(),
        selectedIconTheme: IconThemeData(color: scheme.primary),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.primaryContainer
                : scheme.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: scheme.outlineVariant),
          ),
          shape: WidgetStatePropertyAll(controlShape),
          textStyle: WidgetStatePropertyAll(
            text.labelLarge!.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.outline.withValues(alpha: .35),
        ),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : Colors.white,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        modalBackgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(FutureMintTokens.radiusLarge),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark
            ? FutureMintTokens.darkSurfaceRaised
            : FutureMintTokens.paper,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: text.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FutureMintTokens.radiusLarge),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFFECE9FF) : FutureMintTokens.ink,
        contentTextStyle: text.bodyMedium!.copyWith(
          color: dark ? FutureMintTokens.ink : FutureMintTokens.paper,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        shape: controlShape,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: dark
            ? FutureMintTokens.darkSurfaceRaised
            : FutureMintTokens.hairline,
      ),
      sliderTheme: base.sliderTheme.copyWith(
        trackHeight: 6,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: dark
            ? FutureMintTokens.darkSurfaceRaised
            : FutureMintTokens.hairline,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: .12),
      ),
    );
  }
}
