import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../achievements.dart' show dayNumber;
import '../live_ops.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../ui/fx.dart';

// =====================================================================
// Daily Drop: one free crate a day. Tap it three times to crack it open.
// No streak to lose: miss a day and nothing is gone. Every 7th crate is
// at least Epic.
// =====================================================================

class Rarity {
  final String name;
  final int xp;
  final Color color;
  final Color glow;
  const Rarity(this.name, this.xp, this.color, this.glow);
}

const rarities = [
  Rarity('COMMON', 30, Color(0xFF9AA4B2), Color(0xFFC9D2DE)),
  Rarity('RARE', 75, Color(0xFF3E9BFF), Color(0xFF7ADAFF)),
  Rarity('EPIC', 150, Color(0xFF9B5CFF), Color(0xFFD1A8FF)),
  Rarity('LEGENDARY', 400, Color(0xFFFFA62B), Color(0xFFFFE08A)),
];

const pityEvery = 7;

bool dropReady(Map<String, dynamic> u) => ((u['lastDropDay'] ?? -1) as num).toInt() != dayNumber(DateTime.now());

/// Crates opened before the guaranteed Epic.
int dropsToEpic(Map<String, dynamic> u) => pityEvery - ((u['dropPity'] ?? 0) as num).toInt();

Duration untilNextDrop() {
  final n = DateTime.now().toUtc();
  final next = DateTime.utc(n.year, n.month, n.day + 1);
  return next.difference(n);
}

String shortWait(Duration d) {
  if (d.inHours >= 1) return '${d.inHours}h';
  return '${max(1, d.inMinutes)}m';
}

Future<void> openDailyDrop(BuildContext context, Map<String, dynamic> u) => Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, __, ___) => DailyDropScreen(user: u),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ),
    );

/// The little chest button for the home screen.
class DropPill extends StatefulWidget {
  final Map<String, dynamic> user;
  const DropPill({super.key, required this.user});
  @override
  State<DropPill> createState() => _DropPillState();
}

class _DropPillState extends State<DropPill> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat(reverse: true);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = dropReady(widget.user);
    return PressScale(
      onTap: () => openDailyDrop(context, widget.user),
      child: AnimatedBuilder(
        animation: c,
        builder: (_, __) => Container(
          padding: const EdgeInsets.fromLTRB(9, 6, 12, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            color: ready ? null : HuntColors.raised,
            gradient: ready ? const LinearGradient(colors: [Color(0xFFB57BFF), Color(0xFF7A45F0)]) : null,
            boxShadow: ready
                ? [BoxShadow(color: const Color(0xFF9B5CFF).withOpacity(0.25 + 0.3 * c.value), blurRadius: 10 + 10 * c.value)]
                : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Transform.rotate(
              angle: ready ? sin(c.value * pi * 2) * 0.12 : 0,
              child: Icon(Icons.redeem_rounded, size: 19, color: ready ? Colors.white : HuntColors.muted),
            ),
            const SizedBox(width: 5),
            Text(ready ? 'OPEN' : shortWait(untilNextDrop()),
                style: display(12, weight: FontWeight.w800, color: ready ? Colors.white : HuntColors.muted, letterSpacing: 0.5)),
          ]),
        ),
      ),
    );
  }
}

class DailyDropScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const DailyDropScreen({super.key, required this.user});
  @override
  State<DailyDropScreen> createState() => _DailyDropScreenState();
}

