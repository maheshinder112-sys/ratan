import 'dart:math';

import 'package:flutter/material.dart';

/// Kind of falling/floating particles drawn on the season art.
enum Fx { snow, kites, petals, colours, heat, rain, tricolour, diyas, leaves }

class Season {
  final String id;
  final String name;
  final String tagline;
  final int fromMonth, fromDay; // inclusive
  final Color a, b; // art colours
  final Fx fx;
  final IconData icon;
  final List<String> emotes;
  const Season(this.id, this.name, this.tagline, this.fromMonth, this.fromDay, this.a, this.b, this.fx, this.icon,
      this.emotes);
}

/// One season per festival window, through the year. A season runs until the
/// next one starts.
const seasons = [
  Season('kite', 'Kite Fest', 'Lohri and Sankranti skies', 1, 1, Color(0xFFFF8A3D), Color(0xFF3DB4FF), Fx.kites,
      Icons.flight, ['Cut your kite!', 'Lohri vibes', 'Up up and away']),
  Season('basant', 'Basant Run', 'Yellow fields, fast feet', 2, 1, Color(0xFFFFD23F), Color(0xFF8BC34A), Fx.petals,
      Icons.local_florist_outlined, ['Spring is here', 'Catch the breeze', 'Bloom and run']),
  Season('holi', 'Holi Hunt', 'Colour them caught', 3, 1, Color(0xFFFF3D9A), Color(0xFF3DFFB4), Fx.colours,
      Icons.palette_outlined, ['Bura na mano!', 'Colour bomb', 'Rang barse']),
  Season('baisakhi', 'Baisakhi Dash', 'Harvest season chase', 4, 1, Color(0xFFFFB300), Color(0xFFE65100), Fx.leaves,
      Icons.grass, ['Balle balle!', 'Harvest run', 'Bhangra break']),
  Season('summer', 'Summer Heat', 'Hide in the shade', 5, 1, Color(0xFFFF5E3A), Color(0xFFFFC23A), Fx.heat,
      Icons.wb_sunny_outlined, ['Too hot to catch', 'Mango break', 'Shade wins']),
  Season('monsoon', 'Monsoon Chase', 'Run between the drops', 6, 15, Color(0xFF3D8BFF), Color(0xFF3DFFE0), Fx.rain,
      Icons.water_drop_outlined, ['Barish aa gayi', 'Puddle jump', 'Chai break']),
  Season('azadi', 'Azadi Run', 'Free to run, free to hide', 8, 1, Color(0xFFFF9933), Color(0xFF138808), Fx.tricolour,
      Icons.flag_outlined, ['Jai Hind', 'Azadi!', 'Run free']),
  Season('utsav', 'Utsav Nights', 'Ganesh to Navratri', 9, 1, Color(0xFFFF6F00), Color(0xFFD50000), Fx.petals,
      Icons.celebration_outlined, ['Ganpati bappa morya', 'Garba time', 'Dandiya dodge']),
  Season('diwali', 'Diwali Nights', 'Light up the hunt', 10, 15, Color(0xFFFFC107), Color(0xFFFF5722), Fx.diyas,
      Icons.local_fire_department_outlined, ['Happy Diwali', 'Patakha!', 'Roshni on']),
  Season('winter', 'Winter Hunt', 'Cold nights, warm chase', 12, 1, Color(0xFF9FD8FF), Color(0xFFFFFFFF), Fx.snow,
      Icons.ac_unit, ['Merry chase!', 'Frozen?', 'Happy New Year']),
];

int _key(int m, int d) => m * 100 + d;

Season seasonAt(DateTime t) {
  final k = _key(t.month, t.day);
  Season cur = seasons.last; // Dec season wraps into the new year until the first starts.
  for (final s in seasons) {
    if (k >= _key(s.fromMonth, s.fromDay)) cur = s;
  }
  return cur;
}

Season get currentSeason => seasonAt(DateTime.now());

/// When the current season ends (start of the next one).
DateTime seasonEnd([DateTime? now]) {
  final t = now ?? DateTime.now();
  final cur = seasonAt(t);
  final i = seasons.indexOf(cur);
  final next = seasons[(i + 1) % seasons.length];
  var end = DateTime(t.year, next.fromMonth, next.fromDay);
  if (!end.isAfter(t)) end = DateTime(t.year + 1, next.fromMonth, next.fromDay);
  return end;
}

String seasonPassId([DateTime? now]) {
  final t = now ?? DateTime.now();
  final end = seasonEnd(t);
  return '${seasonAt(t).id}_${end.year}';
}

String countdown(Duration d) {
  if (d.isNegative) return '0m';
  final days = d.inDays, h = d.inHours % 24, m = d.inMinutes % 60;
  if (days > 0) return '${days}d ${h}h ${m}m';
  return '${h}h ${m}m ${d.inSeconds % 60}s';
}

/// Animated festival artwork used on the Pass tab and the Home banner.
class SeasonArt extends StatefulWidget {
  final Season season;
  final double height;
  final Widget? child;
  const SeasonArt({super.key, required this.season, this.height = 300, this.child});
  @override
  State<SeasonArt> createState() => _SeasonArtState();
}

