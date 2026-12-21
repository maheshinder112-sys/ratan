import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:share_plus/share_plus.dart';

import '../prefs.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../ui/fx.dart';
import '../widgets.dart';

// ======================================================================= DATA

class RecapPoint {
  final int t;
  final LatLng p;
  const RecapPoint(this.t, this.p);
}

class RecapPlayer {
  final String uid, name, photo;
  final bool hunter;
  final bool caught;
  final int caughtAt;
  final String? caughtBy; // name
  final Color color;
  final List<RecapPoint> trail;
  RecapPlayer({
    required this.uid,
    required this.name,
    required this.photo,
    required this.hunter,
    required this.caught,
    required this.caughtAt,
    required this.caughtBy,
    required this.color,
    required this.trail,
  });

  /// Where this player was at time [t] (moves smoothly between points).
  LatLng? at(int t) {
    if (trail.isEmpty) return null;
    if (t <= trail.first.t) return trail.first.p;
    for (var i = 1; i < trail.length; i++) {
      final b = trail[i];
      if (t <= b.t) {
        final a = trail[i - 1];
        final u = b.t == a.t ? 1.0 : (t - a.t) / (b.t - a.t);
        return LatLng(a.p.latitude + (b.p.latitude - a.p.latitude) * u, a.p.longitude + (b.p.longitude - a.p.longitude) * u);
      }
    }
    return trail.last.p;
  }

  List<LatLng> upTo(int t) {
    final out = <LatLng>[for (final s in trail) if (s.t <= t) s.p];
    final now = at(t);
    if (now != null && trail.isNotEmpty && t > trail.first.t) out.add(now);
    return out;
  }

  double get distM {
    var d = 0.0;
    for (var i = 1; i < trail.length; i++) {
      d += RoundStats.metres(trail[i - 1].p.latitude, trail[i - 1].p.longitude, trail[i].p.latitude, trail[i].p.longitude);
    }
    return d;
  }
}

class RecapEvent {
  final int t;
  final String text;
  final IconData icon;
  final Color color;
  final LatLng? at;
  const RecapEvent(this.t, this.text, this.icon, this.color, [this.at]);
}

class RoundRecap {
  final String modeName;
  final String title; // Clean sweep. / They got away.
  final String sub;
  final int startMs, endMs;
  final LatLng? center;
  final double Function(int t)? zoneAt; // zone radius in metres
  final List<RecapPlayer> players;
  final List<RecapEvent> events;
  final String meUid;
  final double myDistM, myTopKmh;
  RoundRecap({
    required this.modeName,
    required this.title,
    required this.sub,
    required this.startMs,
    required this.endMs,
    required this.center,
    required this.zoneAt,
    required this.players,
    required this.events,
    required this.meUid,
    this.myDistM = 0,
    this.myTopKmh = 0,
  });

  RecapPlayer? get me => players.where((p) => p.uid == meUid).firstOrNull;

  /// The line under the player's name on the banner.
  String get myHeadline {
    final m = me;
    final len = endMs - startMs;
    if (m == null) return title;
    if (m.hunter && m.caughtBy == null) {
      final n = players.where((p) => p.caughtBy == m.name).length;
      return n == 0 ? 'Hunted for ${mmss(len)}' : 'Tagged $n in ${mmss(len)}';
    }
    return m.caught ? 'Caught at ${mmss(max(0, m.caughtAt - startMs))}' : 'Survived ${mmss(len)}';
  }

