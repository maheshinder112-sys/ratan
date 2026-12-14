import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../prefs.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// A pretend round on a real map with made-up players. Nothing is shared.
/// Returns 'host' or 'join' if the player taps one of the end buttons.
class DemoScreen extends StatefulWidget {
  /// First-run mode: ends with "Continue" instead of Host / Join.
  final VoidCallback? onDone;
  const DemoScreen({super.key, this.onDone});
  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _Bot {
  final String name;
  final String photo;
  final bool hunter;
  final Offset home;
  Offset pos, target;
  Offset? ghost; // where the last ping saw them
  bool tagged = false;
  _Bot(this.name, this.photo, this.hunter, this.home)
      : pos = home,
        target = home;
}

const _steps = [
  ('THE ZONE', 'First, the circle.', 'The host draws the play area. Every round happens inside it, on your own streets.'),
  ('HEAD START', 'Hiders get 3 minutes.', 'Hunters stay put at base while the hiders scatter and find a spot.'),
  ('INVISIBLE', 'Hunters see nobody...', 'Hiders never show up on the hunters\' map. Not a single dot.'),
  ('THE PING', '...until the ping.', 'Every 2 minutes, hunters get a snapshot of where every hider is.'),
  ('GHOSTS', 'Only where you were.', 'Keep moving after a ping and the hunters chase an empty street.'),
  ('THE SQUEEZE', 'The circle gets smaller.', 'Step outside it for 30 seconds and the hunters see you live until you get back in.'),
  ('TAG', 'Then it gets real.', 'Hunters tag you in person. Anyone still free when time runs out wins.'),
];

class _DemoScreenState extends State<DemoScreen> {
  int step = 0;
  Timer? tick;
  late LatLng centre;
  final map = MapController();
  int stepAt = 0;
  static const stepMs = 7500;

  // Round state shown in the HUD.
  int headClock = 180; // seconds
  int clock = 30 * 60;
  int pingClock = 10;
  double radius = 0, shownRadius = 0;
  double zoom = 16.8, shownZoom = 16.8;
  int pingAt = 0;
  String flash = '';
  int flashAt = 0;
  String myPhoto = 'asset:fox';

  late final List<_Bot> bots = [
    _Bot('You', myPhoto, false, const Offset(6, 8)),
    _Bot('Riya', 'asset:cat', false, const Offset(-8, 4)),
    _Bot('Kabir', 'asset:owl', false, const Offset(10, -4)),
    _Bot('Meher', 'asset:eagle', false, const Offset(-4, -9)),
    _Bot('Arjun', 'asset:bear', true, const Offset(2, 0)),
    _Bot('Zoya', 'asset:ninja', true, const Offset(-3, 2)),
  ];

  _Bot get me => bots[0];
  _Bot get riya => bots[1];
  _Bot get kabir => bots[2];
  _Bot get meher => bots[3];
  _Bot get arjun => bots[4];
  _Bot get zoya => bots[5];

  int get nowMs => DateTime.now().millisecondsSinceEpoch;
  bool get done => step >= _steps.length;
  bool get hunterView => step >= 2 && !done;