class _DailyDropScreenState extends State<DailyDropScreen> with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  double t = 0, last = 0, hitAt = -9, openAt = -9;
  int taps = 0;
  bool saving = false;
  Rarity? got;
  int xp = 0;
  bool hunterSide = true;
  bool passBonus = false;
  final bits = <ConfettiBit>[];
  int frame = 0;
  Size size = Size.zero;
  late final bool ready = dropReady(widget.user);

  @override
  void initState() {
    super.initState();
    ticker = createTicker((d) {
      final now = d.inMicroseconds / 1e6;
      final dt = (now - last).clamp(0.0, 0.05);
      last = now;
      t = now;
      frame++;
      confettiStep(bits, dt);
      if (mounted) setState(() {});
    })
      ..start();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  Rarity roll() {
    final pity = ((widget.user['dropPity'] ?? 0) as num).toInt();
    final r = Random().nextDouble();
    var i = r < 0.03 ? 3 : (r < 0.15 ? 2 : (r < 0.45 ? 1 : 0));
    if (pity + 1 >= pityEvery && i < 2) i = 2; // every 7th crate is Epic or better
    return rarities[i];
  }

  Future<void> tap() async {
    if (!ready || got != null || saving) return;
    taps++;
    hitAt = t;
    if (taps < 3) {
      HapticFeedback.mediumImpact();
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() => saving = true);
    final r = roll();
    final pass = activePlan(widget.user) != Plan.free;
    final amount = await boostedXp(pass ? (r.xp * 1.5).round() : r.xp);
    final hunter = Random().nextBool();
    final today = dayNumber(DateTime.now());
    final ref = userRef();
    var ok = false;
    try {
      ok = await FirebaseFirestore.instance.runTransaction((tx) async {
        final cur = (await tx.get(ref)).data() ?? {};
        if (((cur['lastDropDay'] ?? -1) as num).toInt() == today) return false;
        final pity = ((cur['dropPity'] ?? 0) as num).toInt();
        tx.set(
            ref,
            {
              'lastDropDay': today,
              'drops': FieldValue.increment(1),
              'dropPity': rarities.indexOf(r) >= 2 ? 0 : pity + 1,
              'bestDrop': max(((cur['bestDrop'] ?? 0) as num).toInt(), rarities.indexOf(r)),
              (hunter ? 'hunterXp' : 'hiderXp'): FieldValue.increment(amount),
              ...seasonXp(amount),
            },
            SetOptions(merge: true));
        return true;
      });
    } catch (_) {}
    if (!mounted) return;
    if (!ok) {
      setState(() => saving = false);
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = false;
      got = r;
      xp = amount;
      hunterSide = hunter;
      passBonus = pass;
      openAt = t;
    });
    final burst = rarities.indexOf(r) >= 2 ? 150 : 70;
    bits.addAll(confettiBurst(Offset(size.width / 2, size.height * 0.4), count: burst, seed: today, power: 1.1));
    if (rarities.indexOf(r) >= 2) {
      Future.delayed(const Duration(milliseconds: 250), HapticFeedback.heavyImpact);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = got;
    final c = r?.color ?? const Color(0xFF9B5CFF);
    final opened = r != null;
    final o = ((t - openAt) / 0.6).clamp(0.0, 1.0);
    return Theme(
      data: darkHuntTheme(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: LayoutBuilder(builder: (context, box) {
          size = box.biggest;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: opened ? null : tap,
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _RaysPainter(t, c, opened ? 1 : 0.35 + 0.2 * taps))),
              SafeArea(
                child: Column(children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('DAILY DROP',
                      style: display(15, color: const Color(0xFFD1A8FF), weight: FontWeight.w900, letterSpacing: 4)),
                  const SizedBox(height: 6),
                  Text(
                    !ready
                        ? 'Next crate in ${_hms(untilNextDrop())}'
                        : (opened ? 'Come back tomorrow for another' : 'Tap the crate to crack it open'),
                    style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: 300,
                    child: Center(child: r != null ? _reward(r, o) : _crate()),
                  ),
                  const Spacer(),
                  if (!opened && ready) _pips(),
                  const SizedBox(height: 14),
                  _odds(),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 300),
                      opacity: opened || !ready ? 1 : 0,
                      child: GlowButton(
                        label: opened ? 'Collect' : 'Close',
                        icon: opened ? Icons.check_rounded : null,
                        onTap: opened || !ready ? () => Navigator.pop(context) : null,
                      ),
                    ),
                  ),
                ]),
              ),
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: ConfettiPainter(bits, frame)))),
            ]),
          );
        }),
      ),
    );
  }

  String _hms(Duration d) =>
      '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _crate() {
    final since = t - hitAt;
    final shake = since < 0.35 ? sin(since * 70) * (1 - since / 0.35) * (6 + taps * 4) : 0.0;
    final bob = ready ? sin(t * 2.4) * 6 : 0.0;
    final squash = since < 0.2 ? 1 - 0.08 * (1 - since / 0.2) : 1.0;
    return Transform.translate(
      offset: Offset(shake, bob),
      child: Transform.scale(
        scaleY: squash,
        scaleX: 2 - squash,
        child: Opacity(
          opacity: ready ? 1 : 0.45,
          child: SizedBox(width: 220, height: 220, child: CustomPaint(painter: _CratePainter(t, taps, saving))),
        ),
      ),
    );
  }

  Widget _reward(Rarity r, double o) {
    final pop = Curves.elasticOut.transform(o);
    final count = (Curves.easeOutCubic.transform(((t - openAt - 0.3) / 1.0).clamp(0.0, 1.0)) * xp).round();
    return Transform.scale(
      scale: 0.4 + 0.6 * pop,
      child: Container(
        width: 250,
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(const Color(0xFF15171C), r.color, 0.35)!, const Color(0xFF15171C)],
          ),
          border: Border.all(color: r.glow, width: 2),
          boxShadow: [BoxShadow(color: r.color.withOpacity(0.6), blurRadius: 40)],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: r.color, borderRadius: BorderRadius.circular(20)),
            child: Text(r.name, style: display(12, color: Colors.white, weight: FontWeight.w900, letterSpacing: 2)),
          ),
          const SizedBox(height: 16),
          Icon(hunterSide ? Icons.gps_fixed_rounded : Icons.visibility_off_rounded, color: r.glow, size: 40),
          const SizedBox(height: 10),
          Text('+$count', style: display(54, color: Colors.white, weight: FontWeight.w900, height: 1, shadows: [
            Shadow(color: r.color, blurRadius: 24),
          ])),
          Text(hunterSide ? 'HUNTER XP' : 'HIDER XP',
              style: TextStyle(color: r.glow, fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2)),
          if (passBonus) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFFC94D)),
              ),
              child: const Text('PASS BONUS ×1.5',
                  style: TextStyle(color: Color(0xFFFFC94D), fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1)),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _pips() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 3; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 5),
            width: i < taps ? 26 : 10,
            height: 10,
            decoration: BoxDecoration(
              color: i < taps ? const Color(0xFFD1A8FF) : Colors.white24,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
      ]);

  Widget _odds() {
    final left = dropsToEpic(widget.user);
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final r in rarities)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: r.color, shape: BoxShape.circle)),
              const SizedBox(width: 4),
              Text('${r.xp}', style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w800)),
            ]),
          ),
      ]),
      const SizedBox(height: 6),
      Text(
        left <= 1 ? 'This crate is at least EPIC' : 'Epic or better guaranteed in $left crates',
        style: const TextStyle(color: Color(0xFFD1A8FF), fontSize: 13, fontWeight: FontWeight.w800),
      ),
    ]);
  }
}