  /// A finished real game.
  factory RoundRecap.fromGame(Map<String, dynamic> game, List<Player> players) {
    final g = Game('', game);
    final start = g.startedAt;
    final end = ((game['endedAt'] ?? game['endsAt'] ?? nowMs()) as num).toInt();
    final byUid = {for (final p in players) p.uid: p};
    final imp = g.modeId == 'imposter';
    final hiders = players.where((p) => p.role == 'hider').toList();
    final survivors = hiders.where((p) => !p.caught).length;
    final hidersWin = imp ? game['winner'] == 'crew' : survivors > 0;

    List<RecapPoint> trailOf(Player p) {
      final pts = <RecapPoint>[];
      for (final s in List<Map>.from((p.d['trail'] ?? []) as List)) {
        if (s['a'] == null || s['o'] == null) continue;
        pts.add(RecapPoint(((s['t'] ?? 0) as num).toInt(), LatLng((s['a'] as num).toDouble(), (s['o'] as num).toDouble())));
      }
      final flat = (p.d['path'] ?? []) as List;
      for (var i = 0; i + 2 < flat.length; i += 3) {
        pts.add(RecapPoint(start + ((flat[i] as num) * 1000).toInt(),
            LatLng((flat[i + 1] as num).toDouble(), (flat[i + 2] as num).toDouble())));
      }
      pts.sort((a, b) => a.t.compareTo(b.t));
      return pts;
    }

    final rp = <RecapPlayer>[
      for (final p in players)
        RecapPlayer(
          uid: p.uid,
          name: p.name,
          photo: p.photo,
          hunter: p.isHunter && p.d['caughtBy'] == null,
          caught: p.role == 'hider' && p.caught,
          caughtAt: ((p.d['caughtAt'] ?? 0) as num).toInt(),
          caughtBy: byUid[p.d['caughtBy']]?.name,
          color: p.color != 0 ? Color(p.color) : (p.isHunter && p.d['caughtBy'] == null ? HuntColors.hunter : Colors.white),
          trail: trailOf(p),
        ),
    ];

    final ev = <RecapEvent>[RecapEvent(start, 'Round started', Icons.flag_rounded, HuntColors.hunter)];
    if (!imp) {
      ev.add(RecapEvent(g.firstPingAt, 'Head start over. The hunt is on', Icons.directions_run_rounded, HuntColors.hunter));
      var k = 1;
      for (var t = g.firstPingAt; t < end && k <= 30; t += g.pingMs, k++) {
        ev.add(RecapEvent(t, 'Ping $k: runners revealed', Icons.radar, HuntColors.hunter));
      }
      if (g.hasZone) {
        for (var s = 1; s <= g.shrinkSteps; s++) {
          final t = g.shrinkStartAt(s);
          if (t >= end) break;
          ev.add(RecapEvent(t, 'Zone shrank to ${distText(g.radiusAfter(s.toDouble()) * 2)}', Icons.adjust_rounded,
              HuntColors.danger));
        }
      }
    }
    for (final p in rp.where((p) => p.caughtAt > 0)) {
      ev.add(RecapEvent(p.caughtAt, '${p.caughtBy ?? 'A hunter'} tagged ${p.name}', Icons.back_hand_rounded,
          HuntColors.danger, p.at(p.caughtAt)));
    }
    ev.add(RecapEvent(end, 'Round over', Icons.sports_score_rounded, HuntColors.text));
    ev.sort((a, b) => a.t.compareTo(b.t));

    final String title, sub;
    if (imp) {
      title = hidersWin ? 'Crew wins.' : 'Imposter wins.';
      sub = hidersWin ? 'The imposter was found out.' : 'Nobody saw it coming.';
    } else if (!hidersWin) {
      title = 'Clean sweep.';
      sub = 'Every single runner was tagged.';
    } else {
      title = 'They got away.';
      sub = '$survivors of ${hiders.length} runners made it to the end.';
    }
    final me = byUid[myUidOrEmpty];
    return RoundRecap(
      modeName: g.mode.name,
      title: title,
      sub: sub,
      startMs: start,
      endMs: end,
      center: g.centerLat == null ? null : LatLng(g.centerLat!, g.centerLng!),
      zoneAt: g.hasZone && g.centerLat != null ? g.zoneRadiusM : null,
      players: rp,
      events: ev,
      meUid: myUidOrEmpty,
      myDistM: ((me?.d['distM'] ?? (RoundStats.code == game['code'] ? RoundStats.distM : 0)) as num).toDouble(),
      myTopKmh: ((me?.d['topKmh'] ?? 0) as num).toDouble(),
    );
  }
}

// ================================================================== HISTORY

/// "Where everyone went": the round played back on the map, with a timeline.
class RoundHistory extends StatefulWidget {
  final RoundRecap r;
  final double height;
  const RoundHistory({super.key, required this.r, this.height = 330});
  @override
  State<RoundHistory> createState() => _RoundHistoryState();
}

class _RoundHistoryState extends State<RoundHistory> with SingleTickerProviderStateMixin {
  late int t = widget.r.endMs;
  bool playing = false;
  late final Ticker ticker = createTicker(_frame);
  Duration last = Duration.zero;

