// Renders key screens to PNG files for review (CI only):
//   flutter test --update-goldens test/shots_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hunt/theme.dart';
import 'package:hunt/ui/fx.dart';
import 'package:hunt/widgets.dart';
import 'package:hunt/screens/demo_screen.dart';
import 'package:hunt/screens/start_countdown.dart';
import 'package:hunt/screens/age_screen.dart';
import 'package:hunt/screens/onboard_flow.dart';
import 'package:hunt/zones.dart';
import 'package:hunt/screens/game_hud.dart';
import 'package:hunt/screens/round_recap.dart';
import 'package:hunt/screens/game_screen.dart';
import 'package:hunt/services/game_service.dart';
import 'package:latlong2/latlong.dart' show LatLng;

final rootKey = GlobalKey();

Future<void> _family(String name, List<String> files) async {
  final l = FontLoader(name);
  for (final f in files) {
    final file = File(f);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    l.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await l.load();
}

Future<void> loadFonts() async {
  await _family('Outfit', [
    for (final w in ['400Regular', '500Medium', '600SemiBold', '700Bold', '800ExtraBold', '900Black'])
      'assets/fonts/Outfit_$w.ttf'
  ]);
  await _family('Unbounded', ['assets/fonts/Unbounded_800ExtraBold.ttf', 'assets/fonts/Unbounded_900Black.ttf']);
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    await _family('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  }
}

Widget app(Widget child, {bool light = false}) {
  HuntColors.light = light;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: huntTheme(),
    home: RepaintBoundary(key: rootKey, child: child),
  );
}

Future<void> images(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate().toList()) {
      final img = e.widget as Image;
      try {
        await precacheImage(img.image, e);
      } catch (_) {}
    }
  });
  await tester.pump(const Duration(milliseconds: 16));
}

Future<void> run(WidgetTester tester, double secs) async {
  final n = (secs / 0.033).round();
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 33));
  }
}

Future<void> avatars(WidgetTester tester) async {
  await tester.runAsync(() async {
    final ctx = tester.element(find.byKey(rootKey));
    for (final a in ['wolf', 'fox', 'tiger', 'panda', 'owl', 'cat', 'lion', 'eagle']) {
      try {
        await precacheImage(AssetImage('assets/avatars/$a.png'), ctx);
      } catch (_) {}
    }
  });
  await tester.pump(const Duration(milliseconds: 16));
}

