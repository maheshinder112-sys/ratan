import 'package:flutter/material.dart';

class HuntColors {
  static const bg = Color(0xFF0A1020);
  static const surface = Color(0xFF16203A);
  static const raised = Color(0xFF1E2A48);
  static const line = Color(0xFF26324F);
  static const text = Color(0xFFEAF6FF);
  static const muted = Color(0xFF8FA3C8);
  static const hunter = Color(0xFF5CC8FF);
  static const hunterSoft = Color(0xFF0E2A44);
  static const hider = Color(0xFFEAF6FF);
  static const hiderSoft = Color(0xFF1E2A48);
  static const danger = Color(0xFFFF5A66);
  static const gold = Color(0xFF5CC8FF);
}

ThemeData huntTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: HuntColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: HuntColors.hunter,
      secondary: HuntColors.hider,
      surface: HuntColors.surface,
      onPrimary: HuntColors.bg,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: HuntColors.bg,
      elevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: HuntColors.surface,
      labelStyle: const TextStyle(color: HuntColors.muted),
      hintStyle: const TextStyle(color: Color(0xFF6B7FA3)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: HuntColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: HuntColors.line),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: HuntColors.hunter,
        foregroundColor: HuntColors.bg,
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: HuntColors.text,
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: HuntColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

BoxDecoration card({Color? border, Color? color}) => BoxDecoration(
      color: color ?? HuntColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: border ?? HuntColors.line),
    );

String mmss(int ms) {
  if (ms < 0) ms = 0;
  final s = ms ~/ 1000;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}
