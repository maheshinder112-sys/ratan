import 'package:flutter/material.dart';

class HuntColors {
  static const bg = Color(0xFF070915);
  static const surface = Color(0xFF0F1220);
  static const raised = Color(0xFF1A1E2E);
  static const line = Color(0xFF242A3C);
  static const text = Color(0xFFF2F4F8);
  static const muted = Color(0xFFA3A9B8);
  static const hunter = Color(0xFFE6E9F0);
  static const hunterSoft = Color(0xFF23283A);
  static const hider = Color(0xFF9DAAC4);
  static const hiderSoft = Color(0xFF1E2538);
  static const danger = Color(0xFFFF9A9A);
  static const gold = Color(0xFFE6E9F0);
}

ThemeData huntTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: HuntColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: HuntColors.hunter,
      secondary: HuntColors.hider,
      surface: HuntColors.surface,
      onPrimary: Color(0xFF070915),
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
      hintStyle: const TextStyle(color: Color(0xFF7E8597)),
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
        foregroundColor: const Color(0xFF070915),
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
