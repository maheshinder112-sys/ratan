import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/location_service.dart';
import '../theme.dart';

class _Slide {
  final String title;
  final String body;
  final Color color;
  final CustomPainter Function(double t, Color c) painter;
  const _Slide(this.title, this.body, this.color, this.painter);
}

/// First-launch intro. Shown once, then remembered.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  static Future<bool> seen() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool('onboarded') ?? false;
  }

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with SingleTickerProviderStateMixin {
  final page = PageController();
  int index = 0;
  late final AnimationController anim =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  static final slides = [
    _Slide('REAL-WORLD\nHIDE & SEEK',
        'HUNT turns your streets, parks and campus into a live game. Hide, chase and outsmart your friends outdoors.',
        const Color(0xFF5CC8FF), (t, c) => _RadarPainter(t, c)),
    _Slide('HUNTERS\nVS HIDERS',
        'Hiders get a head start. Every few minutes their location pings on the hunters\' map. Catch them before time runs out.',
        const Color(0xFF5CC8FF), (t, c) => _ChasePainter(t, c)),
    _Slide('ONE PLAYER\nHOSTS',
        'The host creates a game, picks the mode and play area, and shares a 5-letter code. Friends join with the code.',
        const Color(0xFF5CC8FF), (t, c) => _ZonePainter(t, c)),
    _Slide('LEVEL UP',
        'Earn XP for every catch and every escape. Climb from Rookie to Super Hunter and Super Hider. Power-ups are the same for everyone.',
        const Color(0xFFEAF6FF), (t, c) => _LevelPainter(t, c)),
    _Slide('LOCATION\nACCESS',
        'HUNT uses your location only during a game you join, so other players in that game can see your pings. It keeps working while your screen is locked, with a notification showing. It stops the moment the game ends.',
        Color(0xFF5CC8FF), (t, c) => _PinPainter(t, c)),
  ];

  @override
  void dispose() {
    anim.dispose();
    page.dispose();
    super.dispose();
  }

  Future<void> finish() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('onboarded', true);
    widget.onDone();
  }

  Future<void> next() async {
    if (index < slides.length - 1) {
      page.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
      return;
    }
    await LocationService.instance.ensurePermission();
    await finish();
  }

  @override
  Widget build(BuildContext context) {
    final s = slides[index];
    final last = index == slides.length - 1;
    return Scaffold(
      backgroundColor: const Color(0xFF0A1020),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 16, 0),
            child: Row(children: [
              const Text('H U N T',
                  style: TextStyle(color: HuntColors.muted, fontSize: 16, letterSpacing: 6, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (!last)
                TextButton(
                  onPressed: finish,
                  child: const Text('SKIP',
                      style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w800, letterSpacing: 2)),
                ),
            ]),
          ),
          Expanded(
            child: PageView.builder(
              controller: page,
              itemCount: slides.length,
              onPageChanged: (i) => setState(() => index = i),
              itemBuilder: (_, i) {
                final sl = slides[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(children: [
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          width: 280,
                          height: 280,
                          child: AnimatedBuilder(
                            animation: anim,
                            builder: (_, __) => CustomPaint(painter: sl.painter(anim.value, sl.color)),
                          ),
                        ),
                      ),
                    ),
                    Text(sl.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 4, height: 1.25)),
                    const SizedBox(height: 16),
                    Text(sl.body,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: HuntColors.muted, fontSize: 15.5, height: 1.5, letterSpacing: 0.4)),
                    const SizedBox(height: 24),
                  ]),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < slides.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: i == index ? 30 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == index ? s.color : const Color(0xFF1E2A48),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: i == index ? [BoxShadow(color: s.color.withOpacity(0.6), blurRadius: 10)] : null,
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 60,
              width: double.infinity,
              decoration: BoxDecoration(
                color: s.color,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: s.color.withOpacity(0.35), blurRadius: 24, spreadRadius: 1)],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: next,
                  child: Center(
                    child: Text(last ? 'ALLOW & LET\'S GO' : 'NEXT',
                        style: TextStyle(
                            color: s.color.computeLuminance() > 0.5 ? const Color(0xFF0A1020) : Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 4)),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

Paint _stroke(Color c, double w, [double o = 1]) => Paint()
  ..color = c.withOpacity(o)
  ..style = PaintingStyle.stroke
  ..strokeWidth = w;
Paint _fill(Color c, [double o = 1]) => Paint()..color = c.withOpacity(o);

class _RadarPainter extends CustomPainter {
  final double t;
  final Color c;
  _RadarPainter(this.t, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero);
    final r = s.width / 2;
    canvas.drawCircle(o, r, _fill(c, 0.10));
    for (final f in [1.0, 0.72, 0.44]) {
      canvas.drawCircle(o, r * f, _stroke(c, 1.2, 0.35));
    }
    final a = t * 2 * pi;
    final sweep = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * pi,
        colors: [c.withOpacity(0), c.withOpacity(0.45)],
        stops: const [0.75, 1.0],
        transform: GradientRotation(a - 2 * pi),
      ).createShader(Rect.fromCircle(center: o, radius: r));
    canvas.drawCircle(o, r, sweep);
    final rnd = Random(3);
    for (var i = 0; i < 5; i++) {
      final ang = rnd.nextDouble() * 2 * pi, d = r * (0.3 + rnd.nextDouble() * 0.6);
      final diff = ((a - ang) % (2 * pi));
      final glow = (1 - diff / (2 * pi)).clamp(0.2, 1.0);
      canvas.drawCircle(o + Offset(cos(ang) * d, sin(ang) * d), 6, _fill(c, glow));
    }
    canvas.drawCircle(o, r * 0.2, _fill(const Color(0xFF0A1020)));
    canvas.drawCircle(o, r * 0.2, _stroke(c, 3));
    canvas.drawCircle(o, r * 0.06, _fill(c));
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.t != t;
}