  RoundRecap get r => widget.r;

  void _frame(Duration d) {
    final dt = last == Duration.zero ? 0 : (d - last).inMicroseconds / 1e6;
    last = d;
    // the whole round plays in about 14 seconds
    final step = ((r.endMs - r.startMs) / 14 * dt).round();
    setState(() {
      t = min(r.endMs, t + step);
      if (t >= r.endMs) stop();
    });
  }

  void play() {
    if (t >= r.endMs) t = r.startMs;
    last = Duration.zero;
    playing = true;
    if (!ticker.isActive) ticker.start();
    setState(() {});
  }

  void stop() {
    playing = false;
    if (ticker.isActive) ticker.stop();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  List<LatLng> get everyPoint => [for (final p in r.players) for (final s in p.trail) s.p, if (r.center != null) r.center!];

  @override
  Widget build(BuildContext context) {
    final pts = everyPoint;
    final withTrail = r.players.where((p) => p.trail.isNotEmpty).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: widget.height,
          child: pts.isEmpty
              ? Container(
                  color: HuntColors.surface,
                  alignment: Alignment.center,
                  padding: EdgeInsets.all(24),
                  child: Text('No route was recorded in this round.',
                      textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted)),
                )
              : Stack(children: [
                  FlutterMap(
                    options: MapOptions(
                      initialCameraFit: pts.length > 1 ? CameraFit.coordinates(coordinates: pts, padding: EdgeInsets.all(40)) : null,
                      initialCenter: pts.first,
                      initialZoom: 15.5,
                      interactionOptions: InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                    ),
                    children: [
                      mapTiles(),
                      if (r.center != null && r.zoneAt != null)
                        CircleLayer(circles: [
                          CircleMarker(
                            point: r.center!,
                            radius: r.zoneAt!(t),
                            useRadiusInMeter: true,
                            color: HuntColors.danger.withOpacity(0.05),
                            borderColor: HuntColors.danger.withOpacity(0.8),
                            borderStrokeWidth: 2,
                          ),
                        ]),
                      PolylineLayer(polylines: [
                        for (final p in withTrail)
                          Polyline(points: p.trail.map((s) => s.p).toList(), strokeWidth: 3, color: p.color.withOpacity(0.18)),
                        for (final p in withTrail)
                          Polyline(
                            points: p.upTo(t),
                            strokeWidth: p.uid == r.meUid ? 5 : 3.5,
                            color: p.color.withOpacity(0.95),
                            borderStrokeWidth: 1.5,
                            borderColor: Colors.black.withOpacity(0.35),
                          ),
                      ]),
                      MarkerLayer(markers: [
                        for (final e in r.events)
                          if (e.at != null && e.t <= t)
                            Marker(
                              point: e.at!,
                              width: 26,
                              height: 26,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: HuntColors.danger,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                                child: Icon(Icons.close_rounded, size: 15, color: Colors.white),
                              ),
                            ),
                        for (final p in withTrail)
                          if (p.at(t) != null && t >= p.trail.first.t && !(p.caught && t > p.caughtAt))
                            Marker(
                              point: p.at(t)!,
                              width: MapPin.width,
                              height: MapPin.h(30),
                              alignment: Alignment.topCenter,
                              child: MapPin(
                                name: p.uid == r.meUid ? 'You' : p.name,
                                photo: p.photo,
                                ring: p.color,
                                size: 30,
                                glow: p.uid == r.meUid,
                              ),
                            ),
                      ]),
                    ],
                  ),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Glass(
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      radius: BorderRadius.circular(99),
                      child: Text(mmss(t - r.startMs),
                          style: TextStyle(fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()])),
                    ),
                  ),
                ]),
        ),
      ),
      SizedBox(height: 6),
      Row(children: [
        IconButton.filled(
          onPressed: pts.isEmpty ? null : () => setState(() => playing ? stop() : play()),
          icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
        ),
        Expanded(
          child: Slider(
            value: (t - r.startMs).toDouble().clamp(0, max(1, r.endMs - r.startMs).toDouble()),
            max: max(1, r.endMs - r.startMs).toDouble(),
            onChanged: (v) => setState(() {
              stop();
              t = r.startMs + v.round();
            }),
          ),
        ),
        Text(mmss(r.endMs - r.startMs), style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
      ]),
      Wrap(spacing: 12, runSpacing: 6, children: [
        for (final p in r.players.where((p) => p.trail.isNotEmpty))
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: p.color, shape: BoxShape.circle)),
            SizedBox(width: 5),
            Text(p.uid == r.meUid ? 'You' : p.name, style: TextStyle(color: HuntColors.muted, fontSize: 12.5)),
          ]),
      ]),
      SizedBox(height: 14),
      for (final e in r.events)
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() {
            stop();
            t = e.t;
          }),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            child: Row(children: [
              SizedBox(
                width: 52,
                child: Text(mmss(max(0, e.t - r.startMs)),
                    style: TextStyle(
                        color: e.t <= t ? HuntColors.text : HuntColors.muted,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()])),
              ),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: e.color.withOpacity(e.t <= t ? 0.2 : 0.08), shape: BoxShape.circle),
                child: Icon(e.icon, size: 16, color: e.t <= t ? e.color : HuntColors.muted),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(e.text,
                    style: TextStyle(
                        fontWeight: FontWeight.w600, color: e.t <= t ? HuntColors.text : HuntColors.muted)),
              ),
            ]),
          ),
        ),
    ]);
  }
}

