import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';

/// City War zones = neighbourhoods enclosed by big roads and railway lines.
///
/// The app downloads the main roads around the player (OpenStreetMap), finds
/// every area the roads close off, and joins small areas into their biggest
/// neighbour until each zone is a proper neighbourhood (about 2 km² or more).
/// Every zone gets a stable id from its centre, so ownership keeps working.
class Zone {
  final String id;
  final List<List<LatLng>> parts; // filled pieces that make the zone
  final double km2;
  final LatLng center;
  Zone(this.id, this.parts, this.km2, this.center);

  bool contains(LatLng p) {
    for (final poly in parts) {
      var inside = false;
      for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
        final a = poly[i], b = poly[j];
        if ((a.latitude > p.latitude) != (b.latitude > p.latitude) &&
            p.longitude <
                (b.longitude - a.longitude) * (p.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude) {
          inside = !inside;
        }
      }
      if (inside) return true;
    }
    return false;
  }
}

class CityZones {
  final List<Zone> zones;
  final List<List<LatLng>> borders; // lines between zones
  final bool streets; // false = road data missing, plain squares instead
  final double s, w, n, e; // area covered
  CityZones(this.zones, this.borders, this.streets, this.s, this.w, this.n, this.e);

  Zone? at(LatLng p) {
    for (final z in zones) {
      if (z.contains(p)) return z;
    }
    return null;
  }

  /// 1 km grid cells covering this area (games store the cell they were in).
  List<String> cells() => [
        for (var r = (s * 100).floor(); r <= (n * 100).floor(); r++)
          for (var c = (w * 100).floor(); c <= (e * 100).floor(); c++) 'c_${r}_$c'
      ];

  static final _cache = <String, CityZones>{};

