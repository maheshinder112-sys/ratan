import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

// =====================================================================
// Shared look: display type, the glowing main button, press feedback,
// the hero radar and confetti.
// =====================================================================

/// The display face (Unbounded) for the wordmark, big numbers and flashes.
TextStyle display(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w800,
  double letterSpacing = 0,
  double? height,
  List<Shadow>? shadows,
}) =>
    TextStyle(
      fontFamily: 'Unbounded',
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      shadows: shadows,
    );

/// Gradient of the accent, used by the main buttons.
List<Color> accentGradient() => HuntColors.light
    ? const [Color(0xFF1A92E6), Color(0xFF0A5FC2)]
    : const [Color(0xFF7ADAFF), Color(0xFF3E9BFF)];

/// Shrinks a little while pressed and gives a light tap feel.
class PressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool haptic;
  const PressScale({super.key, required this.child, this.onTap, this.scale = 0.96, this.haptic = true});

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: on ? (_) => setState(() => down = true) : null,
      onTapUp: on ? (_) => setState(() => down = false) : null,
      onTapCancel: on ? () => setState(() => down = false) : null,
      onTap: on
          ? () {
              if (widget.haptic) HapticFeedback.lightImpact();
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: down ? widget.scale : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// The big glowing main action ("Create game", "Continue"...).
class GlowButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  const GlowButton({super.key, required this.label, this.icon, this.onTap, this.height = 58});

  @override
  Widget build(BuildContext context) {
    final g = accentGradient();
    final fg = HuntColors.onHunter;
    final enabled = onTap != null;
    return PressScale(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: enabled ? 1 : 0.55,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height / 2),
            gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
            boxShadow: [
              BoxShadow(color: g.first.withOpacity(HuntColors.light ? 0.35 : 0.45), blurRadius: 26, offset: const Offset(0, 10)),
            ],
          ),
          child: Stack(children: [
            // soft gloss on the top half
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: height / 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(height / 2)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white.withOpacity(0.28), Colors.white.withOpacity(0)],
                  ),
                ),
              ),
            ),
            Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, color: fg, size: 22), const SizedBox(width: 10)],
                Text(label, style: TextStyle(color: fg, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 0.3)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Animated radar for the home screen: rings, a turning sweep and blips
/// that light up as the sweep passes them.
class HeroRadar extends StatefulWidget {
  final double size;
  const HeroRadar({super.key, this.size = 240});
  @override
  State<HeroRadar> createState() => _HeroRadarState();
}

class _HeroRadarState extends State<HeroRadar> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: AnimatedBuilder(animation: c, builder: (_, __) => CustomPaint(painter: RadarPainter(c.value))),
        ),
      );
}

class RadarPainter extends CustomPainter {
  final double t; // 0..1, one turn
  final Color? color;
  final bool blips;
  RadarPainter(this.t, {this.color, this.blips = true});

  static const _blips = [
    (0.62, 0.55),
    (1.9, 0.78),
    (3.3, 0.36),
    (4.4, 0.7),
    (5.5, 0.48),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final a = color ?? HuntColors.hunter;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = a.withOpacity(0.18);
    for (final f in [1.0, 0.72, 0.44]) {
      canvas.drawCircle(o, r * f - 1, ring);
    }
    canvas.drawLine(Offset(o.dx - r, o.dy), Offset(o.dx + r, o.dy), ring);
    canvas.drawLine(Offset(o.dx, o.dy - r), Offset(o.dx, o.dy + r), ring);

    final ang = t * 2 * pi;
    // sweep wedge
    final sweep = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * pi,
        colors: [a.withOpacity(0), a.withOpacity(0), a.withOpacity(0.32)],
        stops: const [0, 0.78, 1],
        transform: GradientRotation(ang - 2 * pi),
      ).createShader(Rect.fromCircle(center: o, radius: r));
    canvas.drawCircle(o, r - 1, sweep);
    final edge = Paint()
      ..color = a.withOpacity(0.7)
      ..strokeWidth = 1.6;
    canvas.drawLine(o, o + Offset(cos(ang), sin(ang)) * (r - 1), edge);

