import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../prefs.dart';
import '../services/location_service.dart';
import '../theme.dart';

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
  final bool hunter;
  Offset pos; // metres from centre
  Offset target;
  Offset? pinged;
  bool tagged = false;
  _Bot(this.name, this.hunter, this.pos) : target = pos;
}

const _cards = [
  ('WELCOME TO HUNT', 'Hide and seek, for real.', 'Real streets, real friends, and your phone keeps score. Here is a 30-second round.'),
  ('HEAD START', 'Hiders move first.', 'Hunters wait at the start while hiders get a few minutes to disappear.'),
  ('THE ZONE', 'Stay inside the circle.', 'The host picks the play area before the round. Everyone plays inside it.'),
  ('PING', 'Invisible, until the ping.', 'Hunters see nobody, then every couple of minutes they get each hider\'s last spot.'),
  ('SQUEEZE', 'The circle shrinks.', 'Stay out of the zone for 30 seconds and hunters can see you live.'),
  ('TAG', 'Catch them for real.', 'Hunters tag in person. Hiders still free when time runs out win.'),
];

class _DemoScreenState extends State<DemoScreen> {
  int step = 0;
  Timer? tick;
  late LatLng centre;
  double radius = 260;
  int clock = 30 * 60;
  final bots = <_Bot>[
    _Bot('You', false, const Offset(0, 10)),
    _Bot('Riya', false, const Offset(-10, 0)),
    _Bot('Kabir', false, const Offset(10, 0)),
    _Bot('Meher', false, const Offset(0, -10)),
    _Bot('Arjun', true, const Offset(4, 4)),
    _Bot('Zoya', true, const Offset(-4, 4)),
  ];

  _Bot get me => bots[0];
  Iterable<_Bot> get hiders => bots.where((b) => !b.hunter);