class _SeasonArtState extends State<SeasonArt> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.season;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: widget.height,
        child: Stack(fit: StackFit.expand, children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(const Color(0xFF15151A), s.a, 0.28)!,
                  const Color(0xFF15151A),
                  Color.lerp(const Color(0xFF15151A), s.b, 0.22)!,
                ],
              ),
            ),
          ),
          AnimatedBuilder(
            animation: c,
            builder: (_, __) => CustomPaint(painter: _FxPainter(s, c.value)),
          ),
          Positioned(
            right: -20,
            bottom: -20,
            child: Icon(s.icon, size: widget.height * 0.6, color: Colors.white.withOpacity(0.07)),
          ),
          if (widget.child != null)
            DefaultTextStyle.merge(
              style: TextStyle(color: Colors.white),
              child: IconTheme.merge(data: IconThemeData(color: Colors.white), child: widget.child!),
            ),
        ]),
      ),
    );
  }
}

class _FxPainter extends CustomPainter {
  final Season s;
  final double t;
  _FxPainter(this.s, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Random(7);
    final p = Paint();
    const n = 46;
    for (var i = 0; i < n; i++) {
      final x0 = r.nextDouble() * size.width;
      final sp = 0.4 + r.nextDouble();
      final ph = r.nextDouble();
      final y = ((ph + t * sp) % 1.0) * (size.height + 40) - 20;
      final sway = sin((t * 6 + ph) * pi * 2) * 10;
      final x = x0 + sway;
      final pick = i.isEven ? s.a : s.b;
      switch (s.fx) {
        case Fx.snow:
          p.color = Colors.white.withOpacity(0.35 + 0.5 * r.nextDouble());
          canvas.drawCircle(Offset(x, y), 1.2 + r.nextDouble() * 2.2, p);
        case Fx.rain:
          p
            ..color = s.b.withOpacity(0.45)
            ..strokeWidth = 1.4;
          final yy = ((ph + t * sp * 4) % 1.0) * size.height;
          canvas.drawLine(Offset(x0, yy), Offset(x0 - 4, yy + 14), p);
        case Fx.kites:
          if (i % 5 != 0) {
            p.color = Colors.white.withOpacity(0.15);
            canvas.drawCircle(Offset(x, y), 1.2, p);
            break;
          }
          final ky = size.height - y;
          final path = Path()
            ..moveTo(x, ky - 12)
            ..lineTo(x + 9, ky)
            ..lineTo(x, ky + 12)
            ..lineTo(x - 9, ky)
            ..close();
          p.color = pick.withOpacity(0.85);
          canvas.drawPath(path, p);
          p
            ..color = Colors.white.withOpacity(0.3)
            ..strokeWidth = 0.8;
          canvas.drawLine(Offset(x, ky + 12), Offset(x - 6, ky + 34), p);
        case Fx.colours:
          p.color = [s.a, s.b, const Color(0xFFFFE03D), const Color(0xFF6B5BFF)][i % 4].withOpacity(0.55);
          canvas.drawCircle(Offset(x, y), 2 + r.nextDouble() * 6, p);
        case Fx.diyas:
          final ky = size.height - y;
          p.color = pick.withOpacity(0.25 + 0.6 * ((sin((t * 20 + ph) * pi) + 1) / 2));
          canvas.drawCircle(Offset(x, ky), 1.5 + r.nextDouble() * 2.5, p);
        case Fx.tricolour:
          p.color = [const Color(0xFFFF9933), Colors.white, const Color(0xFF138808)][i % 3].withOpacity(0.7);
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate((t * 8 + ph) * pi);
          canvas.drawRect(const Rect.fromLTWH(-3, -1.5, 6, 3), p);
          canvas.restore();
        case Fx.heat:
          final ky = size.height - y;
          p.color = pick.withOpacity(0.25);
          canvas.drawCircle(Offset(x, ky), 2 + r.nextDouble() * 4, p);
        case Fx.petals:
        case Fx.leaves:
          p.color = pick.withOpacity(0.7);
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate((t * 4 + ph) * pi * 2);
          canvas.drawOval(const Rect.fromLTWH(-4, -2, 8, 4), p);
          canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_FxPainter o) => o.t != t;
}

/// The HUNT wolf, dressed for the current festival: tinted in the season's
/// colours, with a soft glow and the season's emblem.
class SeasonLogo extends StatelessWidget {
  final double height;
  final bool emblem;
  const SeasonLogo({super.key, this.height = 110, this.emblem = false});

  @override
  Widget build(BuildContext context) {
    final s = currentSeason;
    return SizedBox(
      width: height * 0.9,
      height: height,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Container(
          width: height * 0.7,
          height: height * 0.7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: s.a.withOpacity(0.35), blurRadius: height * 0.45, spreadRadius: height * 0.05)],
          ),
        ),
        ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Color.lerp(Colors.white, s.a, 0.55)!, s.a],
            stops: const [0.15, 0.55, 1],
          ).createShader(r),
          child: Image(image: const AssetImage('assets/logo.png'), height: height),
        ),
        if (emblem)
          Positioned(
            right: -height * 0.06,
            top: height * 0.02,
            child: Container(
              padding: EdgeInsets.all(height * 0.05),
              decoration: BoxDecoration(
                color: const Color(0xFF111114),
                shape: BoxShape.circle,
                border: Border.all(color: s.a, width: max(1.5, height * 0.018)),
              ),
              child: Icon(s.icon, size: height * 0.16, color: s.a),
            ),
          ),
      ]),
    );
  }
}
