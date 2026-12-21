import 'dart:math';

import 'package:flutter/material.dart';

import '../prefs.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../ui/fx.dart';
import '../widgets.dart';

/// The big in-game info card: main clock, next ping, zone size and shrink
/// countdown, and how many runners are still out.
class GameHud extends StatelessWidget {
  final bool headStart;
  final int bigMs; // head start left, or game time left
  final int? nextPingMs; // null = pings off
  final double pingProgress; // 0..1 towards the next ping
  final double zoneAcrossM; // 0 = no zone
  final int nextShrinkMs; // 0 = no more shrinks
  final bool shrinkingNow;
  final int runnersLeft, runnersTotal;
  final Color accent;
  final VoidCallback? onExit;
  final String? tag; // small label next to the clock, e.g. "20×"

  const GameHud({
    super.key,
    required this.headStart,
    required this.bigMs,
    required this.nextPingMs,
    required this.pingProgress,
    required this.zoneAcrossM,
    required this.nextShrinkMs,
    this.shrinkingNow = false,
    required this.runnersLeft,
    required this.runnersTotal,
    required this.accent,
    this.onExit,
    this.tag,
  });

  /// HUD values for a live game.
  factory GameHud.of(Game g, List<Player> players,
      {required Color accent, VoidCallback? onExit, String? tag, int? at}) {
    final t = at ?? nowMs();
    final head = t < g.firstPingAt;
    final next = g.pingsOff && !head ? null : g.nextPingAt(t);
    final span = head ? (g.firstPingAt - g.startedAt) : g.pingMs;
    final hiders = players.where((p) => p.role == 'hider').toList();
    final ns = g.nextShrinkAt(t);
    return GameHud(
      headStart: head,
      bigMs: head ? g.firstPingAt - t : g.endsAt - t,
      nextPingMs: next == null ? null : next - t,
      pingProgress: next == null || span <= 0 ? 0 : (1 - (next - t) / span).clamp(0.0, 1.0),
      zoneAcrossM: g.hasZone ? g.zoneRadiusM(t) * 2 : 0,
      nextShrinkMs: ns == 0 ? 0 : ns - t,
      shrinkingNow: g.shrinkingStep(t) > 0,
      runnersLeft: hiders.where((p) => !p.caught).length,
      runnersTotal: hiders.length,
      accent: accent,
      onExit: onExit,
      tag: tag,
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: HuntColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700);
    String zoneLine() {
      if (zoneAcrossM <= 0) return 'No play area';
      final a = 'Zone ${distText(zoneAcrossM)} across';
      if (shrinkingNow) return '$a\nShrinking now!';
      if (nextShrinkMs > 0) return '$a\nShrinks in ${mmss(nextShrinkMs)}';
      return a;
    }

    final frac = runnersTotal == 0 ? 0.0 : runnersLeft / runnersTotal;
    return Glass(
      radius: BorderRadius.circular(22),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              flex: 5,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 10, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(headStart ? 'Head start' : 'Time left', style: muted),
                    Spacer(),
                    if (tag != null)
                      Text(tag!, style: TextStyle(color: accent, fontWeight: FontWeight.w900, fontSize: 12.5)),
                  ]),
                  SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(mmss(bigMs.clamp(0, 1 << 40)),
                        style: display(40, weight: FontWeight.w900, color: headStart ? accent : HuntColors.text)),
                  ),
                ]),
              ),
            ),
            Container(width: 1, color: HuntColors.line),
            Expanded(
              flex: 6,
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, 12, 16, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Row(children: [
                    Text('Next ping', style: muted),
                    Spacer(),
                    Text(nextPingMs == null ? 'OFF' : mmss(nextPingMs!.clamp(0, 1 << 40)),
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                  SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: nextPingMs == null ? 0 : pingProgress,
                      minHeight: 7,
                      backgroundColor: HuntColors.line,
                      valueColor: AlwaysStoppedAnimation(accent),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(zoneLine(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: shrinkingNow || (nextShrinkMs > 0 && nextShrinkMs < 60000) ? HuntColors.danger : HuntColors.muted,
                          fontSize: 12,
                          height: 1.3,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ]),
        ),
        Container(height: 1, color: HuntColors.line),
        Padding(
          padding: EdgeInsets.fromLTRB(onExit == null ? 16 : 4, 4, 16, 4),
          child: Row(children: [
            if (onExit != null)
              IconButton(
                tooltip: 'Leave game',
                visualDensity: VisualDensity.compact,
                onPressed: onExit,
                icon: Icon(Icons.logout_rounded, color: HuntColors.danger, size: 20),
              ),
            Text('Runners left', style: muted),
            SizedBox(width: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: frac,
                  minHeight: 7,
                  backgroundColor: HuntColors.line,
                  valueColor: AlwaysStoppedAnimation(HuntColors.hider),
                ),
              ),
            ),
            SizedBox(width: 12),
            Text('$runnersLeft of $runnersTotal', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
        ),
      ]),
    );
  }
}