// =================================================================== BANNER

/// A story-sized (9:16) banner of the round, for Instagram / WhatsApp.
class ShareBanner extends StatelessWidget {
  final RoundRecap r;
  const ShareBanner({super.key, required this.r});

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF07090D);
    const blue = Color(0xFF5CC8FF);
    final me = r.me;
    final now = DateTime.now();
    final dist = r.myDistM > 0 ? r.myDistM : (me?.distM ?? 0);
    final tags = me == null ? 0 : r.players.where((p) => p.caughtBy == me.name).length;
    final hiders = r.players.where((p) => !p.hunter).toList();
    Widget stat(String v, String l) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(child: Text(v, style: display(18, weight: FontWeight.w900, color: Colors.white))),
              SizedBox(height: 2),
              Text(l, style: TextStyle(color: Colors.white60, fontSize: 10.5, fontWeight: FontWeight.w700)),
            ]),
          ),
        );
    return SizedBox(
      width: 360,
      height: 640,
      child: Material(
        color: bg,
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _BannerBgPainter())),
          Padding(
            padding: EdgeInsets.fromLTRB(22, 24, 22, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('HUNT', style: display(20, weight: FontWeight.w900, color: Colors.white, letterSpacing: 6)),
                Spacer(),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: blue.withOpacity(0.15), borderRadius: BorderRadius.circular(99)),
                  child: Text('${r.modeName.toUpperCase()} · ${now.day}/${now.month}',
                      style: TextStyle(color: blue, fontWeight: FontWeight.w900, fontSize: 10.5, letterSpacing: 1.2)),
                ),
              ]),
              SizedBox(height: 18),
              Text(me == null ? 'Round recap' : '${me.name} · ${me.hunter ? 'Hunter' : 'Runner'}',
                  style: TextStyle(color: blue, fontWeight: FontWeight.w800, fontSize: 13)),
              SizedBox(height: 4),
              Text(r.myHeadline, style: display(30, weight: FontWeight.w900, color: Colors.white, height: 1.05)),
              SizedBox(height: 6),
              Text('${r.title} ${r.sub}', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
              SizedBox(height: 14),
              Expanded(child: _BannerMap(r: r)),
              SizedBox(height: 14),
              Row(children: [
                stat(distText(dist), 'MOVED'),
                SizedBox(width: 8),
                stat(mmss(r.endMs - r.startMs), 'ROUND TIME'),
                SizedBox(width: 8),
                stat(me != null && me.hunter ? '$tags' : '${hiders.where((p) => !p.caught).length}/${hiders.length}',
                    me != null && me.hunter ? 'TAGS' : 'GOT AWAY'),
              ]),
              SizedBox(height: 14),
              Row(children: [
                for (final p in r.players.take(7))
                  Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Stack(clipBehavior: Clip.none, children: [
                      Container(
                        padding: EdgeInsets.all(2),
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.color, width: 2)),
                        child: Opacity(
                          opacity: p.caught ? 0.45 : 1,
                          child: Avatar(p.name.isEmpty ? '?' : p.name[0], color: Colors.white, bg: Color(0xFF1E2128), size: 30, photo: p.photo),
                        ),
                      ),
                      if (p.caught)
                        Positioned(
                          right: -3,
                          bottom: -3,
                          child: Container(
                            padding: EdgeInsets.all(2),
                            decoration: BoxDecoration(color: HuntColors.danger, shape: BoxShape.circle),
                            child: Icon(Icons.close_rounded, size: 10, color: Colors.white),
                          ),
                        ),
                    ]),
                  ),
                Spacer(),
              ]),
              SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Play HUNT with your crew', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
                    Text('Real-life hide and seek on a live map', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
                  ]),
                ),
                Icon(Icons.radar, color: blue, size: 30),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _BannerBgPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    const blue = Color(0xFF5CC8FF);
    c.drawCircle(
        Offset(s.width * 0.9, s.height * 0.08),
        s.width * 0.9,
        Paint()
          ..shader = RadialGradient(colors: [blue.withOpacity(0.22), blue.withOpacity(0)])
              .createShader(Rect.fromCircle(center: Offset(s.width * 0.9, s.height * 0.08), radius: s.width * 0.9)));
    c.drawCircle(
        Offset(0, s.height),
        s.width,
        Paint()
          ..shader = RadialGradient(colors: [const Color(0xFF7B5CFF).withOpacity(0.18), Colors.transparent])
              .createShader(Rect.fromCircle(center: Offset(0, s.height), radius: s.width)));
  }

  @override
  bool shouldRepaint(_) => false;
}

