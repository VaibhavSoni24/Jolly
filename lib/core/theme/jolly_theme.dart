import 'package:flutter/material.dart';

/// Spotify-inspired obsidian dark theme with vibrant Jolly Lime accents.
class JollyTheme {
  JollyTheme._();

  static const Color background = Color(0xFF0B0D0C);
  static const Color surface = Color(0xFF141816);
  static const Color surfaceElevated = Color(0xFF1B211E);
  static const Color border = Color(0xFF232A26);

  static const Color lime = Color(0xFFA3E635);
  static const Color limeBright = Color(0xFFB7F34A);
  static const Color limeSoft = Color(0x26A3E635); // ~15% opacity

  static const Color textPrimary = Color(0xFFF4F7F5);
  static const Color textSecondary = Color(0xFF8E9B93);
  static const Color textMuted = Color(0xFF5C6760);
  static const Color error = Color(0xFFF87171);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.dark(
        primary: lime,
        onPrimary: background,
        secondary: limeBright,
        onSecondary: background,
        surface: surface,
        onSurface: textPrimary,
        error: error,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: const TextStyle(color: textMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: lime, width: 1.5),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: lime,
        inactiveTrackColor: border,
        thumbColor: textPrimary,
        overlayColor: limeSoft,
        trackHeight: 3.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: lime,
        unselectedItemColor: textSecondary,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: textPrimary,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          color: textPrimary,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        titleMedium: TextStyle(
          color: textPrimary,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        bodyMedium: TextStyle(color: textSecondary),
        bodySmall: TextStyle(color: textMuted),
      ),
    );
  }
}
