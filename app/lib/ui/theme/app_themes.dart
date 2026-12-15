import 'package:material_ui/material_ui.dart';

import '../../library/library_models.dart';

/// High-contrast highlight palette for inline Find-on-page matches.
@immutable
class ReaderHighlightColors extends ThemeExtension<ReaderHighlightColors> {
  const ReaderHighlightColors({
    required this.matchBackground,
    required this.matchForeground,
    required this.activeMatchBackground,
    required this.activeMatchForeground,
    required this.paragraphBorderColor,
  });

  final Color matchBackground;
  final Color matchForeground;
  final Color activeMatchBackground;
  final Color activeMatchForeground;
  final Color paragraphBorderColor;

  @override
  ReaderHighlightColors copyWith({
    Color? matchBackground,
    Color? matchForeground,
    Color? activeMatchBackground,
    Color? activeMatchForeground,
    Color? paragraphBorderColor,
  }) {
    return ReaderHighlightColors(
      matchBackground: matchBackground ?? this.matchBackground,
      matchForeground: matchForeground ?? this.matchForeground,
      activeMatchBackground:
          activeMatchBackground ?? this.activeMatchBackground,
      activeMatchForeground:
          activeMatchForeground ?? this.activeMatchForeground,
      paragraphBorderColor: paragraphBorderColor ?? this.paragraphBorderColor,
    );
  }

  @override
  ReaderHighlightColors lerp(
    covariant ThemeExtension<ReaderHighlightColors>? other,
    double t,
  ) {
    if (other is! ReaderHighlightColors) return this;
    return ReaderHighlightColors(
      matchBackground: Color.lerp(matchBackground, other.matchBackground, t)!,
      matchForeground: Color.lerp(matchForeground, other.matchForeground, t)!,
      activeMatchBackground: Color.lerp(
        activeMatchBackground,
        other.activeMatchBackground,
        t,
      )!,
      activeMatchForeground: Color.lerp(
        activeMatchForeground,
        other.activeMatchForeground,
        t,
      )!,
      paragraphBorderColor: Color.lerp(
        paragraphBorderColor,
        other.paragraphBorderColor,
        t,
      )!,
    );
  }
}

/// Builds the 4 accessible themes (`Light`, `Dark`, `High-Contrast Light`,
/// `High-Contrast Dark`) using bundled static `NotoSansArabic`.
///
/// All foreground/background pairs meet WCAG AA (`>= 4.5:1`), with primary
/// reading surfaces and high-contrast variants targeting AAA (`>= 7:1`).
abstract final class AppThemes {
  static const String fontFamily = 'NotoSansArabic';
  static const double readerLineHeight = 1.65;
  static const double maxChromeTextScale = 1.75;

