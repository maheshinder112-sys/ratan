import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Walking route between two points, using the free OSRM foot router on
/// OpenStreetMap data. Falls back to a straight line if the router is down.
class WalkRoute {
  final List<LatLng> points;
  final double metres;
  final double seconds;
  final bool straight;
  const WalkRoute(this.points, this.metres, this.seconds, {this.straight = false});

  static Future<WalkRoute> find(LatLng from, LatLng to) async {
    try {
      final url = Uri.parse('https://routing.openstreetmap.de/routed-foot/route/v1/foot/'
          '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
          '?overview=full&geometries=geojson');
      final r = await http.get(url, headers: {'User-Agent': 'HUNT-app'}).timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) {
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        final route = (j['routes'] as List).first as Map<String, dynamic>;
        final coords = (route['geometry']['coordinates'] as List)
            .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
            .toList();
        final m = (route['distance'] as num).toDouble();
        return WalkRoute([from, ...coords, to], m, m / 1.35);
      }
    } catch (_) {}
    final m = const Distance().as(LengthUnit.Meter, from, to);
    return WalkRoute([from, to], m, m / 1.35, straight: true);
  }
}