class _ChasePainter extends CustomPainter {
  final double t;
  final Color c;
  _ChasePainter(this.t, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero);
    final r = s.width * 0.36;
    canvas.drawCircle(o, r, _stroke(c, 1.5, 0.25));
    canvas.drawCircle(o, r * 0.6, _stroke(c, 1, 0.15));
    final a = t * 2 * pi;
    // hider (blue) runs ahead, hunter (green) chases
    final hider = o + Offset(cos(a) * r, sin(a) * r);
    canvas.drawCircle(hider, 26, _fill(const Color(0xFFEAF6FF), 0.18));
    canvas.drawCircle(hider, 11, _fill(const Color(0xFFEAF6FF)));
    for (var k = 1; k <= 4; k++) {
      final b = a - 0.18 * k - 0.55;
      canvas.drawCircle(o + Offset(cos(b) * r, sin(b) * r), 9.0 - k, _fill(c, 0.25 * (5 - k) / 4));
    }
    final b = a - 0.55;
    final hunter = o + Offset(cos(b) * r, sin(b) * r);
    canvas.drawCircle(hunter, 12, _fill(c));
    canvas.drawCircle(hunter, 20, _stroke(c, 2, 0.6));
  }

  @override
  bool shouldRepaint(_ChasePainter old) => old.t != t;
}

class _ZonePainter extends CustomPainter {
  final double t;
  final Color c;
  _ZonePainter(this.t, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final g = _stroke(c, 1, 0.14);
    for (var i = 0; i <= 8; i++) {
      final x = s.width * i / 8;
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), g);
      canvas.drawLine(Offset(0, x), Offset(s.width, x), g);
    }
    final o = s.center(Offset.zero);
    final pulse = 0.5 + 0.5 * sin(t * 2 * pi);
    final r = s.width * (0.30 + 0.02 * pulse);
    canvas.drawCircle(o, r, _fill(c, 0.08));
    canvas.drawCircle(o, r, _stroke(c, 3));
    final dash = _stroke(c, 2, 0.7);
    final r2 = r * 0.72;
    for (var i = 0; i < 24; i += 2) {
      final a1 = i / 24 * 2 * pi + t * 2 * pi * 0.25;
      canvas.drawArc(Rect.fromCircle(center: o, radius: r2), a1, 2 * pi / 24, false, dash);
    }
    canvas.drawLine(o - const Offset(14, 0), o + const Offset(14, 0), _stroke(c, 3));
    canvas.drawLine(o - const Offset(0, 14), o + const Offset(0, 14), _stroke(c, 3));
    canvas.drawCircle(o, 5, _fill(c));
  }

  @override
  bool shouldRepaint(_ZonePainter old) => old.t != t;
}

class _LevelPainter extends CustomPainter {
  final double t;
  final Color c;
  _LevelPainter(this.t, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final n = 6;
    final w = s.width / (n * 1.6);
    for (var i = 0; i < n; i++) {
      final grow = ((t * 1.4 - i * 0.1).clamp(0.0, 1.0));
      final h = s.height * (0.18 + 0.12 * i) * Curves.easeOutBack.transform(grow);
      final x = s.width * 0.08 + i * w * 1.6;
      final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, s.height * 0.92 - h, w, h), const Radius.circular(6));
      canvas.drawRRect(rect, _fill(c, 0.25 + 0.12 * i));
    }
    final star = Path();
    final o = Offset(s.width * 0.82, s.height * 0.16);
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 22.0 : 9.0;
      final a = -pi / 2 + i * pi / 5;
      final p = o + Offset(cos(a) * r, sin(a) * r);
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, _fill(c, 0.6 + 0.4 * sin(t * 2 * pi).abs()));
  }

  @override
  bool shouldRepaint(_LevelPainter old) => old.t != t;
}

class _PinPainter extends CustomPainter {
  final double t;
  final Color c;
  _PinPainter(this.t, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero);
    final r = s.width / 2;
    for (var k = 0; k < 3; k++) {
      final p = (t + k / 3) % 1.0;
      canvas.drawCircle(o, r * (0.25 + 0.75 * p), _stroke(c, 2, (1 - p) * 0.6));
    }
    canvas.drawCircle(o, r, _stroke(c, 1, 0.25));
    for (final a in [0.0, pi / 2, pi, 3 * pi / 2]) {
      canvas.drawLine(o + Offset(cos(a) * r * 0.92, sin(a) * r * 0.92),
          o + Offset(cos(a) * r, sin(a) * r), _stroke(c, 2, 0.7));
    }
    canvas.drawCircle(o, r * 0.3, _fill(c, 0.12));
    final pin = Path()
      ..moveTo(o.dx, o.dy + 34)
      ..quadraticBezierTo(o.dx - 30, o.dy, o.dx - 24, o.dy - 14)
      ..arcToPoint(Offset(o.dx + 24, o.dy - 14), radius: const Radius.circular(26))
      ..quadraticBezierTo(o.dx + 30, o.dy, o.dx, o.dy + 34)
      ..close();
    canvas.drawPath(pin, _stroke(c, 5));
    canvas.drawCircle(o + const Offset(0, -12), 8, _fill(c));
  }

  @override
  bool shouldRepaint(_PinPainter old) => old.t != t;
}