/// Full-screen ping moment in HUNT style: a blue sonar sweep with rings
/// rushing out from the middle and a glowing PING.
class PingFlash extends StatelessWidget {
  final double t; // seconds since the ping, 0..1.8
  final bool hunter;
  const PingFlash({super.key, required this.t, required this.hunter});

  @override
  Widget build(BuildContext context) {
    final a = t < 0.15 ? t / 0.15 : (t > 1.35 ? (1 - (t - 1.35) / 0.45).clamp(0.0, 1.0) : 1.0);
    final pop = Curves.easeOutBack.transform((t / 0.45).clamp(0.0, 1.0));
    const blue = Color(0xFF5CC8FF);
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: Opacity(
          opacity: a,
          child: CustomPaint(
            painter: _SonarPainter(t),
            child: Center(
              child: Transform.scale(
                scale: 0.8 + 0.2 * pop,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: blue.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: blue.withOpacity(0.6)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.radar, size: 16, color: blue),
                      SizedBox(width: 6),
                      Text(hunter ? 'RUNNERS REVEALED' : 'YOUR SPOT WAS SENT',
                          style: TextStyle(color: blue, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 2.2)),
                    ]),
                  ),
                  SizedBox(height: 10),
                  FittedBox(
                    child: ShaderMask(
                    shaderCallback: (r) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, blue],
                    ).createShader(r),
                    child: Text('PING',
                        style: display(96, weight: FontWeight.w900, color: Colors.white, letterSpacing: 6, shadows: [
                          Shadow(color: blue.withOpacity(0.9), blurRadius: 30),
                          Shadow(color: blue.withOpacity(0.6), blurRadius: 60),
                        ])),
                  ),
                  ),
                  SizedBox(height: 8),
                  Text(hunter ? 'Check the map. Go get them.' : 'Hunters saw where you were. Move!',
                      style: TextStyle(color: Colors.white.withOpacity(0.9), fontWeight: FontWeight.w700, fontSize: 16)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SonarPainter extends CustomPainter {
  final double t;
  _SonarPainter(this.t);

  @override
  void paint(Canvas c, Size s) {
    const blue = Color(0xFF5CC8FF);
    final o = s.center(Offset.zero);
    final maxR = s.longestSide * 0.75;
    // dark glass behind
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF05080D).withOpacity(0.80));
    c.drawCircle(
        o,
        maxR,
        Paint()
          ..shader = RadialGradient(colors: [blue.withOpacity(0.28), blue.withOpacity(0.0)], stops: const [0, 0.6])
              .createShader(Rect.fromCircle(center: o, radius: maxR)));
    // fixed radar grid
    final grid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = blue.withOpacity(0.16);
    for (var k = 1; k <= 4; k++) {
      c.drawCircle(o, s.shortestSide * 0.16 * k, grid);
    }
    c.drawLine(Offset(o.dx, 0), Offset(o.dx, s.height), grid);
    c.drawLine(Offset(0, o.dy), Offset(s.width, o.dy), grid);
    // rotating sweep
    final ang = t * 4.2 - pi / 2;
    final sweepR = s.shortestSide * 0.64;
    c.drawArc(
        Rect.fromCircle(center: o, radius: sweepR),
        ang - 0.9,
        0.9,
        true,
        Paint()
          ..shader = SweepGradient(
            startAngle: ang - 0.9,
            endAngle: ang,
            colors: [blue.withOpacity(0.0), blue.withOpacity(0.35)],
            transform: GradientRotation(0),
          ).createShader(Rect.fromCircle(center: o, radius: sweepR)));
    c.drawLine(o, o + Offset(cos(ang), sin(ang)) * sweepR,
        Paint()
          ..strokeWidth = 2
          ..color = blue.withOpacity(0.8));
    // rings rushing out
    for (var k = 0; k < 4; k++) {
      final u = (t - k * 0.16) / 1.3;
      if (u <= 0 || u >= 1) continue;
      c.drawCircle(
          o,
          maxR * Curves.easeOutCubic.transform(u),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * (1 - u) + 1
            ..color = blue.withOpacity(0.85 * (1 - u)));
    }
    // blips
    final rnd = Random(7);
    for (var i = 0; i < 6; i++) {
      final ba = rnd.nextDouble() * 2 * pi, br = s.shortestSide * (0.18 + rnd.nextDouble() * 0.42);
      final p = o + Offset(cos(ba), sin(ba)) * br;
      final lit = ((t * 4.2 - pi / 2 - ba) % (2 * pi)) < 1.2 ? 1.0 : 0.35;
      c.drawCircle(p, 4, Paint()..color = Colors.white.withOpacity(0.9 * lit));
      c.drawCircle(p, 10, Paint()..color = blue.withOpacity(0.35 * lit));
    }
  }

  @override
  bool shouldRepaint(_SonarPainter o) => o.t != t;
}