  @override
  void initState() {
    super.initState();
    final p = LocationService.instance.last;
    centre = p != null ? LatLng(p.latitude, p.longitude) : const LatLng(30.9010, 75.8573);
    if (FirebaseAuth.instance.currentUser != null) {
      userRef().get().then((d) {
        final ph = d.data()?['photo'] as String?;
        if (ph != null && ph.isNotEmpty && mounted) setState(() => myPhoto = ph);
      }).catchError((_) {});
    }
    apply();
    var frame = 0;
    tick = Timer.periodic(const Duration(milliseconds: 40), (_) {
      frame++;
      final t = nowMs;
      for (final b in bots) {
        if (!b.tagged) b.pos = Offset.lerp(b.pos, b.target, b.hunter ? 0.035 : 0.045)!;
      }
      if (step >= 2 && !done) {
        for (final b in [arjun, zoya]) {
          b.pos += Offset(sin(t / 380 + b.name.length) * 0.7, cos(t / 460 + b.name.length) * 0.7);
        }
      }
      if (step == 1 && headClock > 0 && t - stepAt > 700) {
        headClock = max(0, headClock - 2);
        if (headClock == 0) {
          HapticFeedback.mediumImpact();
          pop('GO!');
        }
      }
      if (step >= 2 && !done && frame % 6 == 0 && clock > 0) clock--;
      if ((step == 2 || step >= 4) && !done && frame % 12 == 0 && pingClock > 0) pingClock--;
      shownRadius += (radius - shownRadius) * 0.07;
      shownZoom += (zoom - shownZoom) * 0.05;
      try {
        map.move(centre, shownZoom);
      } catch (_) {}
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  void pop(String text) {
    flash = text;
    flashAt = nowMs;
  }

  void apply() {
    stepAt = nowMs;
    zoom = const [15.7, 15.8, 15.6, 15.6, 15.6, 15.5, 16.0, 15.6][min(step, 7)];
    switch (step) {
      case 0:
        radius = 260;
        HapticFeedback.lightImpact();
      case 1:
        headClock = 180;
        riya.target = const Offset(-150, 110);
        kabir.target = const Offset(170, 70);
        meher.target = const Offset(-50, -170);
        me.target = const Offset(130, -120);
      case 2:
        pingClock = 10;
      case 3:
        pingAt = nowMs;
        pingClock = 120;
        HapticFeedback.heavyImpact();
        pop('PING');
        for (final h in [me, riya, kabir, meher]) {
          h.ghost = h.pos;
        }
      case 4:
        riya.target = const Offset(-190, -30);
        kabir.target = const Offset(90, 190);
        meher.target = const Offset(70, -190);
        me.target = const Offset(200, -40);
        arjun.target = kabir.ghost ?? Offset.zero;
        zoya.target = (riya.ghost ?? Offset.zero) * 0.9;
      case 5:
        radius = 175;
        riya.target = const Offset(-215, -40);
        Future.delayed(const Duration(milliseconds: 2600), () {
          if (mounted && step == 5) {
            HapticFeedback.heavyImpact();
            pop('OUT OF ZONE');
          }
        });
      case 6:
        arjun.target = riya.pos + const Offset(12, 0);
        zoya.target = riya.pos + const Offset(-6, 10);
        riya.target = riya.pos + const Offset(10, 25);
        Future.delayed(const Duration(milliseconds: 3200), () {
          if (!mounted || step != 6) return;
          HapticFeedback.heavyImpact();
          pop('CAUGHT!');
          setState(() => riya.tagged = true);
        });
      default:
        break;
    }
  }

  void next() {
    if (done) return;
    HapticFeedback.selectionClick();
    setState(() => step++);
    apply();
  }

  void restart() {
    setState(() {
      step = 0;
      radius = 0;
      clock = 30 * 60;
      pingAt = 0;
      for (final b in bots) {
        b
          ..pos = b.home
          ..target = b.home
          ..ghost = null
          ..tagged = false;
      }
    });
    apply();
  }

  LatLng at(Offset m) => LatLng(
        centre.latitude + m.dy / 111320,
        centre.longitude + m.dx / (111320 * cos(centre.latitude * pi / 180)),
      );

  Marker pin(_Bot b, Offset where, {String? sub, Color? ring, bool faded = false, bool glow = false}) => Marker(
        point: at(where),
        width: MapPin.width,
        height: 72,
        alignment: Alignment.topCenter,
        child: MapPin(
          name: b.name,
          photo: b == me ? myPhoto : b.photo,
          sub: sub,
          ring: ring ?? (b.hunter ? HuntColors.hunter : HuntColors.hider),
          faded: faded,
          glow: glow,
          size: 32,
        ),
      );

  String mmss(int sec) => '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final t = nowMs;
    final riyaOut = step >= 5 && riya.pos.distance > shownRadius && !riya.tagged;
    final riyaLive = riyaOut && t - stepAt > 2600 || step >= 6;
    final markers = <Marker>[
      // Old ping spots.
      if (step >= 3 && !done)
        for (final h in [riya, kabir, meher])
          if (h.ghost != null)
            pin(h, h.ghost!,
                sub: step == 3
                    ? 'just now'
                    : (h == kabir && (arjun.pos - h.ghost!).distance < 25 ? 'nobody here' : '1 min ago'),
                faded: step >= 4),
      // Hiders: everyone sees them before the round, hunters only when exposed.
      for (final h in [riya, kabir, meher])
        if (!hunterView || (h == riya && (riyaLive || riya.tagged)))
          pin(h, h.pos,
              sub: h.tagged ? 'tagged' : (h == riya && riyaLive ? 'LIVE · outside zone' : null),
              ring: h.tagged ? HuntColors.muted : (h == riya && riyaLive ? HuntColors.danger : null),
              glow: h == riya && riyaLive && !h.tagged),
      pin(me, me.pos, sub: hunterView ? 'only you see this' : null, ring: HuntColors.hunter, glow: true),
      for (final h in [arjun, zoya]) pin(h, h.pos, sub: 'hunter', ring: HuntColors.danger.withOpacity(0.9)),
    ];

    final pulse = ((t - pingAt) % 2400) / 2400;
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: done ? null : next,
        child: Stack(children: [
        IgnorePointer(
          child: FlutterMap(
            mapController: map,
            options: MapOptions(initialCenter: centre, initialZoom: 16.8),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.learnandearn.hunt',
                tileBuilder: (context, widget, tile) => ColorFiltered(
                  // grey "night aerial" look
                  colorFilter: const ColorFilter.matrix([
                    0.33, 0.45, 0.12, 0, 6, //
                    0.33, 0.45, 0.12, 0, 8, //
                    0.33, 0.45, 0.12, 0, 12, //
                    0, 0, 0, 1, 0,
                  ]),
                  child: darkModeTileBuilder(context, widget, tile),
                ),
              ),
              CircleLayer(circles: [
                if (shownRadius > 3)
                  CircleMarker(
                    point: centre,
                    radius: shownRadius,
                    useRadiusInMeter: true,
                    color: HuntColors.hunter.withOpacity(0.05),
                    borderColor: riyaOut && (t ~/ 300).isEven ? HuntColors.danger : HuntColors.hunter,
                    borderStrokeWidth: 3,
                  ),
                if (step == 3)
                  for (final h in [riya, kabir, meher])
                    if (h.ghost != null)
                      for (var k = 0; k < 2; k++)
                        CircleMarker(
                          point: at(h.ghost!),
                          radius: 8 + ((pulse + k * 0.5) % 1) * 80,
                          useRadiusInMeter: true,
                          color: Colors.transparent,
                          borderColor: HuntColors.hider.withOpacity(1 - (pulse + k * 0.5) % 1),
                          borderStrokeWidth: 2,
                        ),
              ]),
              MarkerLayer(markers: markers),
            ],
          ),
        ),
        // Soft dark edges so the HUD and cards read well.
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xAA000000), Color(0x00000000), Color(0x00000000), Color(0xCC000000)],
                stops: [0, 0.25, 0.55, 1],
              ),
            ),
            child: SizedBox.expand(),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _progress(t),
              const SizedBox(height: 8),
              _hud(),
              if (hunterView) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: HuntColors.text, borderRadius: BorderRadius.circular(20)),
                  child: const Text('HUNTERS\' VIEW',
                      style: TextStyle(color: Color(0xFF0E0E10), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
                ),
              ],
            ]),
          ),
        ),
        if (flash.isNotEmpty && t - flashAt < 1200) _flash(t),
        Align(alignment: Alignment.bottomCenter, child: SafeArea(child: _card())),
      ]),
      ),
    );
  }

  Widget _progress(int t) => Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: BoxDecoration(color: Colors.black.withOpacity(0.7), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (var i = 0; i < _steps.length; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: i <= step ? 1 : 0,
                  child: Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
            ),
          TextButton(
            onPressed: () => widget.onDone != null ? widget.onDone!() : Navigator.pop(context),
            child: Text(done ? 'Done' : 'Skip', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  Widget _hud() {
    final pingFrac = step < 2 ? 0.0 : (step == 2 ? 1 - pingClock / 10 : 1 - pingClock / 120);
    return Container(
      decoration: BoxDecoration(color: Colors.black.withOpacity(0.78), borderRadius: BorderRadius.circular(18)),
      child: IntrinsicHeight(
        child: Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(step <= 1 ? 'Head start' : 'Time left',
                    style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(step <= 1 ? mmss(headClock) : mmss(clock),
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.1)),
              ]),
            ),
          ),
          Container(width: 1, color: Colors.white12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Text('Next ping', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Text(step < 2 ? '-' : mmss(pingClock), style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: pingFrac.clamp(0.0, 1.0).toDouble(),
                    minHeight: 4,
                    color: HuntColors.hunter,
                    backgroundColor: Colors.white12,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Hunters see every hider',
                    style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _flash(int t) {
    final f = (t - flashAt) / 1200;
    final scale = f < 0.2 ? 0.5 + f / 0.2 * 0.65 : 1.15 - (f - 0.2) * 0.2;
    final op = (f < 0.7 ? 1.0 : 1 - (f - 0.7) / 0.3).clamp(0.0, 1.0).toDouble();
    final bad = flash == 'CAUGHT!' || flash == 'OUT OF ZONE';
    return IgnorePointer(
      child: Center(
        child: Opacity(
          opacity: op,
          child: Transform.scale(
            scale: scale,
            child: Text(flash,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 58,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  color: bad ? HuntColors.danger : Colors.white,
                  shadows: const [Shadow(blurRadius: 30, color: Colors.black)],
                )),
          ),
        ),
      ),
    );
  }

  Widget _card() {
    final Widget body;
    if (done && widget.onDone != null) {
      body = Column(key: const ValueKey('end1'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('THAT\'S THE GAME', style: TextStyle(color: HuntColors.hunter, fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('You\'re ready to play.', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.1)),
        const SizedBox(height: 6),
        const Text('Sign in and promise to play safe. Then grab your crew.', style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 16),
        SizedBox(height: 54, child: ElevatedButton(onPressed: widget.onDone, child: const Text('Continue'))),
        TextButton(onPressed: restart, child: const Text('Watch again', style: TextStyle(color: HuntColors.muted))),
      ]);
    } else if (done) {
      body = Column(key: const ValueKey('end2'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('YOUR MOVE', style: TextStyle(color: HuntColors.hunter, fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('Round up your crew.', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.1)),
        const SizedBox(height: 6),
        const Text('Best with 4 or more. One person hosts, the rest join free with the code.',
            style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 16),
        SizedBox(height: 54, child: ElevatedButton(onPressed: () => Navigator.pop(context, 'host'), child: const Text('Host a game'))),
        const SizedBox(height: 8),
        SizedBox(height: 54, child: OutlinedButton(onPressed: () => Navigator.pop(context, 'join'), child: const Text('Join with a code'))),
        TextButton(onPressed: restart, child: const Text('Watch again', style: TextStyle(color: HuntColors.muted))),
        const SizedBox(height: 4),
        const Text('These are the usual settings. The host can change the times, turn pings off or drop the zone.',
            textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted, fontSize: 12)),
        const SizedBox(height: 6),
        const Text('Trouble during a round? Tap the red SOS button.',
            textAlign: TextAlign.center, style: TextStyle(color: HuntColors.danger, fontSize: 12, fontWeight: FontWeight.w700)),
      ]);
    } else {
      final s = _steps[step];
      body = Column(key: ValueKey(step), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(s.$1, style: const TextStyle(color: HuntColors.hunter, fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(s.$2, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.1)),
        const SizedBox(height: 8),
        Text(s.$3, style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.4)),
        const SizedBox(height: 10),
        const Text('Tap to continue ›', style: TextStyle(color: Colors.white38, fontSize: 12, fontWeight: FontWeight.w700)),
      ]);
    }
    return GestureDetector(
      onTap: done ? null : next,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xF2141417),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white10),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.2), end: Offset.zero)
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
}
