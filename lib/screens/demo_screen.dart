import 'dart:convert';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' show LatLng;

import '../services/game_service.dart';
import '../services/location_service.dart';
import '../services/route_service.dart';
import '../theme.dart';
import '../ui/fx.dart';
import '../widgets.dart';

// =====================================================================
// The demo: a pretend round on the map around you, with made-up players.
// Nothing is shared. Tap anywhere to move on.
// Returns 'host' or 'join' if one of the end buttons is tapped.
// =====================================================================

class DemoScreen extends StatefulWidget {
  /// First-run mode: ends with "Continue" instead of Host / Join.
  final VoidCallback? onDone;

  /// Real map tiles under the drawing (off for screenshots).
  final bool tiles;
  const DemoScreen({super.key, this.onDone, this.tiles = true});
  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _Bot {
  final String name;
  String photo;
  final bool hunter;
  final Offset home;
  Offset pos;
  final List<Offset> path = [];
  double speed = 62; // metres per second of demo time
  final List<Offset> trail = [];
  double trailT = 0;
  Offset? ghost; // where the last ping saw them
  double ghostShow = -1; // when the sonar reached the ghost
  bool tagged = false;
  double popAt = -1;
  double moved = 0, total = 0; // metres along the current walk
  _Bot(this.name, this.photo, this.hunter, this.home) : pos = home;

  void go(List<Offset> pts, {double? speed}) {
    final smooth = roundCorners([pos, ...pts]);
    path
      ..clear()
      ..addAll(smooth.skip(1));
    moved = 0;
    total = 0;
    for (var i = 1; i < smooth.length; i++) {
      total += (smooth[i] - smooth[i - 1]).distance;
    }
    if (speed != null) this.speed = speed;
  }

  /// 0.3..1: starts gently, slows down before stopping.
  double get ease {
    final a = (moved / 22).clamp(0.0, 1.0), b = ((total - moved) / 22).clamp(0.0, 1.0);
    return (0.3 + 0.7 * Curves.easeOut.transform(a)) * (0.35 + 0.65 * Curves.easeOut.transform(b));
  }
}

/// Rounds the sharp turns of a walk so people curve round corners.
List<Offset> roundCorners(List<Offset> p, {double r = 11}) {
  if (p.length < 3) return p;
  final out = <Offset>[p.first];
  for (var i = 1; i < p.length - 1; i++) {
    final a = p[i - 1], b = p[i], c = p[i + 1];
    final ab = a - b, cb = c - b;
    final la = ab.distance, lc = cb.distance;
    if (la < 0.5 || lc < 0.5) {
      out.add(b);
      continue;
    }
    final p1 = b + ab / la * min(r, la / 2), p2 = b + cb / lc * min(r, lc / 2);
    for (var k = 0; k <= 5; k++) {
      final t = k / 5;
      final q = p1 * ((1 - t) * (1 - t)) + b * (2 * (1 - t) * t) + p2 * (t * t);
      out.add(q);
    }
  }
  out.add(p.last);
  return out;
}

class _Wave {
  final Offset at; // metres
  final double t0;
  final double maxM;
  _Wave(this.at, this.t0, this.maxM);
}

const _steps = [
  ('01  THE ZONE', 'First, the circle.', 'The host draws the zone on your real streets. Every round happens inside it.'),
  ('02  HEAD START', 'Hiders get a head start.', 'Hunters wait at base for 3 minutes while the hiders scatter and find a spot.'),
  ('03  INVISIBLE', 'Hunters see... nobody.', 'Hiders never show up on the hunters\' map. Not a single dot. Just an empty radar.'),
  ('04  THE PING', 'Then: PING.', 'Every few minutes a sonar wave leaves the hunters and shows where every hider is right now.'),
  ('05  GHOSTS', 'Old news.', 'A ping only shows where you were. Keep moving and the hunters chase an empty street.'),
  ('06  THE SQUEEZE', 'The circle shrinks.', 'Caught outside for 30 seconds? Hunters see you live until you get back in.'),
  ('07  TAG', 'Then it gets real.', 'Hunters tag you in person and scan your QR. Stay free until the clock hits zero to win.'),
];

class _DemoScreenState extends State<DemoScreen> with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  double now = 0, lastT = 0;
  int frame = 0;
  int step = -1;
  double stepAt = 0;
  double get st => now - stepAt;
  final fired = <String>{};

  late LatLng centre;
  final map = MapController();
  Offset lastCam = const Offset(9999, 9999);
  double lastZoom = 0;
  late final ThemeData theme = darkHuntTheme();
  Widget? mapLayer; // built once: the map moves itself through [map]
  Size screen = const Size(360, 780);

  // Camera: the point (metres from the zone centre) in the middle of the screen.
  Offset camA = const Offset(0, -70), camB = const Offset(0, -70), cam = const Offset(0, -70);
  double zoomA = 13.4, zoomB = 13.4, zoom = 13.4, camAt = 0, camDur = 0.01;

  // Zone
  double rA = 260, rB = 260, rAt = 0, rDur = 0.01, radius = 260;
  double drawAt = 1e9; // when the circle starts drawing itself

  // HUD clocks, in game seconds
  double head = 180, left = 1800, ping = 120;
  bool released = false;
  int lastBeat = -1;

  // Effects
  String flash = '';
  double flashAt = -9;
  Color flashColor = Colors.white;
  (IconData, String, String, Color)? banner;
  double bannerAt = -9;
  double shakeAt = -9, shakeAmp = 0;
  final waves = <_Wave>[];
  final confetti = <ConfettiBit>[];
  double wipeAt = -9;
  double scanAt = -9;
  double outsideSince = -9;
  bool riyaLive = false;
  double questionAt = -9;
  double resultsAt = -9;

  String myPhoto = 'asset:fox';
  late final List<_Bot> bots = [
    _Bot('You', myPhoto, false, const Offset(10, 118)),
    _Bot('Riya', 'asset:cat', false, const Offset(-118, 46)),
    _Bot('Kabir', 'asset:owl', false, const Offset(118, 46)),
    _Bot('Meher', 'asset:panda', false, const Offset(-6, -150)),
    _Bot('Arjun', 'asset:wolf', true, const Offset(-46, -34)),
    _Bot('Zoya', 'asset:tiger', true, const Offset(46, -34)),
  ];
  _Bot get me => bots[0];
  _Bot get riya => bots[1];
  _Bot get kabir => bots[2];
  _Bot get meher => bots[3];
  _Bot get arjun => bots[4];
  _Bot get zoya => bots[5];
  List<_Bot> get hiders => bots.sublist(0, 4);
  List<_Bot> get hunters => bots.sublist(4);

  bool get done => step >= 7;
  bool get hunterView => step >= 2 && step <= 6;

  static const _cams = <int, (Offset, double)>{
    -1: (Offset(0, -45), 15.8),
    0: (Offset(0, -45), 15.8),
    1: (Offset(0, -45), 15.78),
    2: (Offset(0, -45), 15.78),
    3: (Offset(0, -45), 15.78),
    4: (Offset(0, -40), 15.8),
    5: (Offset(0, -40), 15.95),
    6: (Offset(-160, -30), 16.45),
    7: (Offset(0, -85), 15.8),
  };

