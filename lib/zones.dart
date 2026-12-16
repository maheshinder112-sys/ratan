import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' show LatLng;

/// City War zone shapes that follow real streets.
///
/// Zones are still the ~1 km squares used for ownership (0.01°), but each
/// corner is moved onto a nearby main-road crossing and each side follows the
/// road between two corners when they share one. Without road data the sides
/// get a soft, hand-drawn wobble. Neighbouring zones share every corner and
/// side, so the map stays a clean puzzle with no gaps.
class ZoneGeo {
  final Map<(int, int), LatLng> _verts = {};
  final Map<(int, int, int, int), List<LatLng>> _edges = {};
  final Map<(int, int), (int, int)> _vertNode = {}; // corner → (way, index)
  final Set<String> _used = {}; // crossings already taken by a corner
  final List<_Way> _ways;
  ZoneGeo._(this._ways);

  static final _cache = <String, ZoneGeo>{};

  /// Shape data for rows × cols. Uses cached road data when it has it.
  static Future<ZoneGeo> load(List<int> rows, List<int> cols) async {
    final key = '${rows.first}_${rows.last}_${cols.first}_${cols.last}';
    final hit = _cache[key];
    if (hit != null) return hit;
    final ways = await _fetchRoads(
      (rows.first - 0.3) / 100,
      (cols.first - 0.3) / 100,
      (rows.last + 1.3) / 100,
      (cols.last + 1.3) / 100,
    );
    final g = ZoneGeo._(ways);
    if (ways.isNotEmpty) _cache[key] = g;
    return g;
  }

  /// Wobbly shapes only (no network), shown while roads load.
  static ZoneGeo plain() => ZoneGeo._(const []);

  // ------------------------------------------------------------ geometry

  static double _hash(int a, int b, int salt) {
    var h = a * 374761393 + b * 668265263 + salt * 2147483647;
    h = (h ^ (h >> 13)) * 1274126177;
    h = h ^ (h >> 16);
    return ((h & 0xffff) / 0xffff) * 2 - 1; // -1..1
  }

  LatLng vertex(int r, int c) => _verts.putIfAbsent((r, c), () {
        final base = LatLng(r / 100, c / 100);
        final snap = _snap(base);
        if (snap != null) {
          _vertNode[(r, c)] = (snap.$2, snap.$3);
          return snap.$1;
        }
        return LatLng(base.latitude + _hash(r, c, 1) * 0.0014, base.longitude + _hash(r, c, 2) * 0.0014);
      });

  /// Nearest road crossing (or road point) to a grid corner.
  (LatLng, int, int)? _snap(LatLng p) {
    (LatLng, int, int)? best;
    var bestD = double.infinity;
    for (var w = 0; w < _ways.length; w++) {
      final way = _ways[w];
      for (var i = 0; i < way.pts.length; i++) {
        final q = way.pts[i];
        final d = _d2(p, q);
        final limit = way.cross[i] ? 0.0034 : 0.0018;
        final score = way.cross[i] ? d * 0.45 : d; // prefer crossings
        if (d < limit * limit && score < bestD && !_used.contains(_k(q))) {
          bestD = score;
          best = (q, w, i);
        }
      }
    }
    if (best != null) _used.add(_k(best.$1));
    return best;
  }

  static String _k(LatLng q) => '${(q.latitude * 1e5).round()}_${(q.longitude * 1e5).round()}';

  static double _d2(LatLng a, LatLng b) {
    final dy = a.latitude - b.latitude, dx = (a.longitude - b.longitude) * 0.86;
    return dx * dx + dy * dy;
  }

  /// Points of the side from corner a to corner b (a and b included).
  List<LatLng> edge((int, int) a, (int, int) b) {
    final flip = a.$1 > b.$1 || (a.$1 == b.$1 && a.$2 > b.$2);
    final k = flip ? (b.$1, b.$2, a.$1, a.$2) : (a.$1, a.$2, b.$1, b.$2);
    final pts = _edges.putIfAbsent(k, () => _buildEdge((k.$1, k.$2), (k.$3, k.$4)));
    return flip ? pts.reversed.toList() : pts;
  }

