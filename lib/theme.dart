import 'package:flutter/material.dart';

class HuntColors {
  static const bg = Color(0xFF0E0E10);
  static const surface = Color(0xFF18181B);
  static const raised = Color(0xFF222226);
  static const line = Color(0xFF26262A);
  static const text = Color(0xFFF2F2F2);
  static const muted = Color(0xFF8A8D96);
  static const hunter = Color(0xFF5CC8FF);
  static const hunterSoft = Color(0xFF222226);
  static const hider = Color(0xFFF2F2F2);
  static const hiderSoft = Color(0xFF222226);
  static const danger = Color(0xFFFF5A66);
  static const gold = Color(0xFFF2F2F2);
}

ThemeData huntTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  final t = base.textTheme;
  TextStyle? w(TextStyle? x, FontWeight f) => x?.copyWith(fontWeight: f);
  return base.copyWith(
    textTheme: t.copyWith(
      bodyLarge: w(t.bodyLarge, FontWeight.w700),
      bodyMedium: w(t.bodyMedium, FontWeight.w700),
      bodySmall: w(t.bodySmall, FontWeight.w700),
      titleLarge: w(t.titleLarge, FontWeight.w700),
      titleMedium: w(t.titleMedium, FontWeight.w700),
      titleSmall: w(t.titleSmall, FontWeight.w700),
      labelLarge: w(t.labelLarge, FontWeight.w700),
      labelMedium: w(t.labelMedium, FontWeight.w700),
      labelSmall: w(t.labelSmall, FontWeight.w700),
    ),
    scaffoldBackgroundColor: HuntColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: HuntColors.text,
      secondary: HuntColors.hider,
      surface: HuntColors.surface,
      onPrimary: HuntColors.bg,
    ),
    dialogTheme: DialogTheme(
      backgroundColor: const Color(0xFF26262B),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: HuntColors.text),
      contentTextStyle: const TextStyle(fontSize: 15, height: 1.4, color: Color(0xFFC4C6CE)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: HuntColors.hunter,
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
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
      hintStyle: const TextStyle(color: Color(0xFF6E7078)),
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
        backgroundColor: HuntColors.text,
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