/// Everyone's routes drawn as glowing lines over a street-grid look.
class _BannerMap extends StatelessWidget {
  final RoundRecap r;
  const _BannerMap({required this.r});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      final proj = _Proj.of(r, size);
      final ends = <(RecapPlayer, Offset)>[
        for (final p in r.players)
          if (p.trail.isNotEmpty) (p, proj(p.caught && p.caughtAt > 0 ? (p.at(p.caughtAt) ?? p.trail.last.p) : p.trail.last.p)),
      ];
      return ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _RoutesPainter(r, proj))),
          for (final (p, o) in ends)
            Positioned(
              left: o.dx - 15,
              top: o.dy - 15,
              child: Container(
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.color, width: 2), boxShadow: [
                  BoxShadow(color: p.color.withOpacity(0.6), blurRadius: 10),
                ]),
                child: Opacity(
                  opacity: p.caught ? 0.5 : 1,
                  child: Avatar(p.name.isEmpty ? '?' : p.name[0], color: Colors.white, bg: Color(0xFF1E2128), size: 26, photo: p.photo),
                ),
              ),
            ),
          if (ends.isEmpty)
            Center(child: Text('Routes show up after a few pings', style: TextStyle(color: Colors.white54, fontSize: 12))),
        ]),
      );
    });
  }
}

class _Proj {
  final double minX, maxY, scale, offX, offY, kx;
  _Proj(this.minX, this.maxY, this.scale, this.offX, this.offY, this.kx);

  static _Proj of(RoundRecap r, Size s) {
    final pts = [for (final p in r.players) for (final q in p.trail) q.p];
    if (r.center != null) pts.add(r.center!);
    if (pts.isEmpty) pts.add(LatLng(0, 0));
    var minX = pts.first.longitude, maxX = minX, minY = pts.first.latitude, maxY = minY;
    for (final p in pts) {
      minX = min(minX, p.longitude);
      maxX = max(maxX, p.longitude);
      minY = min(minY, p.latitude);
      maxY = max(maxY, p.latitude);
    }
    final kx = cos((minY + maxY) / 2 * pi / 180);
    final w = max((maxX - minX) * kx, 0.002), h = max(maxY - minY, 0.002);
    final scale = min((s.width - 50) / w, (s.height - 50) / h);
    final offX = (s.width - (maxX - minX) * kx * scale) / 2, offY = (s.height - (maxY - minY) * scale) / 2;
    return _Proj(minX, maxY, scale, offX, offY, kx);
  }

  Offset call(LatLng p) => Offset(offX + (p.longitude - minX) * kx * scale, offY + (maxY - p.latitude) * scale);
}

