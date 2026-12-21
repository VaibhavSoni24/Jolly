import 'package:flutter/material.dart';

class JollyColors {
  static const Color bg = Color(0xFF0B0D0C);
  static const Color surface = Color(0xFF141816);
  static const Color surfaceElevated = Color(0xFF1B211E);
  static const Color border = Color(0xFF232A26);
  static const Color lime = Color(0xFFA3E635);
  static const Color textPrimary = Color(0xFFF4F7F5);
  static const Color textSecondary = Color(0xFF8E9B93);
  static const Color textMuted = Color(0xFF5C6760);
  static const Color danger = Color(0xFFEF4444);
}

class JollyTheme {
  static ThemeData get dark {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: JollyColors.bg,
      colorScheme: const ColorScheme.dark(
        surface: JollyColors.surface,
        primary: JollyColors.lime,
        onPrimary: JollyColors.bg,
        onSurface: JollyColors.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: JollyColors.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: JollyColors.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: JollyColors.textPrimary),
      ),
      dividerColor: JollyColors.border,
      useMaterial3: true,
    );
  }
}

String formatDuration(int durationMs) {
  if (durationMs <= 0) return '0:00';
  final d = Duration(milliseconds: durationMs);
  final hours = d.inHours;
  final mins = d.inMinutes.remainder(60);
  final secs = d.inSeconds.remainder(60);
  if (hours > 0) {
    return '$hours:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
  return '$mins:${secs.toString().padLeft(2, '0')}';
}

String formatHumanDuration(int durationMs) {
  final d = Duration(milliseconds: durationMs);
  final hours = d.inHours;
  final mins = d.inMinutes.remainder(60);
  final secs = d.inSeconds.remainder(60);
  if (hours > 0) {
    return '$hours hr $mins min';
  }
  if (mins > 0) {
    return '$mins min $secs sec';
  }
  return '$secs sec';
}