    if (blips) {
      for (final b in _blips) {
        var d = (ang - b.$1) % (2 * pi);
        if (d < 0) d += 2 * pi;
        final f = (1 - d / (2 * pi)).clamp(0.0, 1.0);
        final glow = pow(f, 3).toDouble();
        final p = o + Offset(cos(b.$1), sin(b.$1)) * r * b.$2;
        canvas.drawCircle(p, 9 * glow + 2, Paint()..color = a.withOpacity(0.18 * glow));
        canvas.drawCircle(p, 3.2, Paint()..color = a.withOpacity(0.25 + 0.75 * glow));
      }
    }
    canvas.drawCircle(o, 10, Paint()..color = a.withOpacity(0.18));
    canvas.drawCircle(o, 4.5, Paint()..color = a);
  }

  @override
  bool shouldRepaint(RadarPainter old) => old.t != t || old.color != color;
}

// ---------------------------------------------------------------- CONFETTI

class ConfettiBit {
  Offset p, v;
  double rot, spin, life;
  final Color color;
  final Size size;
  ConfettiBit(this.p, this.v, this.rot, this.spin, this.color, this.size) : life = 0;
}

const confettiColors = [
  Color(0xFF5CC8FF),
  Color(0xFFF0B429),
  Color(0xFFFF5A66),
  Color(0xFF3DD68C),
  Color(0xFFB9A2FF),
  Colors.white,
];

/// Spawns a burst of confetti bits at [at] (screen pixels).
List<ConfettiBit> confettiBurst(Offset at, {int count = 90, int seed = 1, double power = 1}) {
  final r = Random(seed);
  return [
    for (var i = 0; i < count; i++)
      ConfettiBit(
        at,
        Offset((r.nextDouble() - 0.5) * 760 * power, (-r.nextDouble() * 820 - 180) * power),
        r.nextDouble() * pi,
        (r.nextDouble() - 0.5) * 14,
        confettiColors[r.nextInt(confettiColors.length)],
        Size(5 + r.nextDouble() * 6, 8 + r.nextDouble() * 8),
      ),
  ];
}

/// Moves confetti bits forward by [dt] seconds and drops old ones.
void confettiStep(List<ConfettiBit> bits, double dt) {
  for (final b in bits) {
    b.v = Offset(b.v.dx * (1 - 1.6 * dt), b.v.dy + 1500 * dt);
    b.p += b.v * dt;
    b.rot += b.spin * dt;
    b.life += dt;
  }
  bits.removeWhere((b) => b.life > 3.2);
}

class ConfettiPainter extends CustomPainter {
  final List<ConfettiBit> bits;
  final int frame;
  ConfettiPainter(this.bits, this.frame);

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bits) {
      final fade = (1 - ((b.life - 2.4) / 0.8)).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(b.p.dx, b.p.dy);
      canvas.rotate(b.rot);
      // flip effect: squash the width as it spins
      final w = b.size.width * (0.35 + 0.65 * cos(b.rot * 2).abs());
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: b.size.height), const Radius.circular(1.5)),
        Paint()..color = b.color.withOpacity(fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ConfettiPainter old) => true;
}

/// A self-running confetti layer: change [shot] to fire a new burst.
class ConfettiLayer extends StatefulWidget {
  final int shot;
  final Alignment from;
  const ConfettiLayer({super.key, required this.shot, this.from = const Alignment(0, 0.2)});
  @override
  State<ConfettiLayer> createState() => _ConfettiLayerState();
}

class _ConfettiLayerState extends State<ConfettiLayer> with SingleTickerProviderStateMixin {
  final bits = <ConfettiBit>[];
  late final Ticker ticker;
  Duration last = Duration.zero;
  int frame = 0;
  Size size = Size.zero;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((d) {
      final dt = ((d - last).inMicroseconds / 1e6).clamp(0.0, 0.05);
      last = d;
      confettiStep(bits, dt);
      frame++;
      if (bits.isEmpty) ticker.stop();
      if (mounted) setState(() {});
    });
    if (widget.shot > 0) WidgetsBinding.instance.addPostFrameCallback((_) => fire());
  }

  void fire() {
    if (!mounted || size == Size.zero) return;
    final at = widget.from.alongSize(size);
    bits.addAll(confettiBurst(at, seed: widget.shot));
    last = Duration.zero;
    if (!ticker.isActive) ticker.start();
  }

  @override
  void didUpdateWidget(ConfettiLayer old) {
    super.didUpdateWidget(old);
    if (widget.shot != old.shot && widget.shot > 0) fire();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: LayoutBuilder(builder: (_, box) {
          size = box.biggest;
          return CustomPaint(size: box.biggest, painter: ConfettiPainter(bits, frame));
        }),
      );
}
