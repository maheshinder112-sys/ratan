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
import '../zones.dart';

// City War: the city is cut into ~1 km squares (0.01°). Whoever has won the
// most games inside a square owns it.

class ZoneOwner {
  final String uid, name, photo;
  final int wins;
  ZoneOwner(this.uid, this.name, this.photo, this.wins);
}

int _row(double lat) => (lat * 100).floor();
int _col(double lng) => (lng * 100).floor();

/// Owners of the given zone ids (queries in chunks of 30).
Future<Map<String, ZoneOwner>> loadOwners(List<String> ids) async {
  final wins = <String, Map<String, int>>{};
  final info = <String, Map>{};
  for (var i = 0; i < ids.length; i += 30) {
    final part = ids.sublist(i, math.min(i + 30, ids.length));
    try {
      final q = await FirebaseFirestore.instance.collection('games').where('cell', whereIn: part).limit(500).get();
      for (final d in q.docs) {
        final cell = d.data()['cell'] as String?;
        final w = d.data()['winners'];
        if (cell == null || w is! List) continue;
        for (final x in w.whereType<Map>()) {
          final uid = '${x['uid']}';
          info[uid] = x;
          final m = wins.putIfAbsent(cell, () => {});
          m[uid] = (m[uid] ?? 0) + 1;
        }
      }
    } catch (_) {}
  }
  final out = <String, ZoneOwner>{};
  wins.forEach((cell, m) {
    final best = m.entries.reduce((a, b) => b.value > a.value ? b : a);
    final i = info[best.key]!;
    out[cell] = ZoneOwner(best.key, '${i['name'] ?? 'Player'}', '${i['photo'] ?? ''}', best.value);
  });
  return out;
}

/// Street map dimmed to a dark grey night map.
Widget nightTiles() => ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0.2126, 0.7152, 0.0722, 0, -202,
        0.2126, 0.7152, 0.0722, 0, -196,
        0.2126, 0.7152, 0.0722, 0, -184,
        0, 0, 0, 1, 0,
      ]),
      child: TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        userAgentPackageName: 'com.learnandearn.hunt',
      ),
    );

