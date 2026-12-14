import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../seasons.dart';

/// Switches the home-screen icon to the current festival's wolf.
/// Called when the app goes to the background, so it never interrupts play.
class AppIcon {
  static const _c = MethodChannel('hunt/icon');

  static Future<bool> get enabled async =>
      (await SharedPreferences.getInstance()).getBool('festivalIcon') ?? true;

  static Future<void> setEnabled(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('festivalIcon', v);
    await p.remove('appIcon'); // switch on the next trip to the background

  }

  static Future<void> sync({bool force = false}) async {
    try {
      final p = await SharedPreferences.getInstance();
      final want = (p.getBool('festivalIcon') ?? true) ? currentSeason.id : 'Default';
      if (!force && p.getString('appIcon') == want) return;
      final ok = await _c.invokeMethod<bool>('set', {'name': want});
      if (ok == true) await p.setString('appIcon', want);
    } catch (_) {}
  }
}
