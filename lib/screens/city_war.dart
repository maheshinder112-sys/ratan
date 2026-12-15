import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// City War on Home: the 3x3 squares (~1 km each) around you. Whoever has
/// won the most games in a square owns it.
class CityWarCard extends StatefulWidget {
  const CityWarCard({super.key});
  @override
  State<CityWarCard> createState() => _CityWarCardState();
}

class _Owner {
  final String uid, name, photo;
  final int wins;
  _Owner(this.uid, this.name, this.photo, this.wins);
}

class _CityWarCardState extends State<CityWarCard> {
  LatLng? me;
  bool loading = true;
  final owners = <String, _Owner>{};
  final players = <String, int>{}; // uid → squares owned (nearby)
  final names = <String, String>{};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    final p = LocationService.instance.last ?? await LocationService.instance.current();
    if (p == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    me = LatLng(p.latitude, p.longitude);
    final base = (lat: (p.latitude * 100).floor(), lng: (p.longitude * 100).floor());
    final ids = [
      for (final dy in rows)
        for (var dx = -3; dx <= 3; dx++) 'c_${base.lat + dy}_${base.lng + dx}'
    ];
    owners.clear();
    players.clear();
    try {
      final q = await FirebaseFirestore.instance.collection('games').where('cell', whereIn: ids).limit(300).get();
      final wins = <String, Map<String, int>>{};
      final info = <String, Map>{};
      for (final d in q.docs) {
        final cell = d.data()['cell'] as String?;
        final w = d.data()['winners'];
        if (cell == null || w is! List) continue;
        for (final x in w.whereType<Map>()) {
          final uid = '${x['uid']}';
          info[uid] = x;
          wins.putIfAbsent(cell, () => {})[uid] = (wins[cell]![uid] ?? 0) + 1;
        }
      }
      wins.forEach((cell, m) {
        final best = m.entries.reduce((a, b) => b.value > a.value ? b : a);
        final i = info[best.key]!;
        owners[cell] = _Owner(best.key, '${i['name'] ?? 'Player'}', '${i['photo'] ?? ''}', best.value);
        players[best.key] = (players[best.key] ?? 0) + 1;
        names[best.key] = '${i['name'] ?? 'Player'}';
      });
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  /// The player's row plus the neighbouring row closest to them.
  List<int> get rows {
    if (me == null) return [0, 1];
    final f = me!.latitude * 100 - (me!.latitude * 100).floor();
    return f >= 0.5 ? [0, 1] : [-1, 0];
  }

  List<LatLng> square(int la, int ln) => [
        LatLng(la / 100, ln / 100),
        LatLng(la / 100, (ln + 1) / 100),
        LatLng((la + 1) / 100, (ln + 1) / 100),
        LatLng((la + 1) / 100, ln / 100),
      ];

  @override
  Widget build(BuildContext context) {
    final mine = players[myUid] ?? 0;
    String? leader;
    if (players.isNotEmpty) {
      final top = players.entries.reduce((a, b) => b.value > a.value ? b : a);
      leader = top.key == myUid ? 'You lead your area!' : '${names[top.key]} leads with ${top.value}';
    }
    return _FixedHeight(
      height: 192,
      child: Container(
      margin: EdgeInsets.only(top: 12),
      padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: card(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('⚔️', style: TextStyle(fontSize: 18)),
          SizedBox(width: 8),
          Text('CITY WAR', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 1.4)),
          Spacer(),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: HuntColors.hunter.withOpacity(0.15), borderRadius: BorderRadius.circular(99)),
            child: Text('Your zones: $mine',
                style: TextStyle(color: HuntColors.hunter, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
        ]),
        SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 108,
            child: loading
                ? Center(child: CircularProgressIndicator())
                : me == null
                    ? Center(
                        child: TextButton.icon(
                          onPressed: () async {
                            await LocationService.instance.ensurePermission();
                            load();
                          },
                          icon: Icon(Icons.location_on_outlined),
                          label: Text('Turn on location to see your city'),
                        ),
                      )
                    : _map(),
          ),
        ),
        SizedBox(height: 8),
        Text(
          leader ?? 'No owners yet. Win a game here to claim a zone!',
          style: TextStyle(color: HuntColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ]),
    ));
  }

  Widget _map() {
    final la0 = (me!.latitude * 100).floor(), ln0 = (me!.longitude * 100).floor();
    final polys = <Polygon>[];
    final pins = <Marker>[];
    for (final dy in rows) {
      for (var dx = -3; dx <= 3; dx++) {
        final la = la0 + dy, ln = ln0 + dx;
        final o = owners['c_${la}_$ln'];
        final mineCell = o?.uid == myUid;
        final c = o == null ? Colors.white : (mineCell ? HuntColors.hunter : HuntColors.danger);
        polys.add(Polygon(
          points: square(la, ln),
          color: o == null ? Colors.transparent : c.withOpacity(0.28),
          borderColor: c.withOpacity(o == null ? 0.14 : 0.85),
          borderStrokeWidth: o == null ? 1 : 2,
        ));
        if (o != null) {
          pins.add(Marker(
            point: LatLng((la + 0.5) / 100, (ln + 0.5) / 100),
            width: 64,
            height: 46,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Avatar(o.name.isEmpty ? '?' : o.name[0], color: Colors.white, bg: c, size: 24, photo: o.photo),
              Text(mineCell ? 'You' : o.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white, shadows: [
                    Shadow(color: Colors.black, blurRadius: 4),
                  ])),
            ]),
          ));
        }
      }
    }
    return LayoutBuilder(builder: (context, box) => IgnorePointer(
      child: FlutterMap(
        options: MapOptions(
          initialCenter: LatLng((la0 + rows.first + (rows.length / 2)) / 100, (ln0 + 0.5) / 100),
          initialZoom: zoomFor(box, (la0 + rows.first) / 100, (la0 + rows.last + 1) / 100, 0.07),
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
            subdomains: const ['a', 'b', 'c', 'd'],
            retinaMode: true,
            userAgentPackageName: 'com.learnandearn.hunt',
          ),
          PolygonLayer(polygons: polys),
          MarkerLayer(markers: [
            ...pins,
            Marker(
              point: me!,
              width: 18,
              height: 18,
              child: Container(
                decoration: BoxDecoration(
                  color: HuntColors.hunter,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: [BoxShadow(color: HuntColors.hunter.withOpacity(0.7), blurRadius: 12, spreadRadius: 3)],
                ),
              ),
            ),
          ]),
        ],
      ),
    ));
  }

  /// Zoom that makes the zones fill the whole strip (cropping a little).
  double zoomFor(BoxConstraints box, double lat1, double lat2, double lngSpan) {
    double merc(double lat) => math.log(math.tan(math.pi / 4 + lat * math.pi / 360));
    final zx = math.log(box.maxWidth * 360 / (256 * lngSpan)) / math.ln2;
    final zy = math.log(box.maxHeight * 2 * math.pi / (256 * (merc(lat2) - merc(lat1)))) / math.ln2;
    return math.max(zx, zy) + 0.02;
  }
}

/// Answers intrinsic-size questions with a fixed height, so the map (which
/// cannot report intrinsic sizes) can sit inside an IntrinsicHeight column.
class _FixedHeight extends SingleChildRenderObjectWidget {
  final double height;
  const _FixedHeight({required this.height, super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFixedHeight(height);
  @override
  void updateRenderObject(BuildContext context, _RenderFixedHeight r) => r.h = height;
}

class _RenderFixedHeight extends RenderProxyBox {
  double h;
  _RenderFixedHeight(this.h);
  @override
  double computeMinIntrinsicHeight(double width) => h;
  @override
  double computeMaxIntrinsicHeight(double width) => h;
  @override
  double computeMinIntrinsicWidth(double height) => 0;
  @override
  double computeMaxIntrinsicWidth(double height) => 0;
  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(constraints.maxWidth, h.clamp(constraints.minHeight, constraints.maxHeight)));
  @override
  void performLayout() {
    child!.layout(constraints.tighten(height: h.clamp(constraints.minHeight, constraints.maxHeight)), parentUsesSize: true);
    size = child!.size;
  }
}