  @override
  void initState() {
    super.initState();
    final p = LocationService.instance.last;
    centre = p != null ? LatLng(p.latitude, p.longitude) : const LatLng(30.9010, 75.8573);
    apply();
    tick = Timer.periodic(const Duration(milliseconds: 60), (_) {
      for (final b in bots) {
        b.pos = Offset.lerp(b.pos, b.target, 0.06)!;
      }
      if (step >= 2 && step < _cards.length && clock > 0) clock -= 1;
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  void apply() {
    switch (step) {
      case 1:
        bots[1].target = const Offset(-150, 90);
        bots[2].target = const Offset(170, 60);
        bots[3].target = const Offset(-60, -170);
        me.target = const Offset(120, -130);
      case 3:
        for (final h in hiders) {
          h.pinged = h.target;
        }
        Future.delayed(const Duration(milliseconds: 1800), () {
          if (!mounted || step != 3) return;
          bots[1].target = const Offset(-190, -40);
          bots[3].target = const Offset(60, -200);
          me.target = const Offset(200, -60);
          bots[4].target = (bots[1].pinged ?? Offset.zero) * 0.95;
          bots[5].target = (bots[2].pinged ?? Offset.zero) * 0.95;
        });
      case 4:
        radius = 170;
        bots[2].target = const Offset(150, 150);
      case 5:
        bots[4].target = bots[3].pos;
        Future.delayed(const Duration(milliseconds: 1600), () {
          if (mounted) setState(() => bots[3].tagged = true);
        });
      default:
        break;
    }
  }

  void next() {
    if (step < _cards.length) {
      setState(() => step++);
      apply();
    }
  }

  LatLng at(Offset m) => LatLng(
        centre.latitude + m.dy / 111320,
        centre.longitude + m.dx / (111320 * cos(centre.latitude * pi / 180)),
      );

  Widget pin(String label, Color c, {bool hollow = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: hollow ? Colors.transparent : c,
            shape: BoxShape.circle,
            border: Border.all(color: hollow ? c : HuntColors.bg, width: hollow ? 2 : 3),
          ),
        ),
        const SizedBox(width: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: HuntColors.bg.withOpacity(0.85), borderRadius: BorderRadius.circular(6)),
          child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final done = step >= _cards.length;
    final hunterView = step >= 3 && !done;
    final showHiders = !hunterView || step == 5;
    final out = step >= 4 && (bots[2].pos.distance > radius);
    final nextPing = step >= 3 ? 120 - (DateTime.now().second * 2 % 120) : 0;

    final markers = <Marker>[
      for (final b in bots.where((b) => b.hunter))
        Marker(point: at(b.pos), width: 110, height: 24, alignment: Alignment.centerRight,
            child: pin(b.name, HuntColors.hunter)),
      if (step >= 3)
        for (final h in hiders.where((h) => h.pinged != null && h != me))
          Marker(point: at(h.pinged!), width: 140, height: 24, alignment: Alignment.centerRight,
              child: pin('${h.name} · pinged', HuntColors.hider, hollow: true)),
      for (final h in hiders)
        if (h == me || showHiders || (out && h == bots[2]))
          Marker(
            point: at(h.pos),
            width: 130,
            height: 24,
            alignment: Alignment.centerRight,
            child: pin(
                h == me
                    ? (hunterView ? 'You · only you see this' : 'You')
                    : (h.tagged ? '${h.name} · tagged' : (out && h == bots[2] ? '${h.name} · LIVE' : h.name)),
                h.tagged ? HuntColors.muted : (out && h == bots[2] ? HuntColors.danger : HuntColors.hider)),
          ),
    ];

    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          options: MapOptions(initialCenter: centre, initialZoom: 15.6),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.learnandearn.hunt',
              tileBuilder: mapTileBuilder,
            ),
            if (step >= 2)
              CircleLayer(circles: [
                CircleMarker(
                  point: centre,
                  radius: radius,
                  useRadiusInMeter: true,
                  color: HuntColors.text.withOpacity(0.05),
                  borderColor: HuntColors.hunter,
                  borderStrokeWidth: 2,
                ),
              ]),
            MarkerLayer(markers: markers),
          ],
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                for (var i = 0; i < _cards.length; i++)
                  Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      color: i < step ? HuntColors.text : HuntColors.text.withOpacity(0.2),
                    ),
                  ),
                TextButton(
                    onPressed: () => widget.onDone != null ? widget.onDone!() : Navigator.pop(context),
                    child: Text(done ? 'Close' : 'Skip')),
              ]),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: HuntColors.bg.withOpacity(0.92), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(step <= 1 ? 'Head start' : 'Time left',
                          style: const TextStyle(color: HuntColors.muted, fontSize: 11)),
                      Text(step <= 1 ? '3:00' : '${clock ~/ 60}:${(clock % 60).toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    const Text('Next ping', style: TextStyle(color: HuntColors.muted, fontSize: 11)),
                    Text(step < 3 ? '-' : '${nextPing ~/ 60}:${(nextPing % 60).toString().padLeft(2, '0')}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  ]),
                ]),
              ),
              if (hunterView) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: HuntColors.text, borderRadius: BorderRadius.circular(20)),
                  child: const Text('What hunters see',
                      style: TextStyle(color: Color(0xFF0E0E10), fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ]),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: GestureDetector(
              onTap: done ? null : next,
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.all(14),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: HuntColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: HuntColors.line),
                ),
                child: done && widget.onDone != null
                    ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Text('THAT\'S IT',
                            style: TextStyle(color: HuntColors.hunter, fontSize: 12, letterSpacing: 2)),
                        const SizedBox(height: 6),
                        const Text('You know the game.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        const Text('Sign in, set up your profile and you are ready for the first round.',
                            style: TextStyle(color: HuntColors.muted)),
                        const SizedBox(height: 16),
                        ElevatedButton(onPressed: widget.onDone, child: const Text('Continue')),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              step = 0;
                              radius = 260;
                              clock = 30 * 60;
                              for (final b in bots) {
                                b.pinged = null;
                                b.tagged = false;
                              }
                            });
                          },
                          child: const Text('Watch again', style: TextStyle(color: HuntColors.muted)),
                        ),
                      ])
                    : done
                    ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Text('YOUR MOVE',
                            style: TextStyle(color: HuntColors.hunter, fontSize: 12, letterSpacing: 2)),
                        const SizedBox(height: 6),
                        const Text('Round up your crew.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        const Text('Best with 4 or more. One person hosts, everyone else joins with the code.',
                            style: TextStyle(color: HuntColors.muted)),
                        const SizedBox(height: 16),
                        ElevatedButton(onPressed: () => Navigator.pop(context, 'host'), child: const Text('Host a game')),
                        const SizedBox(height: 8),
                        OutlinedButton(onPressed: () => Navigator.pop(context, 'join'), child: const Text('Join with a code')),
                        TextButton(
                          onPressed: () => Navigator.pushReplacement(
                              context, MaterialPageRoute(builder: (_) => const DemoScreen())),
                          child: const Text('Watch again', style: TextStyle(color: HuntColors.muted)),
                        ),
                      ])
                    : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_cards[step].$1,
                            style: const TextStyle(color: HuntColors.hunter, fontSize: 12, letterSpacing: 2)),
                        const SizedBox(height: 6),
                        Text(_cards[step].$2, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text(_cards[step].$3, style: const TextStyle(color: HuntColors.muted, fontSize: 15)),
                        const SizedBox(height: 10),
                        const Text('Tap to continue', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                      ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
