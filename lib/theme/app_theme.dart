import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';

/// Shared light / dark themes for the whole app.
class AppTheme {
  AppTheme._();

  /// Connected naskh family bundled in [pubspec.yaml]. Used whenever the UI
  /// is Arabic so HarfBuzz can join letters; Roboto/latin fallbacks render
  /// isolated glyphs.
  static const arabicFontFamily = 'NotoNaskhArabic';

  /// Light or dark theme, with Arabic script applied when the locale is RTL.
  static ThemeData localized({required bool dark}) {
    final base = dark ? AppTheme.dark : AppTheme.light;
    if (!AppLocale.instance.isRtl) return base;
    return withArabicScript(base);
  }

  static ThemeData withArabicScript(ThemeData base) {
    TextStyle? ar(TextStyle? style) {
      if (style == null) return null;
      return style.copyWith(
        fontFamily: arabicFontFamily,
        letterSpacing: 0,
        fontFamilyFallback: const [arabicFontFamily],
      );
    }

    TextTheme arabicize(TextTheme theme) {
      return theme.copyWith(
        displayLarge: ar(theme.displayLarge),
        displayMedium: ar(theme.displayMedium),
        displaySmall: ar(theme.displaySmall),
        headlineLarge: ar(theme.headlineLarge),
        headlineMedium: ar(theme.headlineMedium),
        headlineSmall: ar(theme.headlineSmall),
        titleLarge: ar(theme.titleLarge),
        titleMedium: ar(theme.titleMedium),
        titleSmall: ar(theme.titleSmall),
        bodyLarge: ar(theme.bodyLarge),
        bodyMedium: ar(theme.bodyMedium),
        bodySmall: ar(theme.bodySmall),
        labelLarge: ar(theme.labelLarge),
        labelMedium: ar(theme.labelMedium),
        labelSmall: ar(theme.labelSmall),
      );
    }

    return base.copyWith(
      textTheme: arabicize(base.textTheme),
      primaryTextTheme: arabicize(base.primaryTextTheme),
      appBarTheme: base.appBarTheme.copyWith(
        titleTextStyle: ar(
          base.appBarTheme.titleTextStyle ??
              base.textTheme.titleLarge?.copyWith(
                color: base.appBarTheme.foregroundColor,
              ),
        ),
        toolbarTextStyle: ar(base.appBarTheme.toolbarTextStyle),
      ),
    );
  }

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF00897B),
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF8F9FA),
      cardColor: Colors.white,
      iconTheme: const IconThemeData(),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      brightness: Brightness.light,
    );
  }

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF818CF8),
      brightness: Brightness.dark,
      surface: const Color(0xFF0F172A),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0B1220),
      cardColor: const Color(0xFF1E293B),
      iconTheme: IconThemeData(color: scheme.onSurface),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surfaceContainerHighest,
        foregroundColor: scheme.onSurface,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF1E293B),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xFF1E293B),
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF1E293B),
        surfaceTintColor: Colors.transparent,
      ),
      dividerColor: scheme.outlineVariant,
      brightness: Brightness.dark,
    );
  }
}
