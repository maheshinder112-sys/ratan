import 'package:flutter/material.dart';

class HuntColors {
  /// Light or dark look. Set once at start-up (see Prefs.light).
  static bool light = false;
  static Color get bg => light ? const Color(0xFFF3F3F6) : const Color(0xFF0E0E10);
  static Color get surface => light ? const Color(0xFFFFFFFF) : const Color(0xFF18181B);
  static Color get raised => light ? const Color(0xFFE8E8EE) : const Color(0xFF222226);
  static Color get line => light ? const Color(0xFFDCDCE3) : const Color(0xFF26262A);
  static Color get text => light ? const Color(0xFF111114) : const Color(0xFFF2F2F2);
  static Color get muted => light ? const Color(0xFF6A6D77) : const Color(0xFF8A8D96);
  static Color get hunter => light ? const Color(0xFF0A7FD0) : const Color(0xFF5CC8FF);
  static Color get hunterSoft => raised;
  static Color get hider => text;
  static Color get hiderSoft => raised;
  static Color get danger => light ? const Color(0xFFE0313F) : const Color(0xFFFF5A66);
  static Color get gold => text;
  /// Text/icon colour on top of the accent colour.
  static Color get onHunter => light ? Colors.white : const Color(0xFF04121B);
}

ThemeData huntTheme() {
  final base = HuntColors.light ? ThemeData.light(useMaterial3: true) : ThemeData.dark(useMaterial3: true);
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
    colorScheme: (HuntColors.light ? const ColorScheme.light() : const ColorScheme.dark()).copyWith(
      primary: HuntColors.text,
      secondary: HuntColors.hider,
      surface: HuntColors.surface,
      onPrimary: HuntColors.bg,
      onSurface: HuntColors.text,
    ),
    dividerColor: HuntColors.line,
    dialogTheme: DialogTheme(
      backgroundColor: HuntColors.light ? Colors.white : const Color(0xFF26262B),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: HuntColors.text),
      contentTextStyle: TextStyle(fontSize: 15, height: 1.4, color: HuntColors.light ? const Color(0xFF44464F) : const Color(0xFFC4C6CE)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: HuntColors.hunter,
        textStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: HuntColors.bg,
      foregroundColor: HuntColors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: HuntColors.surface,
      labelStyle: TextStyle(color: HuntColors.muted),
      hintStyle: TextStyle(color: HuntColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: HuntColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: HuntColors.line),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: HuntColors.text,
        foregroundColor: HuntColors.bg,
        minimumSize: const Size.fromHeight(52),
        textStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: HuntColors.text,
        minimumSize: const Size.fromHeight(48),
        side: BorderSide(color: HuntColors.line),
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

/// Fixed dark palette for screens that always sit on a night map (demo,
/// How it works), so they stay readable in light mode too.
class DarkColors {
  static const bg = Color(0xFF0E0E10);
  static const surface = Color(0xFF18181B);
  static const raised = Color(0xFF222226);
  static const line = Color(0xFF26262A);
  static const text = Color(0xFFF2F2F2);
  static const muted = Color(0xFF8A8D96);
  static const hunter = Color(0xFF5CC8FF);
  static const hunterSoft = raised;
  static const hider = text;
  static const hiderSoft = raised;
  static const danger = Color(0xFFFF5A66);
  static const gold = text;
}

/// The dark theme, whatever the app look is set to.
ThemeData darkHuntTheme() {
  final was = HuntColors.light;
  HuntColors.light = false;
  final t = huntTheme();
  HuntColors.light = was;
  return t;
}
