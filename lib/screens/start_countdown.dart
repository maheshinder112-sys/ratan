import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../ui/fx.dart';

/// The big "3, 2, 1, HIDE! / HUNT!" that opens every round.
/// [endMs] is when the word appears; the numbers run in the 3 seconds before.
class StartCountdown extends StatefulWidget {
  final int endMs;
  final bool hunter;

  /// For screenshots: a fixed time in seconds from the start (0 to 4.6).
  final double? debugT;
  const StartCountdown({super.key, required this.endMs, required this.hunter, this.debugT});

  static const total = 4.6; // 3 numbers + the word + fade out

  @override
  State<StartCountdown> createState() => _StartCountdownState();
}

class _StartCountdownState extends State<StartCountdown> with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  int lastBeat = -1;

  double get t {
    if (widget.debugT != null) return widget.debugT!;
    return (DateTime.now().millisecondsSinceEpoch - (widget.endMs - 3000)) / 1000;
  }

  Color get role => widget.hunter ? const Color(0xFFFF5A66) : const Color(0xFF3DD68C);

  @override
  void initState() {
    super.initState();
    ticker = createTicker((_) {
      final now = t;
      final beat = now.floor();
      if (beat != lastBeat && now >= 0 && beat <= 3) {
        lastBeat = beat;
        if (beat < 3) {
          HapticFeedback.mediumImpact();
        } else {
          HapticFeedback.heavyImpact();
        }
      }
      if (now > StartCountdown.total) ticker.stop();
      if (mounted) setState(() {});
    });
    if (widget.debugT == null) ticker.start();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = t;
    if (now > StartCountdown.total || now < -0.5) return const SizedBox.shrink();
    final fadeOut = now < 4.1 ? 1.0 : (1 - (now - 4.1) / 0.5).clamp(0.0, 1.0);
    final fadeIn = now < 0 ? (now + 0.5) / 0.5 : 1.0;
    final word = now >= 3;
    final c = role;
    final sec = now.floor().clamp(0, 3);
    final f = (now - sec).clamp(0.0, 1.0); // progress inside this second

    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: Opacity(
        opacity: (fadeOut * fadeIn).clamp(0.0, 1.0),
        child: Stack(fit: StackFit.expand, children: [
          // backdrop
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.9,
                colors: [
                  Color.lerp(Colors.black, c, word ? 0.42 * (1 - f * 0.6) : 0.18)!.withOpacity(0.9),
                  Colors.black.withOpacity(0.88),
                ],
              ),
            ),
          ),
          // pulse rings + progress ring
          CustomPaint(painter: _RingsPainter(now, c)),
          SafeArea(
            child: Column(children: [
              const SizedBox(height: 28),
              _roleChip(c),
              const Spacer(),
              SizedBox(height: 300, child: Center(child: word ? _word(now - 3, c) : _number(3 - sec, f))),
              const Spacer(),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: word ? 1 : 0.85,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: Text(
                    word
                        ? (widget.hunter
                            ? 'Hiders are running. Stay at base until the head start ends.'
                            : 'Go go go! Find a spot before the hunters are let out.')
                        : (widget.hunter ? 'Get ready to hunt' : 'Get ready to hide'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700, height: 1.35),
                  ),
                ),
              ),
              const SizedBox(height: 70),
            ]),
          ),
        ]),
      ),
      ),
    );
  }

  Widget _roleChip(Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: c.withOpacity(0.16),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: c.withOpacity(0.8), width: 1.5),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(widget.hunter ? Icons.gps_fixed : Icons.visibility_off_outlined, color: c, size: 18),
          const SizedBox(width: 8),
          Text(widget.hunter ? 'YOU ARE A HUNTER' : 'YOU ARE A HIDER',
              style: TextStyle(color: c, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
        ]),
      );

  Widget _number(int n, double f) {
    // comes in big and soft, settles, then shrinks away at the end of the second
    final inP = Curves.easeOutCubic.transform((f / 0.32).clamp(0.0, 1.0));
    final outP = ((f - 0.78) / 0.22).clamp(0.0, 1.0);
    final scale = 1.7 - 0.7 * inP - 0.35 * outP;
    final op = (inP * (1 - outP)).clamp(0.0, 1.0);
    return Opacity(
      opacity: op,
      child: Transform.scale(
        scale: scale,
        child: Text('$n',
            style: display(170, color: Colors.white, weight: FontWeight.w900, height: 1, shadows: [
              Shadow(color: role.withOpacity(0.9), blurRadius: 40),
              const Shadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 4)),
            ])),
      ),
    );
  }

  Widget _word(double w, Color c) {
    final text = widget.hunter ? 'HUNT!' : 'HIDE!';
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < text.length; i++)
        Builder(builder: (_) {
          final p = ((w - i * 0.06) / 0.38).clamp(0.0, 1.0);
          final e = Curves.easeOutBack.transform(p);
          return Opacity(
            opacity: p.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, 60 * (1 - e)),
              child: Transform.scale(
                scale: 0.6 + 0.4 * e,
                child: Text(text[i],
                    style: display(76, color: Colors.white, weight: FontWeight.w900, shadows: [
                      Shadow(color: c, blurRadius: 30),
                      Shadow(color: c.withOpacity(0.8), blurRadius: 4, offset: const Offset(0, 3)),
                    ])),
              ),
            ),
          );
        }),
    ]);
  }
}

class _RingsPainter extends CustomPainter {
  final double t;
  final Color c;
  _RingsPainter(this.t, this.c);

  @override
  void paint(Canvas canvas, Size size) {
    final o = Offset(size.width / 2, size.height / 2 - 4);
    if (t < 3) {
      final f = (t - t.floor()).clamp(0.0, 1.0);
      const r = 128.0;
      canvas.drawCircle(o, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = Colors.white.withOpacity(0.08));
      canvas.drawArc(
        Rect.fromCircle(center: o, radius: r),
        -pi / 2,
        2 * pi * Curves.easeInOut.transform(f),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = c,
      );
      // a ring of light that leaves the number on each beat
      final pr = r + 140 * Curves.easeOutCubic.transform(f);
      canvas.drawCircle(o, pr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = c.withOpacity(0.5 * (1 - f)));
    } else {
      // shockwave when the word lands
      final w = t - 3;
      for (var k = 0; k < 3; k++) {
        final p = ((w - k * 0.12) / 0.9).clamp(0.0, 1.0);
        if (p <= 0 || p >= 1) continue;
        final r = 40 + size.longestSide * 0.75 * Curves.easeOutCubic.transform(p);
        canvas.drawCircle(o, r, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10 * (1 - p) + 1
          ..color = c.withOpacity(0.7 * (1 - p)));
      }
      // short white flash
      if (w < 0.18) {
        canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white.withOpacity(0.35 * (1 - w / 0.18)));
      }
    }
  }

  @override
  bool shouldRepaint(_RingsPainter o) => o.t != t || o.c != c;
}