  /// Zones in a ~11 km box around [me]. Cached per area for the app session.
  static Future<CityZones> around(LatLng me) async {
    final la = (me.latitude * 50).round() / 50, ln = (me.longitude * 50).round() / 50; // 2 km steps
    final key = '${la}_$ln';
    final hit = _cache[key];
    if (hit != null) return hit;
    final s = la - 0.05, n = la + 0.05, w = ln - 0.06, e = ln + 0.06;
    CityZones? out;
    // 1. Saved on the phone from an earlier visit: instant.
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('zones_v2_$key');
      if (saved != null) {
        final z = _fromRaw(jsonDecode(saved) as Map<String, dynamic>, s, w, n, e);
        if (z.zones.isNotEmpty) out = z;
      }
    } catch (_) {}
    // 2. Ready-made zone tiles (built from OpenStreetMap, hosted on GitHub).
    if (out == null) {
      final r = await _tiles(s, w, n, e);
      if (r != null) {
        final z = _fromRaw(r, s, w, n, e);
        if (z.zones.isNotEmpty) {
          out = z;
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('zones_v2_$key', jsonEncode(r));
          } catch (_) {}
        }
      }
    }
    // 3. No tiles for this area: download the roads and work them out here.
    if (out == null) {
      final body = await _fetch(s, w, n, e);
      if (body != null) {
        try {
          final r = await compute(buildZones, body);
          final z = _fromRaw(r, s, w, n, e);
          if (z.zones.isNotEmpty) {
            out = z;
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('zones_v2_$key', jsonEncode(r));
            } catch (_) {}
          }
        } catch (_) {}
      }
    }
    out ??= squares(s, w, n, e);
    if (out.streets) _cache[key] = out;
    return out;
  }

  /// Fallback: plain 1 km squares (ids c_<row>_<col>).
  static CityZones squares(double s, double w, double n, double e) {
    final zones = <Zone>[];
    final borders = <List<LatLng>>[];
    for (var r = (s * 100).floor(); r <= (n * 100).floor(); r++) {
      for (var c = (w * 100).floor(); c <= (e * 100).floor(); c++) {
        final poly = [
          LatLng(r / 100, c / 100),
          LatLng(r / 100, (c + 1) / 100),
          LatLng((r + 1) / 100, (c + 1) / 100),
          LatLng((r + 1) / 100, c / 100),
        ];
        zones.add(Zone('c_${r}_$c', [poly], 1.1, LatLng((r + 0.5) / 100, (c + 0.5) / 100)));
        borders.add([...poly, poly.first]);
      }
    }
    return CityZones(zones, borders, false, s, w, n, e);
  }

  static CityZones _fromRaw(Map<String, dynamic> r, double s, double w, double n, double e) {
    List<LatLng> pts(List f) => [
          for (var i = 0; i + 1 < f.length; i += 2) LatLng((f[i] as num).toDouble(), (f[i + 1] as num).toDouble())
        ];
    final zones = <Zone>[
      for (final z in (r['zones'] as List).cast<Map>())
        Zone(
          z['id'] as String,
          [for (final p in z['parts'] as List) pts(p as List)],
          (z['km2'] as num).toDouble(),
          LatLng((z['c'][0] as num).toDouble(), (z['c'][1] as num).toDouble()),
        ),
    ];
    final borders = <List<LatLng>>[for (final b in r['borders'] as List) pts(b as List)];
    return CityZones(zones, borders, true, s, w, n, e);
  }

  static const _tileUrl = 'https://raw.githubusercontent.com/maheshinder112-sys/ratan/zones-data/tiles';

  static Future<Map<String, dynamic>?> _tiles(double s, double w, double n, double e) async {
    final keys = [
      for (var a = (s * 10).floor(); a <= (n * 10).floor(); a++)
        for (var b = (w * 10).floor(); b <= (e * 10).floor(); b++) '${a}_$b'
    ];
    final res = await Future.wait(keys.map((k) async {
      try {
        final r = await http.get(Uri.parse('$_tileUrl/$k.json')).timeout(Duration(seconds: 15));
        return r.statusCode == 200 ? jsonDecode(r.body) as Map<String, dynamic> : null;
      } catch (_) {
        return null;
      }
    }));
    final zones = [], borders = [];
    var any = false;
    for (final t in res) {
      if (t == null) continue;
      any = true;
      zones.addAll(t['zones'] as List);
      borders.addAll(t['borders'] as List);
    }
    return any ? {'zones': zones, 'borders': borders} : null;
  }

  static Future<String?> _fetch(double s, double w, double n, double e) async {
    final q = '[out:json][timeout:25];('
        'way["highway"~"^(motorway|trunk|primary|secondary|tertiary)\$"]($s,$w,$n,$e);'
        'way["railway"="rail"]($s,$w,$n,$e););'
        'out skel geom;';
    for (final host in [
      'https://overpass-api.de/api/interpreter',
      'https://overpass.kumi.systems/api/interpreter',
      'https://overpass.private.coffee/api/interpreter',
    ]) {
      try {
        final r = await http
            .post(Uri.parse(host),
                headers: {'User-Agent': 'HUNT-game/1.0 (com.learnandearn.hunt)', 'Accept': 'application/json'},
                body: {'data': q})
            .timeout(Duration(seconds: 15));
        if (r.statusCode == 200 && r.body.contains('"elements"')) return r.body;
      } catch (_) {}
    }
    return null;
  }
}

// ---------------------------------------------------------------- BUILDER
// Runs in a background isolate on plain numbers.

const _kmLat = 111.32;
const _minKm2 = 2.0;

