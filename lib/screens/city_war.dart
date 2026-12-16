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

// City War: neighbourhoods closed off by big roads and railway lines are the
// zones (see zones.dart). Whoever has won the most games in a zone owns it.

class ZoneOwner {
  final String uid, name, photo;
  final int wins;
  ZoneOwner(this.uid, this.name, this.photo, this.wins);
}

/// Owner of every zone in [cz], from finished games played inside it.
Future<Map<String, ZoneOwner>> loadOwners(CityZones cz) async {
  final ids = cz.cells();
  final wins = <String, Map<String, int>>{};
  final info = <String, Map>{};
  for (var i = 0; i < ids.length; i += 30) {
    final part = ids.sublist(i, math.min(i + 30, ids.length));
    try {
      final q = await FirebaseFirestore.instance.collection('games').where('cell', whereIn: part).limit(500).get();
      for (final d in q.docs) {
        final g = d.data();
        final w = g['winners'];
        final la = (g['centerLat'] as num?)?.toDouble(), ln = (g['centerLng'] as num?)?.toDouble();
        if (w is! List || la == null || ln == null) continue;
        final z = cz.at(LatLng(la, ln));
        if (z == null) continue;
        for (final x in w.whereType<Map>()) {
          final uid = '${x['uid']}';
          info[uid] = x;
          final m = wins.putIfAbsent(z.id, () => {});
          m[uid] = (m[uid] ?? 0) + 1;
        }
      }
    } catch (_) {}
  }
  final out = <String, ZoneOwner>{};
  wins.forEach((zone, m) {
    final best = m.entries.reduce((a, b) => b.value > a.value ? b : a);
    final i = info[best.key]!;
    out[zone] = ZoneOwner(best.key, '${i['name'] ?? 'Player'}', '${i['photo'] ?? ''}', best.value);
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

/// Map layers for the zones: coloured fills for owned zones, clear border
/// lines between all zones, and owner pins.
List<Widget> zoneLayers(CityZones cz, Map<String, ZoneOwner> owners, LatLng me, {double pin = 24}) {
  final fills = <Polygon>[];
  final pins = <Marker>[];
  for (final z in cz.zones) {
    final o = owners[z.id];
    if (o == null) continue;
    final mine = o.uid == myUid;
    final col = mine ? HuntColors.hunter : HuntColors.danger;
    for (final p in z.parts) {
      fills.add(Polygon(points: p, color: col.withOpacity(0.30), borderStrokeWidth: 0));
    }
    pins.add(Marker(
      point: z.center,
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
  final mine = cz.at(me);
  return [
    nightTiles(),
    PolygonLayer(polygons: fills),
    if (mine != null)
      PolygonLayer(polygons: [
        for (final p in mine.parts) Polygon(points: p, color: Colors.white.withOpacity(0.06), borderStrokeWidth: 0),
      ]),
    PolylineLayer(polylines: [
      for (final b in cz.borders)
        Polyline(points: b, color: Colors.white.withOpacity(0.55), strokeWidth: 1.8),
    ]),
    MarkerLayer(markers: [...pins, meMarker(me)]),
  ];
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

/// Loads location, then zones, then owners, step by step, so the map can show
/// up at once and fill in as data arrives. Shared by the card and the screen.
class _CityData {
  static LatLng? me;
  static CityZones? zones;
  static Map<String, ZoneOwner> owners = {};
  static bool noLocation = false;
  static final changed = ValueNotifier<int>(0);
  static Future<void>? _job;

  static void _ping() => changed.value++;

  static Future<void> load({bool force = false}) {
    if (!force && _job != null) return _job!;
    return _job = () async {
      noLocation = false;
      final p = LocationService.instance.last ?? await LocationService.instance.current();
      if (p == null) {
        noLocation = true;
        _ping();
        return;
      }
      me = LatLng(p.latitude, p.longitude);
      _ping();
      zones = await CityZones.around(me!);
      _ping();
      owners = await loadOwners(zones!);
      _ping();
    }();
  }
}

// ---------------------------------------------------------------- HOME CARD

class CityWarCard extends StatefulWidget {
  const CityWarCard({super.key});
  @override
  State<CityWarCard> createState() => _CityWarCardState();
}

class _CityWarCardState extends State<CityWarCard> {
  // 12 top gap + 20 card padding + 30 header + 8 + map + 8 + 18 text + 20 bottom gap
  static const total = 224.0;

  @override
  void initState() {
    super.initState();
    _CityData.changed.addListener(_update);
    _CityData.load();
  }

  @override
  void dispose() {
    _CityData.changed.removeListener(_update);
    super.dispose();
  }

  void _update() {
    if (mounted) setState(() {});
  }

  void open() {
    if (_CityData.me == null) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => const CityWarScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final owners = _CityData.owners;
    final count = <String, int>{};
    final names = <String, String>{};
    for (final o in owners.values) {
      count[o.uid] = (count[o.uid] ?? 0) + 1;
      names[o.uid] = o.name;
    }
    var line = 'No owners yet. Win a game here to claim a zone!';
    if (count.isNotEmpty) {
      final top = count.entries.reduce((a, b) => b.value > a.value ? b : a);
      line = top.key == myUid ? 'You rule this area!' : '${names[top.key]} leads with ${top.value} zones';
    }
    final me = _CityData.me;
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
                    child: me == null && !_CityData.noLocation
                        ? Center(child: CircularProgressIndicator())
                        : me == null
                            ? Center(
                                child: TextButton.icon(
                                  onPressed: () async {
                                    await LocationService.instance.ensurePermission();
                                    _CityData.load(force: true);
                                  },
                                  icon: Icon(Icons.location_on_outlined),
                                  label: Text('Turn on location to see your city'),
                                ),
                              )
                            : Stack(children: [
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: FlutterMap(
                                      options: MapOptions(initialCenter: me, initialZoom: 12.9),
                                      children: _CityData.zones == null
                                          ? [nightTiles(), MarkerLayer(markers: [meMarker(me)])]
                                          : zoneLayers(_CityData.zones!, owners, me, pin: 20),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 8,
                                  bottom: 8,
                                  child: Container(
                                    padding: EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                    decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.6), borderRadius: BorderRadius.circular(99)),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      if (_CityData.zones == null)
                                        SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white))
                                      else
                                        Icon(Icons.open_in_full, size: 12, color: Colors.white),
                                      SizedBox(width: 5),
                                      Text(_CityData.zones == null ? 'Finding zones…' : 'Open map',
                                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                                    ]),
                                  ),
                                ),
                              ]),
                  ),
                ),
              ),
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
}

