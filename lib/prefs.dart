import 'package:flutter_map/flutter_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small on-device settings.
class Prefs {
  static bool mapNight = true;
  static bool useMiles = false;
  static int? birthYear;

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      mapNight = p.getBool('mapNight') ?? true;
      useMiles = p.getBool('useMiles') ?? false;
      birthYear = p.getInt('birthYear');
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
