import 'package:material_ui/material_ui.dart';

import 'nc_tokens.dart';

/// Builds the NetCare PRO theme for one brightness.
ThemeData buildNetCareTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: NcPalette.teal,
        brightness: brightness,
      ).copyWith(
        primary: dark ? NcPalette.teal : const Color(0xFF0E9E8F),
        secondary: NcPalette.azure,
        tertiary: NcPalette.violet,
        error: NcPalette.poor,
        surface: dark ? NcPalette.nightSurface : NcPalette.daySurface,
        surfaceContainerLowest: dark ? NcPalette.night : NcPalette.day,
        surfaceContainerHigh: dark
            ? NcPalette.nightRaised
            : const Color(0xFFEAF0F7),
        outlineVariant: dark ? NcPalette.nightLine : NcPalette.dayLine,
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    scaffoldBackgroundColor: dark ? NcPalette.night : NcPalette.day,
    visualDensity: VisualDensity.standard,
  );
  // One type scale for the whole app. Each role has one job, so a card title
  // is the same size everywhere and a number always reads as a number.
  const tabular = [FontFeature.tabularFigures()];
  final t = base.textTheme;
  final text = t.copyWith(
    // The hero reading: health score, gauge speed, signal strength.
    displaySmall: t.displaySmall?.copyWith(
      fontSize: NcType.hero,
      height: 1.05,
      fontWeight: FontWeight.w900,
      letterSpacing: -1,
      fontFeatures: tabular,
    ),
    // Page titles, and only page titles.
    headlineSmall: t.headlineSmall?.copyWith(
      fontSize: NcType.page,
      height: 1.15,
      fontWeight: FontWeight.w900,
      letterSpacing: -.5,
    ),
    // A metric's value.
    titleLarge: t.titleLarge?.copyWith(
      fontSize: NcType.value,
      height: 1.15,
      fontWeight: FontWeight.w800,
      letterSpacing: -.3,
      fontFeatures: tabular,
    ),
    // Card titles.
    titleMedium: t.titleMedium?.copyWith(
      fontSize: NcType.card,
      height: 1.25,
      fontWeight: FontWeight.w700,
    ),
    // Row and item titles inside a card.
    titleSmall: t.titleSmall?.copyWith(
      fontSize: NcType.item,
      height: 1.3,
      fontWeight: FontWeight.w700,
    ),
    bodyLarge: t.bodyLarge?.copyWith(fontSize: 15, height: 1.45),
    bodyMedium: t.bodyMedium?.copyWith(fontSize: NcType.body, height: 1.45),
    bodySmall: t.bodySmall?.copyWith(fontSize: NcType.caption, height: 1.4),
    labelLarge: t.labelLarge?.copyWith(
      fontSize: NcType.item,
      fontWeight: FontWeight.w700,
    ),
    labelMedium: t.labelMedium?.copyWith(
      fontSize: NcType.caption,
      fontWeight: FontWeight.w600,
    ),
    // Small-caps section labels and tags.
    labelSmall: t.labelSmall?.copyWith(
      fontSize: NcType.tag,
      fontWeight: FontWeight.w800,
      letterSpacing: .4,
    ),
  );
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(NcRadius.md),
  );
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      shape: shape,
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: NcButton.size,
        padding: NcButton.padding,
        shape: shape,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: NcButton.size,
        padding: NcButton.padding,
        shape: shape,
        textStyle: text.labelLarge,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: NcButton.size,
        padding: NcButton.padding,
        shape: shape,
        textStyle: text.labelLarge,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: shape,
        selectedBackgroundColor: scheme.primary.withValues(alpha: .18),
        selectedForegroundColor: scheme.primary,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant),
      selectedColor: scheme.primary.withValues(alpha: .2),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? NcPalette.nightRaised : const Color(0xFFF0F4FA),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(NcRadius.sm),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(NcRadius.sm),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: BoxDecoration(
        borderRadius: const BorderRadius.all(NcRadius.pill),
        color: scheme.primary.withValues(alpha: dark ? .18 : .14),
      ),
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      labelStyle: text.labelLarge,
      tabAlignment: TabAlignment.start,
      splashBorderRadius: const BorderRadius.all(NcRadius.pill),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: .18),
      selectedIconTheme: IconThemeData(color: scheme.primary),
      selectedLabelTextStyle: text.labelMedium?.copyWith(
        color: scheme.primary,
        fontWeight: FontWeight.w800,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.outlineVariant,
      borderRadius: const BorderRadius.all(NcRadius.pill),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    listTileTheme: const ListTileThemeData(
      shape: shape,
      contentPadding: EdgeInsets.symmetric(horizontal: 12),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