Map<String, dynamic> buildZones(String body) {
  final j = jsonDecode(body) as Map<String, dynamic>;
  final pos = <int, List<double>>{}; // node → [lat, lng]
  final adj = <int, Set<int>>{};
  for (final el in (j['elements'] as List? ?? []).whereType<Map>()) {
    final ids = ((el['nodes'] as List?) ?? []).map((v) => (v as num).toInt()).toList();
    final geo = ((el['geometry'] as List?) ?? []).whereType<Map>().toList();
    if (ids.length != geo.length || ids.length < 2) continue;
    for (var i = 0; i < ids.length; i++) {
      pos[ids[i]] = [(geo[i]['lat'] as num).toDouble(), (geo[i]['lon'] as num).toDouble()];
      if (i > 0 && ids[i] != ids[i - 1]) {
        adj.putIfAbsent(ids[i], () => {}).add(ids[i - 1]);
        adj.putIfAbsent(ids[i - 1], () => {}).add(ids[i]);
      }
    }
  }
  if (pos.isEmpty) return {'zones': [], 'borders': []};
  final lat0 = pos.values.first[0];
  final kx = _kmLat * math.cos(lat0 * math.pi / 180);
  double x(int n) => pos[n]![1] * kx;
  double y(int n) => pos[n]![0] * _kmLat;
  double dist(int a, int b) {
    final dx = x(a) - x(b), dy = y(a) - y(b);
    return math.sqrt(dx * dx + dy * dy);
  }

  // Join road ends that stop just short of another road (within 25 m).
  final buckets = <String, List<int>>{};
  String bk(int n, [int dx = 0, int dy = 0]) => '${(y(n) * 5).floor() + dy}_${(x(n) * 5).floor() + dx}';
  for (final n in adj.keys) {
    buckets.putIfAbsent(bk(n), () => []).add(n);
  }
  for (final n in adj.keys.where((n) => adj[n]!.length == 1).toList()) {
    int? best;
    var bd = 0.025;
    for (var dx = -1; dx <= 1; dx++) {
      for (var dy = -1; dy <= 1; dy++) {
        for (final m in buckets[bk(n, dx, dy)] ?? const <int>[]) {
          if (m == n || adj[n]!.contains(m)) continue;
          final d = dist(n, m);
          if (d < bd) {
            bd = d;
            best = m;
          }
        }
      }
    }
    if (best != null) {
      adj[n]!.add(best);
      adj[best]!.add(n);
    }
  }

  void prune() {
    var changed = true;
    while (changed) {
      changed = false;
      for (final n in adj.keys.where((n) => adj[n]!.length <= 1).toList()) {
        for (final m in adj[n]!) {
          adj[m]?.remove(n);
        }
        adj.remove(n);
        changed = true;
      }
    }
  }

  // Drop roads that don't close off any area (bridges in the graph).
  prune();
  while (true) {
    final disc = <int, int>{}, low = <int, int>{};
    final br = <List<int>>[];
    var t = 0;
    for (final s in adj.keys) {
      if (disc.containsKey(s)) continue;
      disc[s] = low[s] = t++;
      final stack = <(int, int?, List<int>, int)>[(s, null, adj[s]!.toList(), 0)];
      while (stack.isNotEmpty) {
        var (v, p, ns, i) = stack.last;
        var pushed = false;
        while (i < ns.length) {
          final w = ns[i++];
          if (w == p) continue;
          if (disc.containsKey(w)) {
            low[v] = math.min(low[v]!, disc[w]!);
          } else {
            disc[w] = low[w] = t++;
            stack[stack.length - 1] = (v, p, ns, i);
            stack.add((w, v, adj[w]!.toList(), 0));
            pushed = true;
            break;
          }
        }
        if (!pushed) {
          stack.removeLast();
          if (p != null) {
            low[p] = math.min(low[p]!, low[v]!);
            if (low[v]! > disc[p]!) br.add([p, v]);
          }
        }
      }
    }
    if (br.isEmpty) break;
    for (final e in br) {
      adj[e[0]]?.remove(e[1]);
      adj[e[1]]?.remove(e[0]);
    }
    prune();
  }
  if (adj.isEmpty) return {'zones': [], 'borders': []};

  // Every closed-off area (face) of the road map.
  final order = <int, List<int>>{};
  final idx = <int, Map<int, int>>{};
  for (final v in adj.keys) {
    double ang(int a) => math.atan2(y(a) - y(v), x(a) - x(v));
    final o = adj[v]!.toList()..sort((a, b) => ang(a).compareTo(ang(b)));
    order[v] = o;
    idx[v] = {for (var i = 0; i < o.length; i++) o[i]: i};
  }
  final fof = <int, Map<int, int>>{}; // a → b → face
  final faces = <List<int>>[];
  for (final u in adj.keys) {
    for (final v in adj[u]!) {
      if (fof[u]?.containsKey(v) == true) continue;
      final fid = faces.length;
      final f = <int>[];
      var a = u, b = v;
      for (var guard = 0; guard < 400000; guard++) {
        fof.putIfAbsent(a, () => {})[b] = fid;
        f.add(a);
        final o = order[b]!;
        final c = o[(idx[b]![a]! - 1) % o.length];
        a = b;
        b = c;
        if (a == u && b == v) break;
      }
      faces.add(f);
    }
  }
  final area = <double>[];
  for (final f in faces) {
    var s = 0.0;
    for (var i = 0; i < f.length; i++) {
      final p = f[i], q = f[(i + 1) % f.length];
      s += x(p) * y(q) - x(q) * y(p);
    }
    area.add(s / 2);
  }
  final inner = <int>{for (var i = 0; i < faces.length; i++) if (area[i] > 0) i};

  // Shared border length between neighbouring areas.
  final nb = <int, Map<int, double>>{};
  fof.forEach((a, m) => m.forEach((b, f) {
        final g = fof[b]?[a];
        if (g != null && f != g && inner.contains(f) && inner.contains(g)) {
          final row = nb.putIfAbsent(f, () => {});
          row[g] = (row[g] ?? 0) + dist(a, b);
        }
      }));

  // Join small areas into the neighbour they share the longest border with.
  final parent = <int, int>{for (final i in inner) i: i};
  int find(int v) {
    while (parent[v] != v) {
      parent[v] = parent[parent[v]!]!;
      v = parent[v]!;
    }
    return v;
  }

  final members = <int, List<int>>{for (final i in inner) i: [i]};
  final garea = <int, double>{for (final i in inner) i: area[i]};
  final stuck = <int>{};
  while (true) {
    var g = -1;
    var ga = double.infinity;
    for (final e in garea.entries) {
      if (e.value < _minKm2 && e.value < ga && !stuck.contains(e.key)) {
        g = e.key;
        ga = e.value;
      }
    }
    if (g < 0) break;
    final acc = <int, double>{};
    for (final f in members[g]!) {
      nb[f]?.forEach((f2, len) {
        final r = find(f2);
        if (r != g) acc[r] = (acc[r] ?? 0) + len;
      });
    }
    if (acc.isEmpty) {
      stuck.add(g);
      continue;
    }
    final best = acc.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    parent[g] = best;
    members[best]!.addAll(members.remove(g)!);
    garea[best] = garea[best]! + garea.remove(g)!;
  }

  List<double> flat(List<int> f) => [for (final n in f) ...pos[n]!];
  final zones = <Map<String, dynamic>>[];
  final keep = <int>{};
  garea.forEach((g, a) {
    if (a < 0.3) return; // lonely scraps
    keep.add(g);
    final big = members[g]!.reduce((p, q) => area[q] > area[p] ? q : p);
    var cx = 0.0, cy = 0.0, s = 0.0;
    final f = faces[big];
    for (var i = 0; i < f.length; i++) {
      final p = f[i], q = f[(i + 1) % f.length];
      final cr = x(p) * y(q) - x(q) * y(p);
      s += cr;
      cx += (x(p) + x(q)) * cr;
      cy += (y(p) + y(q)) * cr;
    }
    final lat = cy / (3 * s) / _kmLat, lng = cx / (3 * s) / kx;
    zones.add({
      'id': 'z_${(lat * 500).round()}_${(lng * 500).round()}',
      'km2': a,
      'c': [lat, lng],
      'parts': [for (final m in members[g]!) flat(faces[m])],
    });
  });

  // Lines between different zones, chained into long strokes.
  int zoneOf(int f) {
    if (!inner.contains(f)) return -1;
    final r = find(f);
    return keep.contains(r) ? r : -1;
  }

  final bAdj = <int, Set<int>>{};
  fof.forEach((a, m) => m.forEach((b, f) {
        if (a > b) return;
        final g = fof[b]?[a];
        if (g == null) return;
        if (zoneOf(f) != zoneOf(g)) {
          bAdj.putIfAbsent(a, () => {}).add(b);
          bAdj.putIfAbsent(b, () => {}).add(a);
        }
      }));
  final used = <String>{};
  final borders = <List<double>>[];
  String ek(int a, int b) => a < b ? '$a-$b' : '$b-$a';
  void walk(int start, int next) {
    final line = <int>[start];
    var b = next;
    var a = start;
    while (true) {
      used.add(ek(a, b));
      line.add(b);
      if (bAdj[b]!.length != 2) break;
      final ns = bAdj[b]!.where((n) => !used.contains(ek(b, n))).toList();
      if (ns.isEmpty) break;
      a = b;
      b = ns.first;
    }
    borders.add(flat(line));
  }

  for (final a in bAdj.keys) {
    if (bAdj[a]!.length == 2) continue;
    for (final b in bAdj[a]!) {
      if (!used.contains(ek(a, b))) walk(a, b);
    }
  }
  for (final a in bAdj.keys) {
    for (final b in bAdj[a]!) {
      if (!used.contains(ek(a, b))) walk(a, b);
    }
  }
  return {'zones': zones, 'borders': borders};
}