class _RoutesPainter extends CustomPainter {
  final RoundRecap r;
  final _Proj proj;
  _RoutesPainter(this.r, this.proj);

  @override
  void paint(Canvas c, Size s) {
    c.drawRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(20)), Paint()..color = const Color(0xFF0E1218));
    // street-grid look
    final grid = Paint()
      ..color = Colors.white.withOpacity(0.05)
      ..strokeWidth = 6;
    final thin = Paint()
      ..color = Colors.white.withOpacity(0.035)
      ..strokeWidth = 2;
    c.save();
    c.translate(s.width / 2, s.height / 2);
    c.rotate(-0.17);
    for (var x = -s.longestSide; x < s.longestSide; x += 46) {
      c.drawLine(Offset(x, -s.longestSide), Offset(x, s.longestSide), (x ~/ 46) % 3 == 0 ? grid : thin);
    }
    for (var y = -s.longestSide; y < s.longestSide; y += 40) {
      c.drawLine(Offset(-s.longestSide, y), Offset(s.longestSide, y), (y ~/ 40) % 3 == 0 ? grid : thin);
    }
    c.restore();
    // zone
    if (r.center != null && r.zoneAt != null) {
      final o = proj(r.center!);
      final m = r.zoneAt!(r.startMs) / 111320 * proj.scale;
      c.drawCircle(
          o,
          m,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = HuntColors.danger.withOpacity(0.6));
    }
    // routes: glow, then line
    for (final p in r.players) {
      if (p.trail.length < 2) continue;
      final path = Path();
      final f = proj(p.trail.first.p);
      path.moveTo(f.dx, f.dy);
      for (final q in p.trail.skip(1)) {
        final o = proj(q.p);
        path.lineTo(o.dx, o.dy);
      }
      final w = p.uid == r.meUid ? 4.5 : 3.0;
      c.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w + 6
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = p.color.withOpacity(0.18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      c.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = p.color);
      c.drawCircle(f, 3.5, Paint()..color = p.color.withOpacity(0.7));
    }
    // tag spots
    for (final e in r.events) {
      if (e.at == null) continue;
      final o = proj(e.at!);
      c.drawCircle(o, 9, Paint()..color = HuntColors.danger);
      final x = Paint()
        ..color = Colors.white
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      c.drawLine(o + const Offset(-3.5, -3.5), o + const Offset(3.5, 3.5), x);
      c.drawLine(o + const Offset(3.5, -3.5), o + const Offset(-3.5, 3.5), x);
    }
  }

  @override
  bool shouldRepaint(_) => true;
}

/// Sheet with the banner and share buttons.
Future<void> openShareBanner(BuildContext context, RoundRecap r) {
  final key = GlobalKey();
  Future<Uint8List?> grab() async {
    try {
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 3);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  final me = r.me;
  final text = '${me?.name ?? 'HUNT'} · ${r.myHeadline}. ${r.title} Play HUNT with me!';
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: HuntColors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Share your round', style: display(20, weight: FontWeight.w900))),
            IconButton(onPressed: () => Navigator.pop(ctx), icon: Icon(Icons.close)),
          ]),
          SizedBox(height: 6),
          SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.56,
            child: FittedBox(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: RepaintBoundary(key: key, child: ShareBanner(r: r)),
              ),
            ),
          ),
          SizedBox(height: 14),
          SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: () async {
                final bytes = await grab();
                if (bytes == null) {
                  await Share.share(text);
                  return;
                }
                await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'image/png', name: 'hunt-round.png')], text: text);
              },
              icon: Icon(Icons.ios_share_rounded),
              label: Text('Share to Story / WhatsApp'),
            ),
          ),
          SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: text));
                  toast(ctx, 'Copied');
                },
                icon: Icon(Icons.copy_rounded, size: 18),
                label: Text('Copy text'),
              ),
            ),
            Expanded(
              child: TextButton.icon(
                onPressed: () async {
                  final bytes = await grab();
                  if (bytes == null) return;
                  await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'image/png', name: 'hunt-round.png')],
                      text: 'Save to your gallery');
                },
                icon: Icon(Icons.download_rounded, size: 18),
                label: Text('Save image'),
              ),
            ),
          ]),
        ]),
      ),
    ),
  );
}
