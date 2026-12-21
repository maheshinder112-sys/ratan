import 'package:flutter_map/flutter_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small on-device settings.
class Prefs {
  static bool mapNight = true;
  static String mapStyle = 'night'; // standard | night | satellite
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
      mapStyle = p.getString('mapStyle') ?? (mapNight ? 'night' : 'standard');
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

  static Future<void> setMapNight(bool v) => setMapStyle(v ? 'night' : 'standard');

  static Future<void> setMapStyle(String v) async {
    mapStyle = v;
    mapNight = v != 'standard';
    final p = await SharedPreferences.getInstance();
    p.setString('mapStyle', v);
    p.setBool('mapNight', mapNight);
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

TileBuilder? get mapTileBuilder => Prefs.mapStyle == 'night' ? darkModeTileBuilder : null;

/// Map tiles in the player's chosen style (Standard, Night or Satellite).
TileLayer mapTiles([String? style]) {
  final s = style ?? Prefs.mapStyle;
  if (s == 'satellite') {
    return TileLayer(
      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
      userAgentPackageName: 'com.learnandearn.hunt',
      maxNativeZoom: 18,
    );
  }
  return TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'com.learnandearn.hunt',
    tileBuilder: s == 'night' ? darkModeTileBuilder : null,
  );
}

const mapStyles = [
  ('standard', 'Standard', 'Clear streets, easy to read.'),
  ('night', 'Night', 'The dark map, day or night.'),
  ('satellite', 'Satellite', 'Real rooftops, trees and walls.'),
];

/// Distance in metres as text in the chosen unit.
String distText(double m) {
  if (Prefs.useMiles) {
    final ft = m * 3.28084;
    return ft >= 1000 ? '${(m / 1609.34).toStringAsFixed(1)} mi' : '${ft.round()} ft';
  }
  return m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';
}
