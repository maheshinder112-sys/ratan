import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../prefs.dart';
import '../services/location_service.dart';
import '../theme.dart';

const _steps = [
  ('THE TEAMS', 'Split up', 'Hunters vs hiders. The host starts the round and hiders get a head start to vanish.'),
  ('PINGS', 'Now you see them', 'Every few minutes hunters see where each hider was. Between pings, they guess.'),
  ('THE ZONE', 'Stay in the circle', 'Leave it for 30 seconds and hunters see you live until you come back. It can shrink.'),
  ('TAGGING', 'Tag for real', 'Hunters tag in person. Tap "I got tagged" or scan the QR. Free hiders at the end win.'),
  ('SAFETY', 'Play safe', 'Off the roads, out of private places. The red SOS button is in every round.'),
];

/// Quick tap-through with a live map behind each card.
class HowItWorksScreen extends StatefulWidget {
  const HowItWorksScreen({super.key});
  @override
  State<HowItWorksScreen> createState() => _HowItWorksScreenState();
}

class _HowItWorksScreenState extends State<HowItWorksScreen> {
  int i = 0;
  late final LatLng c;
  final map = MapController();
  Timer? tick;
  final t0 = DateTime.now().millisecondsSinceEpoch;

  int get t => DateTime.now().millisecondsSinceEpoch - t0;

  @override
  void initState() {
    super.initState();
    final p = LocationService.instance.last;
    c = p != null ? LatLng(p.latitude, p.longitude) : const LatLng(30.9010, 75.8573);
    tick = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final drift = t / 1000.0;
      try {
        map.move(LatLng(c.latitude + sin(drift / 9) * 0.0012, c.longitude + drift * 0.00006), 15.8);
      } catch (_) {}
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  LatLng at(double dx, double dy) =>
      LatLng(c.latitude + dy / 111320, c.longitude + dx / (111320 * cos(c.latitude * pi / 180)));

  Widget dot(Color col, {double size = 18}) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: col, shape: BoxShape.circle, border: Border.all(color: Colors.black, width: 3)),
      );

  List<Widget> layers() {
    final pulse = (t % 2200) / 2200;
    final hiders = [at(-160, 140), at(180, 90), at(-40, -170), at(140, -120)];
    final hunters = [at(10, 20), at(-20, -10)];
    switch (i) {
      case 0:
        final spread = (sin(t / 900) + 1) / 2;
        return [
          MarkerLayer(markers: [
            for (final h in hiders)
              Marker(
                point: LatLng(c.latitude + (h.latitude - c.latitude) * spread, c.longitude + (h.longitude - c.longitude) * spread),
                child: dot(HuntColors.hider),
              ),
            for (final h in hunters) Marker(point: h, child: dot(HuntColors.hunter)),
          ]),
        ];
      case 1:
        return [
          CircleLayer(circles: [
            for (final h in hiders)
              CircleMarker(
                point: h,
                radius: 10 + pulse * 90,
                useRadiusInMeter: true,
                color: Colors.transparent,
                borderColor: HuntColors.hider.withOpacity(1 - pulse),
                borderStrokeWidth: 2,
              ),
          ]),
          MarkerLayer(markers: [for (final h in hiders) Marker(point: h, child: dot(HuntColors.hider))]),
        ];
      case 2:
        final r = 260 - 70 * ((sin(t / 1400) + 1) / 2);
        return [
          CircleLayer(circles: [
            CircleMarker(
              point: c,
              radius: r,
              useRadiusInMeter: true,
              color: HuntColors.hunter.withOpacity(0.08),
              borderColor: HuntColors.hunter,
              borderStrokeWidth: 3,
            ),
          ]),
          MarkerLayer(markers: [
            Marker(point: at(r + 40, 0), child: dot((t ~/ 300).isEven ? HuntColors.danger : HuntColors.hider)),
          ]),
        ];
      case 3:
        final k = ((sin(t / 800) + 1) / 2);
        return [
          MarkerLayer(markers: [
            Marker(point: at(-60 + 50 * k, 0), child: dot(HuntColors.hunter, size: 22)),
            Marker(point: at(10, 0), child: dot(k > 0.85 ? HuntColors.muted : HuntColors.hider, size: 22)),
          ]),
        ];
      default:
        return [
          CircleLayer(circles: [
            CircleMarker(
              point: c,
              radius: 40 + pulse * 120,
              useRadiusInMeter: true,
              color: Colors.transparent,
              borderColor: HuntColors.danger.withOpacity(1 - pulse),
              borderStrokeWidth: 3,
            ),
          ]),
          MarkerLayer(markers: [Marker(point: c, child: dot(HuntColors.danger, size: 24))]),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _steps[i];
    final last = i == _steps.length - 1;
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          last ? Navigator.pop(context) : setState(() => i++);
        },
        child: Stack(fit: StackFit.expand, children: [
          IgnorePointer(
            child: FlutterMap(
              mapController: map,
              options: MapOptions(initialCenter: c, initialZoom: 15.8),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.learnandearn.hunt',
                  tileBuilder: mapTileBuilder,
                ),
                ...layers(),
              ],
            ),
          ),
          // Darken towards the bottom so the words read clearly.
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x66000000), Color(0x00000000), Color(0xDD000000), Color(0xFF000000)],
                  stops: [0, 0.3, 0.62, 1],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  for (var k = 0; k < _steps.length; k++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: k <= i ? Colors.white : Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                ]),
                const Spacer(),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  transitionBuilder: (ch, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.15), end: Offset.zero)
                          .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                      child: ch,
                    ),
                  ),
                  child: Column(key: ValueKey(i), crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.$1,
                        style: TextStyle(
                            color: i == 4 ? HuntColors.danger : HuntColors.hunter,
                            letterSpacing: 3,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Text(s.$2, style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, height: 1.05)),
                    const SizedBox(height: 14),
                    Text(s.$3,
                        style: const TextStyle(fontSize: 19, height: 1.45, fontWeight: FontWeight.w700, color: Color(0xFFD8D8DC))),
                  ]),
                ),
                const SizedBox(height: 28),
                Text(last ? 'Tap to start playing' : 'Tap anywhere to continue',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
