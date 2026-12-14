import 'package:flutter_map/flutter_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small on-device settings.
class Prefs {
  static bool mapNight = true;
  static bool useMiles = false;
  static int? birthYear;
  static String? name;
  static bool haveAccount = false;
  static bool locSeen = false;
  static bool demoSeen = false;
  static bool light = false;
  static bool glass = true;

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      mapNight = p.getBool('mapNight') ?? true;
      useMiles = p.getBool('useMiles') ?? false;
      birthYear = p.getInt('birthYear');
      name = p.getString('name');
      haveAccount = p.getBool('haveAccount') ?? false;
      locSeen = p.getBool('locSeen') ?? false;
      demoSeen = p.getBool('onboarded') ?? false;
      light = p.getBool('light') ?? false;
      glass = p.getBool('glass') ?? true;
    } catch (_) {}
  }

  static Future<void> setMapNight(bool v) async {
    mapNight = v;
    (await SharedPreferences.getInstance()).setBool('mapNight', v);
  }

  static Future<void> setBirthYear(int y) async {
    birthYear = y;
    (await SharedPreferences.getInstance()).setInt('birthYear', y);
  }

  static Future<void> setFlag(String key, bool v) async {
    if (key == 'haveAccount') haveAccount = v;
    if (key == 'locSeen') locSeen = v;
    if (key == 'onboarded') demoSeen = v;
    if (key == 'light') light = v;
    if (key == 'glass') glass = v;
    (await SharedPreferences.getInstance()).setBool(key, v);
  }

  static Future<void> setName(String v) async {
    name = v;
    (await SharedPreferences.getInstance()).setString('name', v);
  }

  static Future<void> setMiles(bool v) async {
    useMiles = v;
    (await SharedPreferences.getInstance()).setBool('useMiles', v);
  }
}

TileBuilder? get mapTileBuilder => Prefs.mapNight ? darkModeTileBuilder : null;

/// Distance in metres as text in the chosen unit.
String distText(double m) {
  if (Prefs.useMiles) {
    final ft = m * 3.28084;
    return ft >= 1000 ? '${(m / 1609.34).toStringAsFixed(1)} mi' : '${ft.round()} ft';
  }
  return m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';
}
