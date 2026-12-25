import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// HostelSwap design tokens.
/// Direction: calm "campus fintech" – ink neutrals, one confident brand colour
/// (LPU-adjacent ember orange), a teal for positive states, generous spacing,
/// flat surfaces separated by hairline borders rather than heavy shadows.
class AppColors {
  static const brand = Color(0xFFE4572E); // ember
  static const brandDeep = Color(0xFFB83F1D);
  static const teal = Color(0xFF13867A); // success / match
  static const amber = Color(0xFFC98A0C); // pending / warning
  static const red = Color(0xFFC8372D);
  static const ink = Color(0xFF14171F);
  static const ink2 = Color(0xFF4A5060);
  static const ink3 = Color(0xFF8A90A0);
  static const line = Color(0xFFE6E8EE);
  static const paper = Color(0xFFF6F7F9);
  static const white = Color(0xFFFFFFFF);
  // dark
  static const night = Color(0xFF0E1015);
  static const night2 = Color(0xFF171A22);
  static const night3 = Color(0xFF222632);
  static const nightLine = Color(0xFF2B303D);
}

class Space {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0;
}

class Radii {
  static const s = 10.0, m = 14.0, l = 20.0;
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme(
    brightness: b,
    primary: AppColors.brand,
    onPrimary: Colors.white,
    primaryContainer: dark ? const Color(0xFF3A1D14) : const Color(0xFFFDE9E2),
    onPrimaryContainer: dark ? const Color(0xFFFFC9B8) : AppColors.brandDeep,
    secondary: AppColors.teal,
    onSecondary: Colors.white,
    secondaryContainer: dark ? const Color(0xFF0F2E2B) : const Color(0xFFE0F3F0),
    onSecondaryContainer: dark ? const Color(0xFF9EE3D9) : const Color(0xFF0B5C54),
    tertiary: AppColors.amber,
    onTertiary: Colors.white,
    error: AppColors.red,
    onError: Colors.white,
    surface: dark ? AppColors.night : AppColors.paper,
    onSurface: dark ? const Color(0xFFECEEF3) : AppColors.ink,
    onSurfaceVariant: dark ? const Color(0xFFA2A8B6) : AppColors.ink2,
    surfaceContainerLowest: dark ? AppColors.night : AppColors.white,
    surfaceContainerLow: dark ? AppColors.night2 : AppColors.white,
    surfaceContainer: dark ? AppColors.night2 : const Color(0xFFF0F1F4),
    surfaceContainerHigh: dark ? AppColors.night3 : const Color(0xFFEAECF0),
    surfaceContainerHighest: dark ? AppColors.night3 : const Color(0xFFE3E5EA),
    outline: dark ? const Color(0xFF3A4050) : const Color(0xFFCDD1DA),
    outlineVariant: dark ? AppColors.nightLine : AppColors.line,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
  final t = base.textTheme.apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);
  final text = t.copyWith(
    displaySmall: t.displaySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.0, height: 1.1),
    headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.15),
    headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
    titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
    titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.1),
    titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    bodyLarge: t.bodyLarge?.copyWith(height: 1.45),
    bodyMedium: t.bodyMedium?.copyWith(height: 1.45, color: scheme.onSurfaceVariant),
    labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
  );

  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.m), borderSide: BorderSide(color: c, width: w));

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
      centerTitle: false, titleTextStyle: text.titleLarge, foregroundColor: scheme.onSurface),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow, elevation: 0, margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.l), side: BorderSide(color: scheme.outlineVariant))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(scheme.outlineVariant), enabledBorder: border(scheme.outlineVariant),
      focusedBorder: border(scheme.primary, 1.6), errorBorder: border(scheme.error),
      focusedErrorBorder: border(scheme.error, 1.6),
      labelStyle: TextStyle(color: scheme.onSurfaceVariant), floatingLabelStyle: TextStyle(color: scheme.primary)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(54), textStyle: text.labelLarge?.copyWith(fontSize: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m)))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(52), foregroundColor: scheme.onSurface,
      side: BorderSide(color: scheme.outline), textStyle: text.labelLarge?.copyWith(fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m)))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: text.labelLarge)),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide(color: scheme.outlineVariant), backgroundColor: scheme.surfaceContainerLow,
      selectedColor: scheme.primaryContainer, labelStyle: text.labelLarge?.copyWith(fontSize: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)), showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow, surfaceTintColor: Colors.transparent, elevation: 0, height: 68,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant))),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: scheme.surfaceContainerLow, showDragHandle: true,
      surfaceTintColor: Colors.transparent),
    dialogTheme: DialogThemeData(backgroundColor: scheme.surfaceContainerLow, surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.l))),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}