  static ThemeMode toFlutterThemeMode(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.system:
        return ThemeMode.system;
      case AppThemeMode.light:
        return ThemeMode.light;
      case AppThemeMode.dark:
        return ThemeMode.dark;
    }
  }

  static ThemeData light({required bool highContrast}) {
    return highContrast ? _highContrastLight() : _standardLight();
  }

  static ThemeData dark({required bool highContrast}) {
    return highContrast ? _highContrastDark() : _standardDark();
  }

  static ThemeData _standardLight() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF1D4ED8), // >= 6.7:1 on #FFFFFF
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: Color(0xFFDBEAFE),
      onPrimaryContainer: Color(0xFF1E3A8A),
      secondary: Color(0xFF0F766E),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFCCFBF1),
      onSecondaryContainer: Color(0xFF134E4A),
      error: Color(0xFFB91C1C),
      onError: Color(0xFFFFFFFF),
      errorContainer: Color(0xFFFEE2E2),
      onErrorContainer: Color(0xFF7F1D1D),
      surface: Color(0xFFFAFAFA),
      onSurface: Color(0xFF111827), // >= 16.5:1 on #FAFAFA
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFF3F4F6),
      surfaceContainer: Color(0xFFE5E7EB),
      surfaceContainerHigh: Color(0xFFD1D5DB),
      onSurfaceVariant: Color(0xFF374151), // >= 9.7:1 on #FAFAFA
      outline: Color(0xFF6B7280),
      outlineVariant: Color(0xFFD1D5DB),
    );
    return _buildTheme(
      scheme: scheme,
      highContrast: false,
      highlights: const ReaderHighlightColors(
        matchBackground: Color(0xFFFEF08A),
        matchForeground: Color(0xFF111827),
        activeMatchBackground: Color(0xFF1D4ED8),
        activeMatchForeground: Color(0xFFFFFFFF),
        paragraphBorderColor: Color(0xFFD1D5DB),
      ),
    );
  }

  static ThemeData _standardDark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF93C5FD), // >= 10.7:1 on #0F172A
      onPrimary: Color(0xFF0F172A),
      primaryContainer: Color(0xFF1E3A8A),
      onPrimaryContainer: Color(0xFFEFF6FF),
      secondary: Color(0xFF5EEAD4),
      onSecondary: Color(0xFF0F172A),
      secondaryContainer: Color(0xFF115E59),
      onSecondaryContainer: Color(0xFFF0FDFA),
      error: Color(0xFFFCA5A5),
      onError: Color(0xFF450A0A),
      errorContainer: Color(0xFF7F1D1D),
      onErrorContainer: Color(0xFFFEF2F2),
      surface: Color(0xFF0F172A),
      onSurface: Color(0xFFF8FAFC), // >= 17.1:1 on #0F172A
      surfaceContainerLowest: Color(0xFF090E1A),
      surfaceContainerLow: Color(0xFF1E293B),
      surfaceContainer: Color(0xFF273549),
      surfaceContainerHigh: Color(0xFF334155),
      onSurfaceVariant: Color(0xFFCBD5E1), // >= 11.4:1 on #0F172A
      outline: Color(0xFF94A3B8),
      outlineVariant: Color(0xFF334155),
    );
    return _buildTheme(
      scheme: scheme,
      highContrast: false,
      highlights: const ReaderHighlightColors(
        matchBackground: Color(0xFF854D0E),
        matchForeground: Color(0xFFFEF9C3),
        activeMatchBackground: Color(0xFFFACC15),
        activeMatchForeground: Color(0xFF0F172A),
        paragraphBorderColor: Color(0xFF334155),
      ),
    );
  }

  static ThemeData _highContrastLight() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF002D9C), // >= 12.1:1 on #FFFFFF
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: Color(0xFFD0E2FF),
      onPrimaryContainer: Color(0xFF000000),
      secondary: Color(0xFF004D40),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFB2DFDB),
      onSecondaryContainer: Color(0xFF000000),
      error: Color(0xFF9B0000),
      onError: Color(0xFFFFFFFF),
      errorContainer: Color(0xFFFFD7D9),
      onErrorContainer: Color(0xFF000000),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF000000), // 21:1
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFF2F2F2),
      surfaceContainer: Color(0xFFE6E6E6),
      surfaceContainerHigh: Color(0xFFD9D9D9),
      onSurfaceVariant: Color(0xFF000000),
      outline: Color(0xFF000000),
      outlineVariant: Color(0xFF000000),
    );
    return _buildTheme(
      scheme: scheme,
      highContrast: true,
      highlights: const ReaderHighlightColors(
        matchBackground: Color(0xFFFFEB3B),
        matchForeground: Color(0xFF000000),
        activeMatchBackground: Color(0xFF002D9C),
        activeMatchForeground: Color(0xFFFFFFFF),
        paragraphBorderColor: Color(0xFF000000),
      ),
    );
  }

  static ThemeData _highContrastDark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFFFEA00), // >= 17.5:1 on #000000
      onPrimary: Color(0xFF000000),
      primaryContainer: Color(0xFF332E00),
      onPrimaryContainer: Color(0xFFFFFFFF),
      secondary: Color(0xFF64FFDA),
      onSecondary: Color(0xFF000000),
      secondaryContainer: Color(0xFF00332C),
      onSecondaryContainer: Color(0xFFFFFFFF),
      error: Color(0xFFFF6E6E),
      onError: Color(0xFF000000),
      errorContainer: Color(0xFF4A0000),
      onErrorContainer: Color(0xFFFFFFFF),
      surface: Color(0xFF000000),
      onSurface: Color(0xFFFFFFFF), // 21:1
      surfaceContainerLowest: Color(0xFF000000),
      surfaceContainerLow: Color(0xFF141414),
      surfaceContainer: Color(0xFF1F1F1F),
      surfaceContainerHigh: Color(0xFF2B2B2B),
      onSurfaceVariant: Color(0xFFFFFFFF),
      outline: Color(0xFFFFFFFF),
      outlineVariant: Color(0xFFFFFFFF),
    );
    return _buildTheme(
      scheme: scheme,
      highContrast: true,
      highlights: const ReaderHighlightColors(
        matchBackground: Color(0xFF00E5FF),
        matchForeground: Color(0xFF000000),
        activeMatchBackground: Color(0xFFFFEA00),
        activeMatchForeground: Color(0xFF000000),
        paragraphBorderColor: Color(0xFFFFFFFF),
      ),
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required bool highContrast,
    required ReaderHighlightColors highlights,
  }) {
    final borderWidth = highContrast ? 2.0 : 1.0;
    final focusWidth = highContrast ? 3.0 : 2.0;

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: scheme.surface,
      extensions: <ThemeExtension<dynamic>>[highlights],
    );

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: scheme.outline, width: borderWidth),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: scheme.primary, width: focusWidth),
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surfaceContainerLow,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(
          bottom: BorderSide(color: scheme.outlineVariant, width: borderWidth),
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLowest,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: scheme.outlineVariant, width: borderWidth),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: borderWidth,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: border,
        enabledBorder: border,
        focusedBorder: focusedBorder,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: highContrast
              ? BorderSide(color: scheme.onSurface, width: 1.5)
              : null,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: BorderSide(color: scheme.outline, width: borderWidth),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
    );
  }
}