/// Zone squares and owner pins for a block of rows × cols.
(List<Polygon>, List<Marker>) zoneLayers(Iterable<int> rows, Iterable<int> cols, Map<String, ZoneOwner> owners, ZoneGeo geo,
    {double pin = 24}) {
  final polys = <Polygon>[];
  final pins = <Marker>[];
  for (final r in rows) {
    for (final c in cols) {
      final o = owners['c_${r}_$c'];
      final mine = o?.uid == myUid;
      final col = o == null ? Colors.white : (mine ? HuntColors.hunter : HuntColors.danger);
      polys.add(Polygon(
        points: geo.polygon(r, c),
        color: o == null ? Colors.transparent : col.withOpacity(0.28),
        borderColor: col.withOpacity(o == null ? 0.16 : 0.85),
        borderStrokeWidth: o == null ? 1 : 2,
      ));
      if (o != null) {
        pins.add(Marker(
          point: geo.center(r, c),
          width: 74,
          height: pin + 22,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Avatar(o.name.isEmpty ? '?' : o.name[0], color: Colors.white, bg: col, size: pin, photo: o.photo),
            Text(mine ? 'You' : o.name,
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
  return (polys, pins);
}

Marker meMarker(LatLng p) => Marker(
      point: p,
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
    );

// ---------------------------------------------------------------- HOME CARD

class CityWarCard extends StatefulWidget {
  const CityWarCard({super.key});
  @override
  State<CityWarCard> createState() => _CityWarCardState();
}

class _CityWarCardState extends State<CityWarCard> {
  // 12 top gap + 20 card padding + 30 header + 8 + 108 map + 8 + 18 text + 20 bottom gap
  static const total = 224.0;
  LatLng? me;
  bool loading = true;
  Map<String, ZoneOwner> owners = {};
  ZoneGeo geo = ZoneGeo.plain();

  @override
  void initState() {
    super.initState();
    load();
  }

  /// The player's row plus the neighbouring row closest to them.
  List<int> get rows {
    final r = _row(me!.latitude);
    final f = me!.latitude * 100 - r;
    return f >= 0.5 ? [r, r + 1] : [r - 1, r];
  }

  List<int> get cols => [for (var d = -3; d <= 3; d++) _col(me!.longitude) + d];

  Future<void> load() async {
    setState(() => loading = true);
    final p = LocationService.instance.last ?? await LocationService.instance.current();
    if (p != null) {
      me = LatLng(p.latitude, p.longitude);
      geo = ZoneGeo.plain();
      ZoneGeo.load([rows.first - 1, rows.last + 1], [cols.first - 1, cols.last + 1]).then((g) {
        if (mounted) setState(() => geo = g);
      });
      owners = await loadOwners([for (final r in rows) for (final c in cols) 'c_${r}_$c']);
    }
    if (mounted) setState(() => loading = false);
  }

  void open() {
    if (me == null) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => CityWarScreen(center: me!)));
  }

  @override
  Widget build(BuildContext context) {
    final count = <String, int>{};
    final names = <String, String>{};
    for (final o in owners.values) {
      count[o.uid] = (count[o.uid] ?? 0) + 1;
      names[o.uid] = o.name;
    }
    String line = 'No owners yet. Win a game here to claim a zone!';
    if (count.isNotEmpty) {
      final top = count.entries.reduce((a, b) => b.value > a.value ? b : a);
      line = top.key == myUid ? 'You rule this area!' : '${names[top.key]} leads with ${top.value} zones';
    }
    return _FixedHeight(
      height: total,
      child: Padding(
        padding: EdgeInsets.only(top: 12, bottom: 20),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Container(
            padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: card(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                height: 30,
                child: Row(children: [
                  Text('⚔️', style: TextStyle(fontSize: 18)),
                  SizedBox(width: 8),
                  Text('CITY WAR', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 1.4)),
                  Spacer(),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(color: HuntColors.hunter.withOpacity(0.15), borderRadius: BorderRadius.circular(99)),
                    child: Text('Your zones: ${count[myUid] ?? 0}',
                        style: TextStyle(color: HuntColors.hunter, fontWeight: FontWeight.w800, fontSize: 12)),
                  ),
                ]),
              ),
              SizedBox(height: 8),
              Expanded(
                child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: double.infinity,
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
                          : Stack(children: [
                              Positioned.fill(child: _map()),
                              Positioned(
                                right: 8,
                                bottom: 8,
                                child: Container(
                                  padding: EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.6), borderRadius: BorderRadius.circular(99)),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    Icon(Icons.open_in_full, size: 12, color: Colors.white),
                                    SizedBox(width: 5),
                                    Text('Open map',
                                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                                  ]),
                                ),
                              ),
                            ]),
                ),
              )),
              SizedBox(height: 8),
              Text(line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: HuntColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _map() {
    final (polys, pins) = zoneLayers([rows.first - 1, ...rows, rows.last + 1], [cols.first - 1, ...cols, cols.last + 1], owners, geo);
    return LayoutBuilder(
      builder: (context, box) => IgnorePointer(
        child: FlutterMap(
          options: MapOptions(
            initialCenter: LatLng((rows.first + 1) / 100, (cols.first + 3.5) / 100),
            initialZoom: zoomFor(box, rows.first / 100, (rows.last + 1) / 100, 0.07),
          ),
          children: [
            nightTiles(),
            PolygonLayer(polygons: polys),
            MarkerLayer(markers: [...pins, meMarker(me!)]),
          ],
        ),
      ),
    );
  }

  /// Zoom that makes the zones fill the whole strip (cropping a little).
  double zoomFor(BoxConstraints box, double lat1, double lat2, double lngSpan) {
    double merc(double lat) => math.log(math.tan(math.pi / 4 + lat * math.pi / 360));
    final zx = math.log(box.maxWidth * 360 / (256 * lngSpan)) / math.ln2;
    final zy = math.log(box.maxHeight * 2 * math.pi / (256 * (merc(lat2) - merc(lat1)))) / math.ln2;
    return math.max(zx, zy) + 0.02;
  }
}

// ---------------------------------------------------------------- FULL MAP

class CityWarScreen extends StatefulWidget {
  final LatLng center;
  const CityWarScreen({super.key, required this.center});
  @override
  State<CityWarScreen> createState() => _CityWarScreenState();
}

class _CityWarScreenState extends State<CityWarScreen> {
  static const reach = 4; // 9 × 9 zones around you
  Map<String, ZoneOwner> owners = {};
  ZoneGeo geo = ZoneGeo.plain();
  bool loading = true;

  int get r0 => _row(widget.center.latitude);
  int get c0 => _col(widget.center.longitude);
  List<int> get rows => [for (var d = -reach; d <= reach; d++) r0 + d];
  List<int> get cols => [for (var d = -reach; d <= reach; d++) c0 + d];

  @override
  void initState() {
    super.initState();
    ZoneGeo.load(rows, cols).then((g) {
      if (mounted) setState(() => geo = g);
    });
    loadOwners([for (final r in rows) for (final c in cols) 'c_${r}_$c']).then((o) {
      if (mounted) {
        setState(() {
          owners = o;
          loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final (polys, pins) = zoneLayers(rows, cols, owners, geo, pin: 30);
    final count = <String, int>{};
    final byUid = <String, ZoneOwner>{};
    for (final o in owners.values) {
      count[o.uid] = (count[o.uid] ?? 0) + 1;
      byUid[o.uid] = o;
    }
    final top = count.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final pad = MediaQuery.of(context).padding;
    return Scaffold(
      backgroundColor: HuntColors.bg,
      body: Stack(children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: widget.center,
            initialZoom: 13.6,
            minZoom: 11,
            maxZoom: 17,
            interactionOptions: InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: [
            nightTiles(),
            PolygonLayer(polygons: polys),
            MarkerLayer(markers: [...pins, meMarker(widget.center)]),
          ],
        ),
        Positioned(
          top: pad.top + 8,
          left: 12,
          right: 12,
          child: Glass(
            padding: EdgeInsets.fromLTRB(4, 4, 14, 4),
            radius: BorderRadius.circular(18),
            child: Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.arrow_back)),
              Text('⚔️  CITY WAR', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 1.2)),
              Spacer(),
              if (loading) SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: pad.bottom + 12,
          child: Glass(
            padding: EdgeInsets.all(14),
            radius: BorderRadius.circular(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                _legend(HuntColors.hunter, 'Your zones'),
                SizedBox(width: 14),
                _legend(HuntColors.danger, 'Others'),
                SizedBox(width: 14),
                _legend(Colors.white, 'Free'),
              ]),
              SizedBox(height: 10),
              if (!loading && top.isEmpty)
                Text('Every zone is free. Win a game anywhere on this map to claim that zone!',
                    style: TextStyle(color: HuntColors.muted, fontSize: 13)),
              for (final e in top.take(3))
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Avatar(byUid[e.key]!.name.isEmpty ? '?' : byUid[e.key]!.name[0],
                        color: Colors.white,
                        bg: e.key == myUid ? HuntColors.hunter : HuntColors.danger,
                        size: 28,
                        photo: byUid[e.key]!.photo),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(e.key == myUid ? 'You' : byUid[e.key]!.name,
                          style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    Text('${e.value} zone${e.value == 1 ? '' : 's'}',
                        style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _legend(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: c == Colors.white ? Colors.transparent : c.withOpacity(0.35),
            border: Border.all(color: c.withOpacity(c == Colors.white ? 0.5 : 1), width: 1.5),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        SizedBox(width: 6),
        Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ]);
}

/// Answers intrinsic-size questions with a fixed height, so the map (which
/// cannot report intrinsic sizes) can sit inside Home's IntrinsicHeight column.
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