// ---------------------------------------------------------------- FULL MAP

class CityWarScreen extends StatefulWidget {
  const CityWarScreen({super.key});
  @override
  State<CityWarScreen> createState() => _CityWarScreenState();
}

class _CityWarScreenState extends State<CityWarScreen> {
  @override
  void initState() {
    super.initState();
    _CityData.changed.addListener(_update);
  }

  @override
  void dispose() {
    _CityData.changed.removeListener(_update);
    super.dispose();
  }

  void _update() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final me = _CityData.me!, owners = _CityData.owners;
    final cz = _CityData.zones ??
        CityZones([], [], true, me.latitude - 0.05, me.longitude - 0.06, me.latitude + 0.05, me.longitude + 0.06);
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
            initialCenter: me,
            initialZoom: 13.4,
            minZoom: 11.5,
            maxZoom: 17,
            cameraConstraint: CameraConstraint.containCenter(
              bounds: LatLngBounds(LatLng(cz.s, cz.w), LatLng(cz.n, cz.e)),
            ),
            interactionOptions: InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: zoneLayers(cz, owners, me, pin: 30),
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
              if (_CityData.zones == null)
                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Text('${cz.zones.length} zones', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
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
              if (!cz.streets)
                Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text('Could not load the streets right now, showing simple squares.',
                      style: TextStyle(color: HuntColors.danger, fontSize: 12.5)),
                ),
              if (top.isEmpty)
                Text('Every zone is free. Win a game in a zone to claim it!',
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
            border: Border.all(color: c.withOpacity(c == Colors.white ? 0.6 : 1), width: 1.5),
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