Future<void> snap(WidgetTester tester, String name) async {
  await images(tester);
  await avatars(tester);
  await expectLater(find.byKey(rootKey), matchesGoldenFile('goldens/$name.png'));
}

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    await loadFonts();
  });

  testWidgets('demo', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const DemoScreen(tiles: false)));
    await run(tester, 1.3);
    await snap(tester, 'demo_00_intro');
    Future<void> tap() async {
      await tester.tapAt(const Offset(180, 330));
      await tester.pump(const Duration(milliseconds: 33));
    }

    await tap(); // zone
    await run(tester, 2.4);
    await snap(tester, 'demo_01_zone');
    await tap(); // head start
    await run(tester, 2.2);
    await snap(tester, 'demo_02_headstart');
    await run(tester, 2.5);
    await snap(tester, 'demo_03_go');
    await tap(); // invisible
    await run(tester, 0.35);
    await snap(tester, 'demo_04_wipe');
    await run(tester, 2.0);
    await snap(tester, 'demo_05_invisible');
    await tap(); // ping
    await run(tester, 0.75);
    await snap(tester, 'demo_06_ping_wave');
    await run(tester, 1.8);
    await snap(tester, 'demo_07_ping_done');
    await tap(); // ghosts
    await run(tester, 3.8);
    await snap(tester, 'demo_08_ghosts');
    await tap(); // squeeze
    await run(tester, 2.2);
    await snap(tester, 'demo_09_squeeze');
    await run(tester, 2.6);
    await snap(tester, 'demo_10_exposed');
    await tap(); // tag
    await run(tester, 1.6);
    await snap(tester, 'demo_11_chase');
    await run(tester, 1.4);
    await snap(tester, 'demo_12_scan');
    await run(tester, 0.8);
    await snap(tester, 'demo_13_caught');
    await tap(); // results
    await run(tester, 2.8);
    await snap(tester, 'demo_14_results');
  });

  for (final hunter in [false, true]) {
    for (final t in [0.25, 1.5, 3.12, 3.5]) {
      testWidgets('countdown $hunter $t', (tester) async {
        phone(tester);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(Stack(children: [
          const Positioned.fill(child: ColoredBox(color: Color(0xFF1A1D24))),
          Positioned.fill(child: StartCountdown(endMs: 0, hunter: hunter, debugT: t)),
        ])));
        await tester.pump();
        await snap(tester, 'countdown_${hunter ? 'hunter' : 'hider'}_${(t * 100).round()}');
      });
    }
  }

  testWidgets('game hud', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(Scaffold(
      backgroundColor: const Color(0xFF2A2D33),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(14, 40, 14, 0),
        child: Column(children: [
          GameHud(
              headStart: true, bigMs: 161000, nextPingMs: 161000, pingProgress: 0.1, zoneAcrossM: 1200,
              nextShrinkMs: 461000, runnersLeft: 4, runnersTotal: 4, accent: const Color(0xFF5CC8FF), onExit: () {}),
          const SizedBox(height: 16),
          GameHud(
              headStart: false, bigMs: 1738000, nextPingMs: 58000, pingProgress: 0.7, zoneAcrossM: 840,
              nextShrinkMs: 42000, runnersLeft: 2, runnersTotal: 4, accent: const Color(0xFF5CC8FF), tag: '20×', onExit: () {}),
        ]),
      ),
    )));
    await tester.pump();
    await snap(tester, 'game_hud');
  });

  testWidgets('ping flash', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(Stack(children: const [
      Positioned.fill(child: ColoredBox(color: Color(0xFF1A1D24))),
      Positioned.fill(child: PingFlash(t: 0.6, hunter: true)),
    ])));
    await tester.pump();
    await snap(tester, 'ping_flash');
  });

  testWidgets('pins', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    const ids = ['wolf', 'fox', 'tiger', 'panda', 'owl', 'shark', 'unicorn', 'robot', 'trex'];
    await tester.pumpWidget(app(Scaffold(
      backgroundColor: const Color(0xFF15171C),
      body: Center(
        child: Wrap(spacing: 4, runSpacing: 20, children: [
          for (var i = 0; i < ids.length; i++)
            SizedBox(
              width: 110,
              height: MapPin.h(44),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: MapPin(
                  name: ids[i],
                  photo: 'asset:${ids[i]}',
                  sub: i == 0 ? 'hunter' : '2m ago',
                  ring: i == 0 ? const Color(0xFFFF5A66) : (i == 1 ? const Color(0xFF5CC8FF) : Colors.white),
                  glow: i < 2,
                  size: 44,
                ),
              ),
            ),
          SizedBox(
            width: 110,
            height: MapPin.h(44),
            child: const Align(alignment: Alignment.bottomCenter, child: MapPin(name: 'Photo', sub: 'old pin', size: 44)),
          ),
        ]),
      ),
    )));
    await tester.pump();
    await snap(tester, 'pins');
  });

  for (final light in [false, true]) {
    testWidgets('home look $light', (tester) async {
      HuntColors.light = light;
      phone(tester);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 30),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: accentGradient())),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(color: HuntColors.bg, shape: BoxShape.circle),
                    child: Avatar('P', photo: 'asset:wolf', color: HuntColors.text, bg: HuntColors.raised, size: 38),
                  ),
                ),
                const Spacer(),
                Image.asset('assets/logo.png', height: 28),
                const SizedBox(width: 8),
                Text('HUNT', style: display(17, weight: FontWeight.w900, letterSpacing: 4)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    gradient: const LinearGradient(colors: [Color(0xFFFFA43D), Color(0xFFFF5A3D)]),
                  ),
                  child: Row(children: [
                    const Icon(Icons.local_fire_department_rounded, size: 18, color: Colors.white),
                    const SizedBox(width: 3),
                    Text('12', style: display(14, color: Colors.white)),
                  ]),
                ),
              ]),
              const SizedBox(height: 26),
              Stack(clipBehavior: Clip.none, children: [
                const Positioned(right: -78, top: -36, child: HeroRadar(size: 230)),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Find them.', style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, height: 1.02, letterSpacing: -0.8)),
                  Text('Or stay hidden.',
                      style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, height: 1.02, letterSpacing: -0.8, color: HuntColors.muted)),
                  const SizedBox(height: 10),
                  Text('Real-life hide and seek with your crew.',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: HuntColors.muted)),
                ]),
              ]),
              const Spacer(),
              GlowButton(label: 'Create game', icon: Icons.add_location_alt_rounded, onTap: () {}),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                decoration: card(),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: HuntColors.hunter.withOpacity(0.14), borderRadius: BorderRadius.circular(14)),
                    child: Icon(Icons.qr_code_scanner_rounded, color: HuntColors.hunter),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Join game', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                      Text('Enter a code or scan the QR', style: TextStyle(color: HuntColors.muted, fontSize: 13)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: () {}, child: const Text('Continue')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () {}, child: const Text('Join with a code')),
            ]),
          ),
        ),
      ), light: light));
      await run(tester, 0.6);
      await snap(tester, 'home_look_${light ? 'light' : 'dark'}');
      HuntColors.light = false;
    });
  }

  testWidgets('age', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(AgeScreen(onDone: () {})));
    await tester.pump();
    await snap(tester, 'onboard_age');
  });

  testWidgets('name', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(NameScreen(onDone: () {})));
    await tester.pump();
    await snap(tester, 'onboard_name');
  });

  // ---- fake round for the recap / in-game screens
  final c = LatLng(30.9010, 75.8573);
  LatLng off(double n, double e) => LatLng(c.latitude + n / 111320, c.longitude + e / (111320 * 0.857));
  List<RecapPoint> walk(int t0, List<(double, double)> pts) =>
      [for (var i = 0; i < pts.length; i++) RecapPoint(t0 + i * 120000, off(pts[i].$1, pts[i].$2))];
  RoundRecap fakeRecap() => RoundRecap(
        modeName: 'Classic',
        title: 'They got away.',
        sub: '2 of 4 runners made it to the end.',
        startMs: 0,
        endMs: 25 * 60000,
        center: c,
        zoneAt: (t) => 600 - t / 60000 * 8,
        players: [
          RecapPlayer(uid: 'me', name: 'Priyanshu', photo: 'asset:wolf', hunter: true, caught: false, caughtAt: 0, caughtBy: null,
              color: const Color(0xFF5CC8FF), trail: walk(0, [(0, 0), (90, 40), (160, 160), (120, 300), (-40, 330), (-160, 250), (-220, 80), (-150, -60)])),
          RecapPlayer(uid: 'z', name: 'Zoya', photo: 'asset:tiger', hunter: true, caught: false, caughtAt: 0, caughtBy: null,
              color: const Color(0xFFFF8A65), trail: walk(0, [(0, 10), (-60, -90), (-160, -200), (-240, -260), (-300, -180), (-260, -40)])),
          RecapPlayer(uid: 'r', name: 'Riya', photo: 'asset:cat', hunter: false, caught: true, caughtAt: 14 * 60000, caughtBy: 'Zoya',
              color: Colors.white, trail: walk(0, [(10, 0), (-120, -150), (-250, -300), (-300, -250)])),
          RecapPlayer(uid: 'k', name: 'Kabir', photo: 'asset:owl', hunter: false, caught: false, caughtAt: 0, caughtBy: null,
              color: Colors.white, trail: walk(0, [(0, -10), (150, -160), (280, -260), (360, -200), (330, -60)])),
          RecapPlayer(uid: 'm', name: 'Meher', photo: 'asset:panda', hunter: false, caught: true, caughtAt: 21 * 60000, caughtBy: 'Priyanshu',
              color: Colors.white, trail: walk(0, [(-10, 0), (40, 220), (-60, 360), (-160, 280)])),
          RecapPlayer(uid: 'a', name: 'Arjun', photo: 'asset:fox', hunter: false, caught: false, caughtAt: 0, caughtBy: null,
              color: Colors.white, trail: walk(0, [(0, 5), (260, 120), (380, 220), (300, 380)])),
        ],
        events: [
          const RecapEvent(0, 'Round started', Icons.flag_rounded, Color(0xFF5CC8FF)),
          const RecapEvent(180000, 'Head start over. The hunt is on', Icons.directions_run_rounded, Color(0xFF5CC8FF)),
          const RecapEvent(360000, 'Ping 1: runners revealed', Icons.radar, Color(0xFF5CC8FF)),
          RecapEvent(14 * 60000, 'Zoya tagged Riya', Icons.back_hand_rounded, const Color(0xFFFF5A66), off(-300, -250)),
          RecapEvent(21 * 60000, 'Priyanshu tagged Meher', Icons.back_hand_rounded, const Color(0xFFFF5A66), off(-160, 280)),
          const RecapEvent(25 * 60000, 'Round over', Icons.sports_score_rounded, Colors.white),
        ],
        meUid: 'me',
        myDistM: 1830,
      );

  testWidgets('share banner', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(Scaffold(
      backgroundColor: const Color(0xFF2A2D33),
      body: Center(child: ShareBanner(r: fakeRecap())),
    )));
    await tester.pump();
    await snap(tester, 'share_banner');
  });

  Map<String, dynamic> fakeGame(int now) => {
        'mode': 'classic',
        'status': 'running',
        'startedAt': now - 9 * 60000,
        'endsAt': now + 21 * 60000,
        'headStartMin': 3,
        'durationMin': 30,
        'pingSec': 180,
        'zoneKm': 1.2,
        'centerLat': c.latitude,
        'centerLng': c.longitude,
      };
  List<Player> fakePlayers(int now) => [
        Player({'uid': 'me', 'name': 'Priyanshu', 'role': 'hunter', 'photo': 'asset:wolf', 'p_radar': 1}),
        Player({'uid': 'z', 'name': 'Zoya', 'role': 'hunter', 'photo': 'asset:tiger', 'liveLat': off(-200, -100).latitude, 'liveLng': off(-200, -100).longitude}),
        Player({'uid': 'r', 'name': 'Riya', 'role': 'hider', 'photo': 'asset:cat', 'lat': off(150, 200).latitude, 'lng': off(150, 200).longitude, 'pingAt': now - 60000}),
        Player({'uid': 'k', 'name': 'Kabir', 'role': 'hider', 'photo': 'asset:owl', 'lat': off(-250, 220).latitude, 'lng': off(-250, 220).longitude, 'pingAt': now - 60000}),
        Player({'uid': 'm', 'name': 'Meher', 'role': 'hider', 'photo': 'asset:panda', 'caught': true}),
        Player({'uid': 'a', 'name': 'Arjun', 'role': 'hider', 'photo': 'asset:fox'}),
      ];

  testWidgets('hunter view', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    debugMyUid = 'me';
    final now = nowMs();
    final ps = fakePlayers(now);
    await tester.pumpWidget(app(HunterView(game: Game('TEST', fakeGame(now)), players: ps, me: ps.first, onExit: () {})));
    await tester.pump();
    await snap(tester, 'game_hunter');
  });

  testWidgets('hider view', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    debugMyUid = 'r';
    final now = nowMs();
    final ps = fakePlayers(now);
    await tester.pumpWidget(app(HiderView(game: Game('TEST', fakeGame(now)), players: ps, me: ps[2], onExit: () {})));
    await tester.pump();
    await snap(tester, 'game_hider');
  });

  testWidgets('ping flash hider', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(Stack(children: const [
      Positioned.fill(child: ColoredBox(color: Color(0xFF1A1D24))),
      Positioned.fill(child: PingFlash(t: 0.9, hunter: false)),
    ])));
    await tester.pump();
    await snap(tester, 'ping_flash_hider');
  });

  testWidgets('location intro', (tester) async {
    phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(LocationIntroScreen(onDone: () {})));
    await tester.pump(const Duration(milliseconds: 500));
    await snap(tester, 'onboard_location');
  });

  testWidgets('city zones', (tester) async {
    final f = File('roads_overpass.json');
    if (!f.existsSync()) return;
    final r = buildZones(f.readAsStringSync());
    final zones = (r['zones'] as List).cast<Map>();
    final borders = (r['borders'] as List).cast<List>();
    // ignore: avoid_print
    print('CITY ZONES: ${zones.length} zones, ${borders.length} border lines, km2: '
        '${zones.map((z) => (z['km2'] as num).toStringAsFixed(1)).join(' ')}');
    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(RepaintBoundary(
      key: rootKey,
      child: CustomPaint(size: Size(900, 760), painter: _ZonePainter(zones, borders)),
    ));
    await expectLater(find.byKey(rootKey), matchesGoldenFile('goldens/city_zones.png'));
  });
}

class _ZonePainter extends CustomPainter {
  final List<Map> zones;
  final List<List> borders;
  _ZonePainter(this.zones, this.borders);
  static const la0 = 30.85, la1 = 30.95, lo0 = 75.78, lo1 = 75.92;
  Offset p(double la, double lo) => Offset((lo - lo0) / (lo1 - lo0) * 900, (la1 - la) / (la1 - la0) * 760);
  Path path(List f) {
    final pa = Path();
    for (var i = 0; i + 1 < f.length; i += 2) {
      final o = p((f[i] as num).toDouble(), (f[i + 1] as num).toDouble());
      i == 0 ? pa.moveTo(o.dx, o.dy) : pa.lineTo(o.dx, o.dy);
    }
    return pa;
  }

  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF14161C));
    var k = 0;
    for (final z in zones) {
      k++;
      final col = HSVColor.fromAHSV(0.45, (k * 47) % 360.0, 0.6, 0.8).toColor();
      for (final part in z['parts'] as List) {
        c.drawPath(path(part as List)..close(), Paint()..color = col);
      }
    }
    for (final b in borders) {
      c.drawPath(path(b), Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}