  @override
  void initState() {
    super.initState();
    final p = LocationService.instance.last;
    centre = p != null ? LatLng(p.latitude, p.longitude) : LatLng(30.9010, 75.8573);
    try {
      if (Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser != null) {
        userRef().get().then((d) {
          final ph = d.data()?['photo'] as String?;
          if (ph != null && ph.isNotEmpty && mounted) setState(() => me.photo = myPhoto = ph);
        }).catchError((_) {});
      }
    } catch (_) {}
    ticker = createTicker(_tick)..start();
    if (widget.tiles) fetchRoads();
    goTo(-1);
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ roads
  // Everyone walks along streets: real ones (walking routes from the map)
  // when online, otherwise the streets of the drawn city.

  /// step -> (bot index, target, seconds to get there)
  static const _plan = <int, List<(int, Offset, double)>>{
    1: [(0, Offset(140, -120), 3.6), (1, Offset(-160, 110), 3.6), (2, Offset(150, 132), 3.6), (3, Offset(-110, -170), 3.6)],
    2: [(4, Offset(-40, -62), 3.0), (5, Offset(40, 52), 3.0)],
    4: [
      (2, Offset(205, 15), 3.0),
      (1, Offset(-210, 5), 3.0),
      (3, Offset(-160, -110), 3.0),
      (0, Offset(175, -85), 3.0),
      (4, Offset(150, 132), 2.8),
      (5, Offset(-128, 88), 2.6),
    ],
    5: [(1, Offset(-216, -30), 1.8), (0, Offset(120, -62), 1.8), (2, Offset(148, 32), 1.8), (3, Offset(-108, -92), 1.8)],
    6: [(1, Offset(-186, -70), 2.8), (5, Offset(-196, -62), 2.2)],
  };

  /// The plan in use (targets moved onto real streets when online).
  late final Map<int, List<(int, Offset, double)>> plan = {
    for (final e in _plan.entries) e.key: [...e.value],
  };
  bool realRoads = false;

  static const cityTurn = -0.17;
  static const cityCell = 95.0;
  final roads = <String, List<Offset>>{};

  static Offset toGrid(Offset w) =>
      Offset(w.dx * cos(cityTurn) - w.dy * sin(cityTurn), w.dx * sin(cityTurn) + w.dy * cos(cityTurn));
  static Offset fromGrid(Offset g) =>
      Offset(g.dx * cos(-cityTurn) - g.dy * sin(-cityTurn), g.dx * sin(-cityTurn) + g.dy * cos(-cityTurn));

  String _key(Offset a, Offset b) => '${a.dx.round()},${a.dy.round()}>${b.dx.round()},${b.dy.round()}';

  Offset toMetres(LatLng p) => Offset(
        (p.longitude - centre.longitude) * 111320 * cos(centre.latitude * pi / 180),
        (p.latitude - centre.latitude) * 111320,
      );

  /// Path along the drawn city's streets (an L or Z along the grid).
  List<Offset> gridPath(Offset from, Offset to) {
    const c = cityCell;
    double rn(double v) => (v / c).roundToDouble() * c;
    bool onV(Offset p) => ((p.dx / c) - (p.dx / c).roundToDouble()).abs() < 1e-6;
    Offset snap(Offset p) =>
        (p.dx - rn(p.dx)).abs() <= (p.dy - rn(p.dy)).abs() ? Offset(rn(p.dx), p.dy) : Offset(p.dx, rn(p.dy));
    final a = snap(toGrid(from)), b = snap(toGrid(to));
    final g = <Offset>[a];
    if (onV(a)) {
      if (onV(b)) {
        if ((a.dx - b.dx).abs() > 1) {
          final ym = rn(b.dy);
          g
            ..add(Offset(a.dx, ym))
            ..add(Offset(b.dx, ym));
        }
      } else {
        g.add(Offset(a.dx, b.dy));
      }
    } else {
      if (onV(b)) {
        g.add(Offset(b.dx, a.dy));
      } else if ((a.dy - b.dy).abs() > 1) {
        final xm = rn(b.dx);
        g
          ..add(Offset(xm, a.dy))
          ..add(Offset(xm, b.dy));
      }
    }
    g.add(b);
    final out = <Offset>[];
    for (final p in [...g.map(fromGrid), to]) {
      if (out.isEmpty || (out.last - p).distance > 0.5) out.add(p);
    }
    return out;
  }

  List<Offset> roadPath(Offset from, Offset to) =>
      roads[_key(from, to)] ?? (realRoads ? [to] : gridPath(from, to));

  /// Walk [b] to [to] along the streets, arriving after about [secs].
  void walk(_Bot b, Offset to, double secs) {
    final p = roadPath(b.pos, to);
    var len = 0.0;
    var prev = b.pos;
    for (final q in p) {
      len += (q - prev).distance;
      prev = q;
    }
    b.go(p, speed: max(12.0, len / secs));
  }

  /// Nearest point on a real walkable street, or null.
  Future<Offset?> nearestStreet(Offset m) async {
    try {
      final ll = toLatLng(m);
      final url = Uri.parse('https://routing.openstreetmap.de/routed-foot/nearest/v1/foot/${ll.longitude},${ll.latitude}');
      final res = await http.get(url, headers: {'User-Agent': 'HUNT-app'}).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final loc = ((j['waypoints'] as List).first as Map<String, dynamic>)['location'] as List;
      return toMetres(LatLng((loc[1] as num).toDouble(), (loc[0] as num).toDouble()));
    } catch (_) {
      return null;
    }
  }

  /// On the real map: move every hiding spot onto a nearby street, then
  /// fetch short walking routes between them. Long detours are dropped.
  Future<void> fetchRoads() async {
    // 1. snap targets to streets (only small moves that keep the story:
    //    who is inside or outside the zone stays the same)
    final targets = <Offset>{
      for (final l in _plan.values)
        for (final m in l) m.$2
    };
    final snapped = <Offset, Offset>{};
    await Future.wait(targets.map((t) async {
      final s = await nearestStreet(t);
      if (s == null || (s - t).distance > 45) return;
      final d0 = t.distance, d1 = s.distance;
      if (d0 < 170 && d1 > 160) return; // must stay inside the small zone
      if (d0 > 170 && d1 < 182) return; // Riya must stay outside it
      if (d0 < 260 && d1 > 248) return; // everyone inside the big zone
      snapped[t] = s;
    }));
    if (!mounted || snapped.isEmpty) return;
    for (final e in plan.entries) {
      e.value.setAll(0, [for (final m in e.value) (m.$1, snapped[m.$2] ?? m.$2, m.$3)]);
    }
    // Zoya tags Riya where Riya stops
    final riyaEnd = plan[6]!.firstWhere((m) => m.$1 == 1).$2;
    plan[6] = [for (final m in plan[6]!) m.$1 == 5 ? (5, riyaEnd + const Offset(-6, 4), m.$3) : m];
    // 2. routes between the snapped spots
    final pos = [for (final b in bots) b.home];
    final jobs = <Future<void>>[];
    for (final n in [1, 2, 4, 5, 6]) {
      for (final m in plan[n]!) {
        final from = pos[m.$1], to = m.$2;
        pos[m.$1] = to;
        jobs.add(WalkRoute.find(toLatLng(from), toLatLng(to)).then((r) {
          if (r.straight || r.points.length < 3) return;
          final straight = (to - from).distance;
          if (r.metres > straight * 1.6 + 60) return; // a big detour looks silly: walk straight instead
          final pts = [for (final p in r.points.skip(1)) toMetres(p)];
          pts.add(to);
          roads[_key(from, to)] = pts;
        }).catchError((_) {}));
      }
    }
    await Future.wait(jobs);
    if (mounted) realRoads = roads.isNotEmpty;
  }

  // ------------------------------------------------------------ helpers

  double get ppm => pow(2, zoom) * 256 / (40075016.686 * cos(centre.latitude * pi / 180));

  Offset toScreen(Offset m) =>
      Offset(screen.width / 2 + (m.dx - cam.dx) * ppm, screen.height / 2 - (m.dy - cam.dy) * ppm);

  LatLng toLatLng(Offset m) => LatLng(
        centre.latitude + m.dy / 111320,
        centre.longitude + m.dx / (111320 * cos(centre.latitude * pi / 180)),
      );

  bool once(String k, double at) {
    final key = '$step/$k';
    if (st >= at && !fired.contains(key)) {
      fired.add(key);
      return true;
    }
    return false;
  }

  void moveCam(Offset to, double z, double dur, {double delay = 0}) {
    camA = cam;
    zoomA = zoom;
    camB = to;
    zoomB = z;
    camAt = now + delay;
    camDur = dur;
  }

  void setRadius(double r, double dur) {
    rA = radius;
    rB = r;
    rAt = now;
    rDur = dur;
  }

  void flashIt(String text, Color c) {
    flash = text;
    flashAt = now;
    flashColor = c;
  }

  void bannerIt(IconData icon, String title, String sub, Color c) {
    banner = (icon, title, sub, c);
    bannerAt = now;
  }

  void shake(double amp) {
    shakeAt = now;
    shakeAmp = amp;
  }

  double waveFront(_Wave w) => w.maxM * Curves.easeOutCubic.transform(((now - w.t0) / 1.7).clamp(0.0, 1.0));

  // ------------------------------------------------------------ steps

  void goTo(int n) {
    step = n;
    stepAt = now;
    flash = '';
    banner = null;
    final c = _cams[n]!;
    if (n == -1) {
      moveCam(c.$1, c.$2, 2.8, delay: 0.35);
    } else {
      moveCam(c.$1, c.$2, n == 6 ? 1.6 : 1.1);
    }
    enter(n);
  }

  void next() {
    if (done) return;
    HapticFeedback.selectionClick();
    goTo(step + 1);
  }

  /// State every step needs right away (so fast taps never skip anything).
  void enter(int n) {
    // finish any walk from the last step
    for (final b in bots) {
      if (b.path.isNotEmpty) {
        b.pos = b.path.last;
        b.path.clear();
      }
    }
    for (final m in plan[n] ?? const <(int, Offset, double)>[]) {
      walk(bots[m.$1], m.$2, m.$3);
    }
    switch (n) {
      case 0:
        drawAt = now + 0.15;
        radius = rA = rB = 260;
        for (var i = 0; i < bots.length; i++) {
          bots[i].popAt = now + 0.95 + i * 0.11;
        }
      case 1:
        if (drawAt > now) drawAt = now - 5;
        for (final b in bots) {
          if (b.popAt < 0 || b.popAt > now) b.popAt = now - 2;
        }
        head = 180;
      case 2:
        released = true;
        head = 0;
        wipeAt = now;
        ping = 120;
      case 3:
        ping = 120;
        for (final h in hiders) {
          h.ghost = h.pos;
          h.ghostShow = -1;
        }
        waves
          ..clear()
          ..add(_Wave(arjun.pos, now, 430))
          ..add(_Wave(zoya.pos, now + 0.08, 430));
      case 4:
        for (final h in hiders) {
          if (h.ghostShow < 0) h.ghostShow = now - 1;
        }
      case 5:
        setRadius(170, 2.2);
        outsideSince = -9.0;
      case 6:
        if (!riyaLive) {
          riyaLive = true;
          radius = rA = rB = 170;
        }
        scanAt = -9.0;
      case 7:
        riya.tagged = true;
        for (final b in hunters) {
          b.path.clear();
        }
        left = 0;
      default:
        break;
    }
  }

  void restart() {
    HapticFeedback.selectionClick();
    for (final b in bots) {
      b
        ..pos = b.home
        ..path.clear()
        ..trail.clear()
        ..ghost = null
        ..ghostShow = -1
        ..tagged = false
        ..popAt = -1;
    }
    fired.clear();
    waves.clear();
    confetti.clear();
    released = false;
    riyaLive = false;
    outsideSince = scanAt = questionAt = resultsAt = wipeAt = -9.0;
    head = 180;
    left = 1800;
    ping = 120;
    banner = null;
    flash = '';
    radius = rA = rB = 260;
    drawAt = 1e9;
    goTo(0);
  }

  // ------------------------------------------------------------ the clock

  void _tick(Duration d) {
    final t = d.inMicroseconds / 1e6;
    final dt = (t - lastT).clamp(0.0, 0.1);
    lastT = t;
    now = t;
    frame++;

    final cp = ((now - camAt) / camDur).clamp(0.0, 1.0);
    final ce = Curves.easeInOutCubic.transform(cp);
    cam = Offset.lerp(camA, camB, ce)!;
    zoom = zoomA + (zoomB - zoomA) * ce;
    final rp = ((now - rAt) / rDur).clamp(0.0, 1.0);
    radius = rA + (rB - rA) * Curves.easeInOutCubic.transform(rp);

    for (final b in bots) {
      if (b.tagged) continue;
      if (b.path.isNotEmpty) {
        // walk this frame's distance, possibly past several path points
        var len = b.speed * 1.15 * b.ease * dt;
        while (len > 0 && b.path.isNotEmpty) {
          final v = b.path.first - b.pos;
          final dist = v.distance;
          if (dist <= len) {
            b.pos = b.path.removeAt(0);
            len -= dist;
            b.moved += dist;
          } else {
            b.pos += v / dist * len;
            b.moved += len;
            len = 0;
          }
        }
        b.trailT += dt;
        if (b.trailT > 0.07) {
          b.trailT = 0;
          b.trail.add(b.pos);
          if (b.trail.length > 30) b.trail.removeAt(0);
        }
      } else if (b.trail.isNotEmpty && frame % 2 == 0) {
        b.trail.removeAt(0);
      }
    }

    _script(dt);
    confettiStep(confetti, dt);
    waves.removeWhere((w) => now - w.t0 > 2.6);

    if (widget.tiles && ((cam - lastCam).distance > 0.05 || (zoom - lastZoom).abs() > 0.0005)) {
      try {
        map.move(toLatLng(cam), zoom);
        lastCam = cam;
        lastZoom = zoom;
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  void _script(double dt) {
    switch (step) {
      case -1:
        if (once('auto', 3.5)) goTo(0);
      case 0:
        if (once('draw', 0.15)) HapticFeedback.lightImpact();
        if (once('pop', 0.95)) HapticFeedback.selectionClick();
      case 1:
        head = max(0.0, 180 - st / 4.4 * 180);
        final beat = (head / 30).ceil();
        if (beat != lastBeat) {
          lastBeat = beat;
          if (head > 0) HapticFeedback.selectionClick();
        }
        if (once('go', 4.45)) {
          released = true;
          flashIt('GO!', Colors.white);
          shake(9);
          bannerIt(Icons.campaign_rounded, 'Hunters are out!', 'The head start is over', DarkColors.danger);
          HapticFeedback.heavyImpact();
        }
      case 2:
        ping = max(4.0, 120 - st * 34);
      case 3:
        if (once('ping', 0)) {
          flashIt('PING', DarkColors.hunter);
          bannerIt(Icons.my_location_rounded, 'PING · 4 hiders spotted', 'Here is where everyone is right now', DarkColors.hunter);
          HapticFeedback.heavyImpact();
        }
        for (final h in hiders) {
          if (h.ghost == null || h.ghostShow >= 0) continue;
          for (final w in waves) {
            if (now >= w.t0 && waveFront(w) >= (h.ghost! - w.at).distance) {
              h.ghostShow = now;
              HapticFeedback.lightImpact();
              break;
            }
          }
        }
        ping = max(0.0, 120 - st * 6);
      case 4:
        ping = max(0.0, 108 - st * 6);
        if (!fired.contains('4/q') && arjun.path.isEmpty && st > 0.5) {
          fired.add('4/q');
          questionAt = now;
          bannerIt(Icons.help_outline_rounded, 'Nobody here...', 'Kabir moved after the ping', DarkColors.muted);
          HapticFeedback.mediumImpact();
        }
      case 5:
        ping = max(0.0, 80 - st * 6);
        if (once('shrink', 0.15)) {
          bannerIt(Icons.radio_button_checked, 'The zone is shrinking', 'Get back inside, fast', DarkColors.danger);
          HapticFeedback.mediumImpact();
        }
        if (outsideSince < 0 && st > 0.4 && riya.pos.distance > radius + 3) outsideSince = now;
        if (outsideSince > 0 && !riyaLive && now - outsideSince > 2.4) {
          riyaLive = true;
          flashIt('EXPOSED', DarkColors.danger);
          shake(8);
          bannerIt(Icons.warning_amber_rounded, 'Riya is outside the zone', 'Hunters can see her live', DarkColors.danger);
          HapticFeedback.heavyImpact();
        }
      case 6:
        ping = max(0.0, 60 - st * 6);
        if (!riya.tagged && scanAt < 0) {
          if (((zoya.pos - riya.pos).distance < 16 || zoya.path.isEmpty) && st > 0.6) {
            scanAt = now;
            for (final b in bots) {
              b.path.clear();
            }
            HapticFeedback.mediumImpact();
          }
        }
        if (scanAt > 0 && !riya.tagged && now - scanAt > 1.3) {
          riya.tagged = true;
          flashIt('CAUGHT!', DarkColors.danger);
          shake(12);
          confetti.addAll(confettiBurst(toScreen(riya.pos), count: 70, seed: 7, power: 0.8));
          bannerIt(Icons.gps_fixed_rounded, 'Zoya tagged Riya', '3 hiders still free', DarkColors.danger);
          HapticFeedback.heavyImpact();
        }
      case 7:
        if (once('up', 0.05)) {
          flashIt('TIME\'S UP', Colors.white);
          shake(6);
          HapticFeedback.heavyImpact();
        }
        if (once('res', 1.15)) {
          resultsAt = now;
          confetti.addAll(confettiBurst(Offset(screen.width / 2, screen.height * 0.42), count: 130, seed: 3));
          HapticFeedback.mediumImpact();
        }
      default:
        break;
    }
    if (released && step < 7) left = max(0.0, left - dt * 40);
  }

  // ------------------------------------------------------------ build

  String mmss(double sec) {
    final s = sec.ceil().clamp(0, 99999);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  Offset get shakeOffset {
    final f = now - shakeAt;
    if (f < 0 || f > 0.45) return Offset.zero;
    final a = shakeAmp * (1 - f / 0.45);
    return Offset(sin(now * 90) * a, cos(now * 77) * a * 0.6);
  }

  Widget _pin(_Bot b, Offset m, {String tag = 'live', String? sub, Color? ring, bool faded = false, bool glow = false, double scale = 1, double size = 30}) {
    final p = toScreen(m);
    final h = MapPin.h(size);
    return Positioned(
      key: ValueKey('${b.name}-$tag'),
      left: p.dx - MapPin.width / 2,
      top: p.dy - h,
      width: MapPin.width,
      height: h,
      child: Transform.scale(
        scale: scale,
        alignment: Alignment.bottomCenter,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: RepaintBoundary(
            child: MapPin(
            name: b.name,
            photo: b.photo,
            sub: sub,
            ring: ring ?? (b.hunter ? DarkColors.danger : DarkColors.hider),
            faded: faded,
            glow: glow,
            size: size,
          ),
          ),
        ),
      ),
    );
  }

  double popScale(double at, {double dur = 0.45}) {
    if (at < 0) return 0;
    final f = ((now - at) / dur).clamp(0.0, 1.0);
    return Curves.easeOutBack.transform(f);
  }

  List<Widget> _pins() {
    final out = <(double, Widget)>[];
    void add(Offset m, Widget w) => out.add((toScreen(m).dy, w));

    // ghosts: where the ping saw each hider
    if (step >= 3 && step <= 6) {
      for (final h in hiders) {
        if (h.ghost == null || h.ghostShow < 0) continue;
        final fresh = step == 3;
        final nobody = h == kabir && questionAt > 0;
        add(
            h.ghost!,
            _pin(h, h.ghost!,
                tag: 'ghost',
                sub: fresh ? 'just now' : (nobody ? 'nobody here' : '1 min ago'),
                faded: !fresh,
                scale: popScale(h.ghostShow)));
      }
    }
    // hiders themselves
    for (final h in hiders) {
      if (step == -1) continue;
      final popped = h.popAt >= 0 && now >= h.popAt;
      if (!popped && step == 0) continue;
      if (h == me) {
        add(h.pos, _pin(h, h.pos, sub: hunterView ? 'hidden' : null, ring: DarkColors.hunter, glow: !hunterView, scale: step == 0 ? popScale(h.popAt) : 1));
        continue;
      }
      if (h == riya && (riyaLive || riya.tagged) && step >= 5) {
        add(h.pos, _pin(h, h.pos, sub: h.tagged ? 'tagged' : 'LIVE', ring: h.tagged ? DarkColors.muted : DarkColors.danger, glow: !h.tagged, faded: h.tagged));
        continue;
      }
      if (h == riya && step == 5 && outsideSince > 0) {
        // not visible to hunters yet: shown faded so you can follow the countdown
        add(h.pos, _pin(h, h.pos, sub: 'outside!', ring: DarkColors.danger, faded: true));
        continue;
      }
      if (hunterView) {
        // tutorial hint: where Kabir really is
        if (step == 4 && h == kabir && questionAt > 0) {
          add(h.pos, _pin(h, h.pos, tag: 'hint', sub: 'really here', faded: true));
        }
        continue;
      }
      add(h.pos, _pin(h, h.pos, sub: h.tagged ? 'tagged' : null, ring: h.tagged ? DarkColors.muted : null, faded: h.tagged, scale: step == 0 ? popScale(h.popAt) : 1));
    }
    // hunters
    for (final b in hunters) {
      if (step == -1) continue;
      final popped = b.popAt >= 0 && now >= b.popAt;
      if (!popped && step == 0) continue;
      add(b.pos, _pin(b, b.pos, sub: released ? 'hunter' : null, ring: DarkColors.danger, scale: step == 0 ? popScale(b.popAt) : 1));
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final o in out) o.$2];
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: const Color(0xFF0D0E11),
        body: LayoutBuilder(builder: (context, box) {
          screen = box.biggest;
          final pad = MediaQuery.of(context).padding;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (step == -1) {
                goTo(0);
              } else if (!done) {
                next();
              }
            },
            child: Stack(children: [
              // ---- the world (shakes)
              Transform.translate(
                offset: shakeOffset,
                child: Stack(children: [
                  Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _CityPainter(this)))),
                  if (widget.tiles)
                    Positioned.fill(child: RepaintBoundary(child: mapLayer ??= IgnorePointer(child: FlutterMap(
                          mapController: map,
                          options: MapOptions(
                            initialCenter: toLatLng(cam),
                            initialZoom: zoom,
                            backgroundColor: Colors.transparent,
                            interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.learnandearn.hunt',
                              tileBuilder: (context, widget, tile) => ColorFiltered(
                                colorFilter: const ColorFilter.matrix([
                                  0.33, 0.45, 0.12, 0, 6, //
                                  0.33, 0.45, 0.12, 0, 8, //
                                  0.33, 0.45, 0.12, 0, 12, //
                                  0, 0, 0, 1, 0,
                                ]),
                                child: darkModeTileBuilder(context, widget, tile),
                              ),
                            ),
                          ],
                        )))),
                  Positioned.fill(child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _FxPainter(this))))),
                  ..._pins(),
                  if (step == 4 && questionAt > 0) _question(),
                ]),
              ),
              // soft dark edges so the HUD and the card read well
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xCC000000), Color(0x00000000), Color(0x00000000), Color(0xE6000000)],
                      stops: [0, 0.26, 0.56, 1],
                    ),
                  ),
                  child: SizedBox.expand(),
                ),
              ),
              if (step == 2) _wipe(),
              if (step == -1) _intro(),
              // ---- HUD
              Positioned(
                left: 14,
                right: 14,
                top: pad.top + 8,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 400),
                  opacity: step == -1 ? 0 : 1,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _progress(),
                    const SizedBox(height: 8),
                    _hud(),
                    const SizedBox(height: 8),
                    _viewPill(),
                  ]),
                ),
              ),
              if (banner != null && now - bannerAt < 2.7) _banner(pad.top + 184),
              if (scanAt > 0 && step == 6) _scanner(),
              if (flash.isNotEmpty && now - flashAt < 1.25) _flash(),
              Align(alignment: Alignment.bottomCenter, child: SafeArea(child: _card())),
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: ConfettiPainter(confetti, frame)))),
            ]),
          );
        }),
      ),
    );
  }

  // ------------------------------------------------------------ pieces

  Widget _intro() {
    final a = Curves.easeOut.transform((st / 0.6).clamp(0.0, 1.0)) * (1 - ((st - 2.6) / 0.6).clamp(0.0, 1.0));
    return IgnorePointer(
      child: Opacity(
        opacity: a,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Transform.scale(
              scale: 0.85 + 0.15 * Curves.easeOutBack.transform((st / 0.7).clamp(0.0, 1.0)),
              child: Image.asset('assets/logo.png', height: 74),
            ),
            const SizedBox(height: 18),
            Text('HUNT',
                style: display(54, color: Colors.white, weight: FontWeight.w900, letterSpacing: 10, shadows: const [
                  Shadow(color: Colors.black, blurRadius: 24),
                ])),
            const SizedBox(height: 10),
            const Text('Hide and seek. On real streets.',
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700, shadows: [Shadow(color: Colors.black, blurRadius: 12)])),
            const SizedBox(height: 26),
            Opacity(
              opacity: (0.4 + 0.6 * (0.5 + 0.5 * sin(now * 4))).clamp(0.0, 1.0),
              child: const Text('Tap to start', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _progress() => Container(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        decoration: BoxDecoration(color: Colors.black.withOpacity(0.55), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (var i = 0; i < 8; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: i < step ? 1.0 : (i == step ? (st / 3.2).clamp(0.08, 1.0) : 0.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: i == step ? DarkColors.hunter : Colors.white,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          TextButton(
            onPressed: () => widget.onDone != null ? widget.onDone!() : Navigator.pop(context),
            child: Text(done ? 'Done' : 'Skip', style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
          ),
        ]),
      );

  Widget _hud() {
    final headPhase = step <= 1;
    final pingFrac = step < 2 ? 0.0 : 1 - (ping / 120).clamp(0.0, 1.0);
    final pingNow = step == 3 && st < 1.6;
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: IntrinsicHeight(
        child: Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(headPhase ? 'HEAD START' : 'TIME LEFT',
                    style: const TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
                const SizedBox(height: 4),
                Text(headPhase ? mmss(head) : mmss(left),
                    style: display(28,
                        color: headPhase && head < 31 && step == 1 ? DarkColors.danger : Colors.white,
                        weight: FontWeight.w800,
                        height: 1.05)),
              ]),
            ),
          ),
          Container(width: 1, color: Colors.white12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(children: [
                SizedBox(
                  width: 42,
                  height: 42,
                  child: CustomPaint(
                    painter: _RingPainter(pingNow ? 1.0 : pingFrac, pingNow ? DarkColors.hunter : DarkColors.hunter.withOpacity(0.9), pingNow ? (0.5 + 0.5 * sin(now * 14)) : 0.0),
                    child: Center(child: Icon(Icons.my_location_rounded, size: 18, color: pingNow ? DarkColors.hunter : Colors.white70)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Text('NEXT PING',
                        style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
                    const SizedBox(height: 2),
                    Text(step < 2 ? '--:--' : (pingNow ? 'NOW' : mmss(ping)),
                        style: display(17, color: pingNow ? DarkColors.hunter : Colors.white, weight: FontWeight.w800)),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _viewPill() {
    final show = hunterView;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: show ? 1 : 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.7),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: DarkColors.danger.withOpacity(0.7)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: DarkColors.danger.withOpacity(0.5 + 0.5 * (0.5 + 0.5 * sin(now * 6))),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          const Text('HUNTERS\' VIEW', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
          if (step == 2) ...[
            const SizedBox(width: 8),
            const Text('· 0 hiders visible', style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w800)),
          ],
        ]),
      ),
    );
  }

  Widget _banner(double top) {
    final b = banner!;
    final f = now - bannerAt;
    final inP = Curves.easeOutBack.transform((f / 0.35).clamp(0.0, 1.0));
    final outP = ((f - 2.3) / 0.4).clamp(0.0, 1.0);
    return Positioned(
      left: 16,
      right: 16,
      top: top,
      child: IgnorePointer(
        child: Opacity(
          opacity: (inP * (1 - outP)).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, -24 * (1 - inP) - 16 * outP),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
              decoration: BoxDecoration(
                color: const Color(0xF2111216),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: b.$4.withOpacity(0.7)),
                boxShadow: [BoxShadow(color: b.$4.withOpacity(0.25), blurRadius: 22)],
              ),
              child: Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: b.$4.withOpacity(0.18), shape: BoxShape.circle),
                  child: Icon(b.$1, color: b.$4, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(b.$2, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                    Text(b.$3, style: const TextStyle(color: Colors.white60, fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _flash() {
    final f = (now - flashAt) / 1.25;
    final scale = f < 0.18 ? 0.4 + f / 0.18 * 0.75 : 1.15 - (f - 0.18) * 0.18;
    final op = (f < 0.7 ? 1.0 : 1 - (f - 0.7) / 0.3).clamp(0.0, 1.0);
    return IgnorePointer(
      child: Center(
        child: Opacity(
          opacity: op,
          child: Transform.scale(
            scale: scale,
            child: Text(flash,
                textAlign: TextAlign.center,
                style: display(flash.length > 6 ? 40 : 54, color: flashColor, weight: FontWeight.w900, letterSpacing: 2, shadows: [
                  Shadow(blurRadius: 30, color: flashColor == Colors.white ? Colors.black : flashColor.withOpacity(0.8)),
                  const Shadow(blurRadius: 6, color: Colors.black, offset: Offset(0, 3)),
                ])),
          ),
        ),
      ),
    );
  }

  Widget _wipe() {
    final f = now - wipeAt;
    if (f < 0 || f > 1.25) return const SizedBox.shrink();
    final dark = f < 0.25 ? f / 0.25 : (1 - (f - 0.25) / 1.0).clamp(0.0, 1.0);
    final lineY = screen.height * Curves.easeInOut.transform(((f - 0.15) / 0.8).clamp(0.0, 1.0));
    return IgnorePointer(
      child: Stack(children: [
        Positioned.fill(child: ColoredBox(color: Colors.black.withOpacity(0.78 * dark))),
        Positioned(
          left: 0,
          right: 0,
          top: lineY - 1,
          height: 3,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: DarkColors.danger,
              boxShadow: [BoxShadow(color: DarkColors.danger.withOpacity(0.9), blurRadius: 18, spreadRadius: 2)],
            ),
          ),
        ),
        Center(
          child: Opacity(
            opacity: dark.clamp(0.0, 1.0),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.visibility_rounded, color: DarkColors.danger, size: 40),
              const SizedBox(height: 10),
              Text('HUNTERS\' VIEW', style: display(24, color: Colors.white, weight: FontWeight.w900, letterSpacing: 2)),
              const SizedBox(height: 6),
              const Text('This is all they can see', style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _question() {
    final p = toScreen(arjun.pos);
    final s = Curves.elasticOut.transform(((now - questionAt) / 0.8).clamp(0.0, 1.0));
    return Positioned(
      left: p.dx + 6,
      top: p.dy - MapPin.h(30) - 30,
      child: IgnorePointer(
        child: Transform.scale(
          scale: s,
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 8)],
            ),
            child: Text('?', style: display(18, color: const Color(0xFF111111), weight: FontWeight.w900)),
          ),
        ),
      ),
    );
  }

  Widget _scanner() {
    final f = now - scanAt;
    final ok = f > 1.3;
    final inP = Curves.easeOutBack.transform((f / 0.3).clamp(0.0, 1.0));
    final outP = ((f - 1.9) / 0.4).clamp(0.0, 1.0);
    if (outP >= 1) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: Opacity(
          opacity: (1 - outP).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.7 + 0.3 * inP,
            child: Container(
              width: 210,
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              decoration: BoxDecoration(
                color: const Color(0xF2101114),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: (ok ? DarkColors.danger : Colors.white).withOpacity(0.6)),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: 140,
                  height: 140,
                  child: CustomPaint(
                    painter: _ScanPainter(ok ? 1 : (f / 1.3).clamp(0.0, 1.0), ok),
                    child: Center(
                      child: ok
                          ? Transform.scale(
                              scale: Curves.elasticOut.transform(((f - 1.3) / 0.5).clamp(0.0, 1.0)),
                              child: const Icon(Icons.check_circle_rounded, color: DarkColors.danger, size: 64),
                            )
                          : const Icon(Icons.qr_code_2_rounded, color: Colors.white70, size: 96),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(ok ? 'Riya is out!' : 'Scanning Riya\'s QR...',
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card() {
    final Widget body;
    if (step == -1) {
      body = const SizedBox(key: ValueKey('none'), height: 0);
    } else if (done) {
      body = _results();
    } else {
      final s = _steps[step];
      final n = max(0, min(s.$2.length, ((st - 0.12) / 0.024).floor()));
      final bodyOp = ((st - 0.3) / 0.35).clamp(0.0, 1.0);
      body = Column(
        key: ValueKey(step),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.$1, style: const TextStyle(color: DarkColors.hunter, fontSize: 12, letterSpacing: 2.2, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Stack(children: [
            // keeps the height steady while the title types out
            Opacity(opacity: 0, child: Text(s.$2, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, height: 1.1))),
            Text(s.$2.substring(0, n), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, height: 1.1, color: Colors.white)),
          ]),
          const SizedBox(height: 8),
          Opacity(
            opacity: bodyOp,
            child: Text(s.$3, style: const TextStyle(color: Colors.white70, fontSize: 15.5, height: 1.4, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Opacity(
              opacity: (0.45 + 0.55 * (0.5 + 0.5 * sin(now * 4))).clamp(0.0, 1.0),
              child: const Icon(Icons.touch_app_rounded, size: 18, color: Colors.white54),
            ),
            const SizedBox(width: 6),
            const Text('Tap anywhere to continue', style: TextStyle(color: Colors.white54, fontSize: 12.5, fontWeight: FontWeight.w800)),
          ]),
        ],
      );
    }
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      child: step == -1
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              decoration: BoxDecoration(
                color: const Color(0xF0121317),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
                boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 30, offset: Offset(0, -4))],
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.15), end: Offset.zero)
                        .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                    child: c,
                  ),
                ),
                layoutBuilder: (cur, prev) => Stack(alignment: Alignment.bottomLeft, children: [...prev, if (cur != null) cur]),
                child: body,
              ),
            ),
    );
  }

  Widget _results() {
    final xpF = resultsAt < 0 ? 0.0 : Curves.easeOutCubic.transform(((now - resultsAt) / 1.3).clamp(0.0, 1.0));
    final xp = (xpF * 120).round();
    Widget who(_Bot b) {
      final out = b.tagged;
      return Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 54,
          height: 54,
          child: Stack(clipBehavior: Clip.none, children: [
            Opacity(opacity: out ? 0.45 : 1, child: Avatar(b.name[0], photo: b.photo, size: 54, color: Colors.white, bg: DarkColors.raised)),
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: out ? DarkColors.danger : const Color(0xFF3DD68C),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF121317), width: 2),
                ),
                child: Icon(out ? Icons.close_rounded : Icons.check_rounded, size: 13, color: Colors.white),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 6),
        Text(b.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: out ? Colors.white54 : Colors.white)),
      ]);
    }

    return Column(
      key: const ValueKey('results'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          const Expanded(
            child: Text('TIME\'S UP', style: TextStyle(color: DarkColors.hunter, fontSize: 12, letterSpacing: 2.2, fontWeight: FontWeight.w900)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: const Color(0x223DD68C), borderRadius: BorderRadius.circular(12)),
            child: Text('+$xp XP', style: display(14, color: const Color(0xFF3DD68C), weight: FontWeight.w800)),
          ),
        ]),
        const SizedBox(height: 6),
        const Text('Hiders win!', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.05, color: Colors.white)),
        const SizedBox(height: 4),
        const Text('Three of you stayed free until the end. Riya got tagged.',
            style: TextStyle(color: Colors.white70, fontSize: 14.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [for (final h in hiders) who(h)]),
        const SizedBox(height: 16),
        if (widget.onDone != null) ...[
          GlowButton(label: 'Let\'s play', icon: Icons.arrow_forward_rounded, height: 54, onTap: widget.onDone),
        ] else ...[
          GlowButton(label: 'Host a game', icon: Icons.add_location_alt_rounded, height: 54, onTap: () => Navigator.pop(context, 'host')),
          const SizedBox(height: 8),
          SizedBox(
            height: 50,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white24),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(fontFamily: huntFont, fontSize: 16, fontWeight: FontWeight.w900),
              ),
              onPressed: () => Navigator.pop(context, 'join'),
              child: const Text('Join with a code'),
            ),
          ),
        ],
        TextButton.icon(
          onPressed: restart,
          icon: const Icon(Icons.replay_rounded, size: 18, color: Colors.white54),
          label: const Text('Watch again', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- painters

/// A made-up night city under everything (also shows while real tiles load).
class _CityPainter extends CustomPainter {
  final _DemoScreenState s;
  final Offset cam;
  final double zoom;
  _CityPainter(this.s)
      : cam = s.cam,
        zoom = s.zoom;

  static double _h(int a, int b) {
    final x = sin(a * 127.1 + b * 311.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF121317));
    final ppm = s.ppm;
    const cell = 95.0; // metres
    final origin = s.toScreen(Offset.zero);
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(_DemoScreenState.cityTurn);
    // visible range in street-grid metres, with margin for the turn
    final spanX = size.width / ppm * 0.8 + cell * 2;
    final spanY = size.height / ppm * 0.8 + cell * 2;
    final gc = _DemoScreenState.toGrid(s.cam);
    final cx = gc.dx, cy = gc.dy;
    final i0 = ((cx - spanX) / cell).floor(), i1 = ((cx + spanX) / cell).ceil();
    final j0 = ((cy - spanY) / cell).floor(), j1 = ((cy + spanY) / cell).ceil();
    final block = Paint();
    for (var i = i0; i <= i1; i++) {
      for (var j = j0; j <= j1; j++) {
        final h = _h(i, j);
        final x = i * cell * ppm, y = -(j * cell) * ppm;
        final road = (i % 3 == 0 ? 11.0 : 7.0) * ppm, roadV = (j % 3 == 0 ? 11.0 : 7.0) * ppm;
        final r = Rect.fromLTWH(x + road, y - cell * ppm + roadV, cell * ppm - road * 2, cell * ppm - roadV * 2);
        // (block spans street lines i..i+1 and j..j+1)
        if (r.width <= 0 || r.height <= 0) continue;
        block.color = h < 0.1
            ? const Color(0xFF14221A) // park
            : (h < 0.16 ? const Color(0xFF111C26) : Color.lerp(const Color(0xFF17181C), const Color(0xFF1C1D22), h)!);
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(3 * ppm.clamp(0.3, 1.0))), block);
        // little buildings inside larger blocks when zoomed in
        if (ppm > 0.4 && h >= 0.16) {
          final b = Paint()..color = const Color(0xFF1F2026);
          final w = r.width / 2 - 2, hh = r.height / 2 - 2;
          if (h > 0.5) canvas.drawRect(Rect.fromLTWH(r.left + 2, r.top + 2, w, hh), b);
          if (h > 0.35 && h < 0.8) canvas.drawRect(Rect.fromLTWH(r.left + w + 2, r.top + hh + 2, w - 2, hh - 2), b);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CityPainter o) => o.cam != cam || o.zoom != zoom;
}

/// Zone, trails, radar, sonar waves, routes and rings.
class _FxPainter extends CustomPainter {
  final _DemoScreenState s;
  _FxPainter(this.s);

  @override
  void paint(Canvas canvas, Size size) {
    final now = s.now;
    final ppm = s.ppm;
    final zc = s.toScreen(Offset.zero);
    final zr = s.radius * ppm;
    const accent = DarkColors.hunter;
    const red = DarkColors.danger;
    if (s.step == -1) return;

    // ---- zone
    final drawF = ((now - s.drawAt) / 1.1).clamp(0.0, 1.0);
    final riyaOut = s.step == 5 && s.outsideSince > 0 && !s.riyaLive;
    if (drawF > 0) {
      if (s.step >= 5) {
        final shrinkF = s.step == 5 ? ((now - s.rAt) / 0.6).clamp(0.0, 1.0) : 1.0;
        final outside = Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addOval(Rect.fromCircle(center: zc, radius: zr));
        canvas.drawPath(outside, Paint()..color = red.withOpacity(0.16 * shrinkF));
        // the old, bigger circle fading out
        if (s.step == 5 && now - s.rAt < 2.6) {
          canvas.drawCircle(zc, 260 * ppm, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = red.withOpacity(0.5 * (1 - ((now - s.rAt) / 2.6).clamp(0.0, 1.0))));
        }
      }
      canvas.drawCircle(zc, zr, Paint()..color = accent.withOpacity(0.07 * drawF));
      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = riyaOut && (now * 3).floor().isEven ? red : accent;
      canvas.drawArc(Rect.fromCircle(center: zc, radius: zr), -pi / 2, 2 * pi * Curves.easeInOut.transform(drawF), false, border);
      if (drawF < 1) {
        final a = -pi / 2 + 2 * pi * Curves.easeInOut.transform(drawF);
        final head = zc + Offset(cos(a), sin(a)) * zr;
        canvas.drawCircle(head, 9, Paint()..color = accent.withOpacity(0.35));
        canvas.drawCircle(head, 4.5, Paint()..color = Colors.white);
      }
    }

    // ---- radar sweep in the hunters' view before the first ping
    if (s.step == 2) {
      final base = s.toScreen((s.arjun.pos + s.zoya.pos) / 2);
      final rr = 300 * ppm;
      final ang = now * 2.6;
      canvas.drawCircle(base, rr, Paint()
        ..shader = SweepGradient(
          colors: [red.withOpacity(0), red.withOpacity(0), red.withOpacity(0.28)],
          stops: const [0, 0.8, 1],
          transform: GradientRotation(ang - 2 * pi),
        ).createShader(Rect.fromCircle(center: base, radius: rr)));
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = red.withOpacity(0.25);
      for (final f in [1.0, 0.66, 0.33]) {
        canvas.drawCircle(base, rr * f, ring);
      }
      canvas.drawLine(base, base + Offset(cos(ang), sin(ang)) * rr, Paint()
        ..color = red.withOpacity(0.7)
        ..strokeWidth = 1.5);
    }

    // ---- trails
    for (final b in s.bots) {
      if (b.trail.length < 2 || b.tagged) continue;
      if (s.hunterView && !b.hunter && b != s.me && !(b == s.riya && s.riyaLive)) continue;
      final c = b.hunter ? red : (b == s.me ? accent : Colors.white);
      for (var i = 0; i < b.trail.length; i++) {
        final f = (i + 1) / b.trail.length;
        canvas.drawCircle(s.toScreen(b.trail[i]), 1.2 + 1.8 * f, Paint()..color = c.withOpacity(0.55 * f));
      }
    }

    // ---- sonar waves from the hunters (the ping)
    for (final w in s.waves) {
      final age = now - w.t0;
      if (age < 0) continue;
      final c = s.toScreen(w.at);
      for (var k = 0; k < 3; k++) {
        final p = ((age - k * 0.14) / 1.7).clamp(0.0, 1.0);
        if (p <= 0 || p >= 1) continue;
        final r = w.maxM * ppm * Curves.easeOutCubic.transform(p);
        if (k == 0) {
          canvas.drawCircle(c, r, Paint()
            ..shader = RadialGradient(
              colors: [accent.withOpacity(0), accent.withOpacity(0.0), accent.withOpacity(0.16 * (1 - p))],
              stops: const [0, 0.82, 1],
            ).createShader(Rect.fromCircle(center: c, radius: r)));
        }
        canvas.drawCircle(c, r, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (k == 0 ? 3.5 : 1.8) * (1 - p) + 0.5
          ..color = accent.withOpacity(0.9 * (1 - p)));
      }
    }

    // ---- ripples on fresh ping spots
    if (s.step == 3) {
      for (final h in s.hiders) {
        if (h.ghost == null || h.ghostShow < 0) continue;
        final c = s.toScreen(h.ghost!);
        for (var k = 0; k < 2; k++) {
          final p = (((now - h.ghostShow) / 1.4 + k * 0.5) % 1);
          canvas.drawCircle(c, 6 + p * 34, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white.withOpacity(0.7 * (1 - p)));
        }
      }
    }

    // ---- hint: the ghost and where Kabir really went
    if (s.step == 4 && s.questionAt > 0 && s.kabir.ghost != null) {
      _dashed(canvas, s.toScreen(s.kabir.ghost!), s.toScreen(s.kabir.pos), Colors.white.withOpacity(0.55), now * 30, 2);
    }

    // ---- exposure countdown ring around Riya
    if (s.step == 5 && s.outsideSince > 0 && !s.riyaLive) {
      final f = ((now - s.outsideSince) / 2.4).clamp(0.0, 1.0);
      final c = s.toScreen(s.riya.pos) + const Offset(0, -22);
      canvas.drawCircle(c, 30, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white12);
      canvas.drawArc(Rect.fromCircle(center: c, radius: 30), -pi / 2, 2 * pi * (1 - f), false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = red);
      final tp = TextPainter(
        text: TextSpan(
            text: '0:${(30 - f * 30).ceil().toString().padLeft(2, '0')}',
            style: const TextStyle(fontFamily: 'Unbounded', fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c + Offset(-tp.width / 2, -62));
    }

    // ---- live pulse on an exposed hider
    if (s.riyaLive && !s.riya.tagged && s.step >= 5) {
      final c = s.toScreen(s.riya.pos);
      for (var k = 0; k < 2; k++) {
        final p = ((now / 1.1 + k * 0.5) % 1);
        canvas.drawCircle(c, 8 + p * 46, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = red.withOpacity(0.8 * (1 - p)));
      }
    }

    // ---- the chase: marching routes from the hunters to Riya
    if (s.step == 6 && !s.riya.tagged && s.scanAt < 0) {
      for (final h in s.hunters) {
        if (h.path.isEmpty) continue;
        final pts = [h.pos, ...h.path];
        var phase = now * 60;
        for (var i = 0; i + 1 < pts.length; i++) {
          final a = s.toScreen(pts[i]), b = s.toScreen(pts[i + 1]);
          _dashed(canvas, a, b, red.withOpacity(0.9), phase, 3);
          phase -= (b - a).distance;
        }
      }
    }
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Color c, double phase, double w) {
    final d = b - a;
    final len = d.distance;
    if (len < 2) return;
    final dir = d / len;
    const dash = 10.0, gap = 8.0;
    final p = Paint()
      ..color = c
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    var x = -(phase % (dash + gap));
    while (x < len) {
      final s0 = max(0.0, x), s1 = min(len, x + dash);
      if (s1 > s0) canvas.drawLine(a + dir * s0, a + dir * s1, p);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_FxPainter o) => true;
}

class _RingPainter extends CustomPainter {
  final double f;
  final Color c;
  final double glow;
  _RingPainter(this.f, this.c, this.glow);

  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 3;
    if (glow > 0) canvas.drawCircle(o, r + 3, Paint()..color = c.withOpacity(0.35 * glow));
    canvas.drawCircle(o, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = Colors.white12);
    canvas.drawArc(Rect.fromCircle(center: o, radius: r), -pi / 2, 2 * pi * f.clamp(0.0, 1.0), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = c);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.f != f || o.glow != glow;
}

class _ScanPainter extends CustomPainter {
  final double f;
  final bool ok;
  _ScanPainter(this.f, this.ok);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final p = Paint()
      ..color = ok ? DarkColors.danger : Colors.white
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 24.0;
    for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
      final sx = c.dx == 0 ? 1.0 : -1.0, sy = c.dy == 0 ? 1.0 : -1.0;
      canvas.drawLine(c, c + Offset(sx * l, 0), p);
      canvas.drawLine(c, c + Offset(0, sy * l), p);
    }
    if (!ok) {
      final y = size.height * (0.5 + 0.45 * sin(f * pi * 3));
      canvas.drawLine(Offset(8, y), Offset(size.width - 8, y), Paint()
        ..color = DarkColors.hunter
        ..strokeWidth = 3
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    }
  }

  @override
  bool shouldRepaint(_ScanPainter o) => o.f != f || o.ok != ok;
}