/// Soft turning light rays behind the crate.
class _RaysPainter extends CustomPainter {
  final double t;
  final Color c;
  final double power;
  _RaysPainter(this.t, this.c, this.power);

  @override
  void paint(Canvas canvas, Size size) {
    final o = Offset(size.width / 2, size.height * 0.45);
    final r = size.longestSide * 0.8;
    canvas.drawCircle(o, r, Paint()
      ..shader = RadialGradient(colors: [c.withOpacity(0.45 * power), Colors.transparent]).createShader(Rect.fromCircle(center: o, radius: r * 0.55)));
    final p = Paint()..color = c.withOpacity(0.10 * power);
    for (var i = 0; i < 12; i++) {
      final a = t * 0.25 + i * pi / 6;
      final path = Path()
        ..moveTo(o.dx, o.dy)
        ..lineTo(o.dx + cos(a - 0.09) * r, o.dy + sin(a - 0.09) * r)
        ..lineTo(o.dx + cos(a + 0.09) * r, o.dy + sin(a + 0.09) * r)
        ..close();
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_RaysPainter o) => true;
}

/// A chunky loot crate that glows more with every tap.
class _CratePainter extends CustomPainter {
  final double t;
  final int taps;
  final bool opening;
  _CratePainter(this.t, this.taps, this.opening);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    const purple = Color(0xFF7A45F0), deep = Color(0xFF4B23A8), gold = Color(0xFFFFC94D);
    // shadow
    canvas.drawOval(Rect.fromCenter(center: Offset(w / 2, h * 0.93), width: w * 0.7, height: 18),
        Paint()..color = Colors.black.withOpacity(0.5)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    // body
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.42, w * 0.76, h * 0.48), const Radius.circular(18));
    canvas.drawRRect(body, Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [purple, deep])
          .createShader(body.outerRect));
    // lid (lifts a little with each tap)
    final lift = taps * 4.0 + (opening ? 8 + sin(t * 40) * 3 : 0);
    final lid = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.26 - lift, w * 0.84, h * 0.2), const Radius.circular(16));
    // light leaking out of the gap
    if (taps > 0) {
      final gap = Rect.fromLTWH(w * 0.14, h * 0.42 - lift, w * 0.72, lift + 4);
      canvas.drawRect(gap, Paint()
        ..color = gold.withOpacity(0.5 + 0.15 * taps)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6.0 + taps * 4));
    }
    canvas.drawRRect(lid, Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF9B6BFF), purple])
          .createShader(lid.outerRect));
    // gold bands and lock
    final band = Paint()..color = gold;
    canvas.drawRect(Rect.fromLTWH(w * 0.44, h * 0.26 - lift, w * 0.12, h * 0.2), band);
    canvas.drawRect(Rect.fromLTWH(w * 0.44, h * 0.42, w * 0.12, h * 0.48), band);
    final lock = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2, h * 0.47), width: w * 0.2, height: h * 0.15), const Radius.circular(8));
    canvas.drawRRect(lock, Paint()..color = const Color(0xFFFFE08A));
    canvas.drawCircle(Offset(w / 2, h * 0.465), 5, Paint()..color = deep);
    // sparkle
    final sp = 0.5 + 0.5 * sin(t * 3);
    _star(canvas, Offset(w * 0.8, h * 0.22), 9 * sp, Colors.white.withOpacity(0.9 * sp));
    _star(canvas, Offset(w * 0.18, h * 0.58), 6 * (1 - sp), Colors.white.withOpacity(0.8 * (1 - sp)));
    // cracks of light after taps
    if (taps >= 2) {
      final crack = Paint()
        ..color = gold
        ..strokeWidth = 3
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
      canvas.drawLine(Offset(w * 0.25, h * 0.55), Offset(w * 0.32, h * 0.68), crack);
      canvas.drawLine(Offset(w * 0.32, h * 0.68), Offset(w * 0.28, h * 0.8), crack);
      canvas.drawLine(Offset(w * 0.72, h * 0.6), Offset(w * 0.66, h * 0.74), crack);
    }
  }

  void _star(Canvas c, Offset o, double r, Color col) {
    if (r <= 0.5) return;
    final p = Path()
      ..moveTo(o.dx, o.dy - r)
      ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
      ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
      ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
      ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r);
    c.drawPath(p, Paint()..color = col);
  }

  @override
  bool shouldRepaint(_CratePainter o) => true;
}