  List<LatLng> _buildEdge((int, int) a, (int, int) b) {
    final pa = vertex(a.$1, a.$2), pb = vertex(b.$1, b.$2);
    final na = _vertNode[a], nb = _vertNode[b];
    final straight = math.sqrt(_d2(pa, pb));
    // Both corners on the same road: follow it.
    if (na != null && nb != null) {
      final path = _alongWay(na, nb) ?? _alongShared(pa, pb);
      if (path != null && _length(path) < straight * 1.8) return path;
    }
    // Otherwise a gentle hand-drawn curve.
    final key = a.$1 * 7 + a.$2 * 13 + b.$1 * 17 + b.$2 * 19;
    final nx = -(pb.latitude - pa.latitude), ny = (pb.longitude - pa.longitude);
    final out = <LatLng>[pa];
    for (var i = 1; i <= 5; i++) {
      final t = i / 6;
      final w = math.sin(t * math.pi) * (0.18 * _hash(key, i, 3) + 0.09 * math.sin(t * math.pi * 3 + key));
      out.add(LatLng(
        pa.latitude + (pb.latitude - pa.latitude) * t + ny * w * 0.35,
        pa.longitude + (pb.longitude - pa.longitude) * t + nx * w * 0.35,
      ));
    }
    out.add(pb);
    return out;
  }

  List<LatLng>? _alongWay((int, int) na, (int, int) nb) {
    if (na.$1 != nb.$1) return null;
    final pts = _ways[na.$1].pts;
    final i = na.$2, j = nb.$2;
    if (i == j) return null;
    return i < j ? pts.sublist(i, j + 1) : pts.sublist(j, i + 1).reversed.toList();
  }

  /// Corners on different ways that still meet one road at both ends.
  List<LatLng>? _alongShared(LatLng pa, LatLng pb) {
    for (final w in _ways) {
      int? ia, ib;
      for (var i = 0; i < w.pts.length; i++) {
        if (ia == null && _d2(w.pts[i], pa) < 1e-12) ia = i;
        if (ib == null && _d2(w.pts[i], pb) < 1e-12) ib = i;
      }
      if (ia != null && ib != null && ia != ib) {
        return ia < ib ? w.pts.sublist(ia, ib + 1) : w.pts.sublist(ib, ia + 1).reversed.toList();
      }
    }
    return null;
  }

  static double _length(List<LatLng> p) {
    var s = 0.0;
    for (var i = 1; i < p.length; i++) {
      s += math.sqrt(_d2(p[i - 1], p[i]));
    }
    return s;
  }

  /// Outline of zone (r, c), corners clockwise from bottom-left.
  List<LatLng> polygon(int r, int c) {
    final out = <LatLng>[];
    void add(List<LatLng> e) => out.addAll(out.isEmpty ? e : e.skip(1));
    add(edge((r, c), (r, c + 1)));
    add(edge((r, c + 1), (r + 1, c + 1)));
    add(edge((r + 1, c + 1), (r + 1, c)));
    add(edge((r + 1, c), (r, c)));
    if (out.length > 1) out.removeLast();
    return out;
  }

  /// Middle of the zone outline, for the owner's pin.
  LatLng center(int r, int c) {
    final a = vertex(r, c), b = vertex(r, c + 1), d = vertex(r + 1, c + 1), e = vertex(r + 1, c);
    return LatLng((a.latitude + b.latitude + d.latitude + e.latitude) / 4,
        (a.longitude + b.longitude + d.longitude + e.longitude) / 4);
  }

  // ------------------------------------------------------------ roads

  static Future<List<_Way>> _fetchRoads(double s, double w, double n, double e) async {
    final q = '[out:json][timeout:20];'
        'way["highway"~"^(trunk|primary|secondary|tertiary)\$"]($s,$w,$n,$e);'
        'out geom;';
    for (final host in ['https://overpass-api.de/api/interpreter', 'https://overpass.kumi.systems/api/interpreter', 'https://overpass.private.coffee/api/interpreter']) {
      try {
        final r = await http.post(Uri.parse(host), headers: {
          'User-Agent': 'HUNT-game/1.0 (com.learnandearn.hunt)',
          'Accept': 'application/json',
        }, body: {'data': q}).timeout(Duration(seconds: 25));
        if (r.statusCode != 200) continue;
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        final els = (j['elements'] as List? ?? []).whereType<Map>();
        final raw = <(List<int>, List<LatLng>)>[];
        final seen = <int, int>{};
        for (final el in els) {
          final ids = ((el['nodes'] as List?) ?? []).map((x) => (x as num).toInt()).toList();
          final geo = ((el['geometry'] as List?) ?? [])
              .whereType<Map>()
              .map((g) => LatLng((g['lat'] as num).toDouble(), (g['lon'] as num).toDouble()))
              .toList();
          if (ids.length != geo.length || geo.length < 2) continue;
          raw.add((ids, geo));
          for (final id in ids) {
            seen[id] = (seen[id] ?? 0) + 1;
          }
        }
        return [
          for (final (ids, geo) in raw) _Way(geo, [for (final id in ids) (seen[id] ?? 0) > 1])
        ];
      } catch (_) {}
    }
    return [];
  }
}

class _Way {
  final List<LatLng> pts;
  final List<bool> cross; // true where another main road meets this one
  _Way(this.pts, this.cross);
}
