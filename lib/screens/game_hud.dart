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

/// The ping moment: a calm, classic card in the middle with a small radar,
/// over a soft dim and one thin ring rolling out.
class PingFlash extends StatelessWidget {
  final double t; // seconds since the ping, 0..1.8
  final bool hunter;
  const PingFlash({super.key, required this.t, required this.hunter});

  @override
  Widget build(BuildContext context) {
    final a = t < 0.18 ? t / 0.18 : (t > 1.35 ? (1 - (t - 1.35) / 0.45).clamp(0.0, 1.0) : 1.0);
    final pop = Curves.easeOutCubic.transform((t / 0.35).clamp(0.0, 1.0));
    const blue = Color(0xFF5CC8FF);
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: Opacity(
          opacity: a,
          child: CustomPaint(
            painter: _RingPainter(t),
            child: Center(
              child: Transform.scale(
                scale: 0.92 + 0.08 * pop,
                child: Container(
                  width: 250,
                  padding: EdgeInsets.fromLTRB(22, 22, 22, 20),
                  decoration: BoxDecoration(
                    color: const Color(0xF20F1217),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Colors.white.withOpacity(0.10)),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 30, offset: Offset(0, 10))],
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(width: 74, height: 74, child: CustomPaint(painter: _MiniRadar(t))),
                    SizedBox(height: 14),
                    Text('PING', style: display(38, weight: FontWeight.w900, color: Colors.white, letterSpacing: 10)),
                    SizedBox(height: 6),
                    Container(width: 36, height: 2, color: blue),
                    SizedBox(height: 10),
                    Text(hunter ? 'Runners revealed' : 'Your spot was sent',
                        style: TextStyle(color: blue, fontWeight: FontWeight.w800, fontSize: 14.5)),
                    SizedBox(height: 3),
                    Text(hunter ? 'Check the map.' : 'Hunters saw where you were. Move.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white.withOpacity(0.7), fontWeight: FontWeight.w600, fontSize: 13)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double t;
  _RingPainter(this.t);
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = Colors.black.withOpacity(0.45));
    final o = s.center(Offset.zero);
    final u = (t / 1.5).clamp(0.0, 1.0);
    if (u < 1) {
      c.drawCircle(
          o,
          130 + s.longestSide * 0.6 * Curves.easeOutCubic.transform(u),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFF5CC8FF).withOpacity(0.6 * (1 - u)));
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.t != t;
}

class _MiniRadar extends CustomPainter {
  final double t;
  _MiniRadar(this.t);
  @override
  void paint(Canvas c, Size s) {
    const blue = Color(0xFF5CC8FF);
    final o = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    c.drawCircle(o, r, Paint()..color = blue.withOpacity(0.10));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = blue.withOpacity(0.45);
    c.drawCircle(o, r - 1, line);
    c.drawCircle(o, r * 0.62, line);
    c.drawCircle(o, r * 0.25, line);
    final ang = t * 4 - pi / 2;
    c.drawArc(
        Rect.fromCircle(center: o, radius: r - 1),
        ang - 1.0,
        1.0,
        true,
        Paint()
          ..shader = SweepGradient(startAngle: ang - 1.0, endAngle: ang, colors: [blue.withOpacity(0), blue.withOpacity(0.55)])
              .createShader(Rect.fromCircle(center: o, radius: r)));
    c.drawLine(o, o + Offset(cos(ang), sin(ang)) * (r - 1), Paint()
      ..strokeWidth = 2
      ..color = blue);
    for (final (a, d) in [(0.8, 0.55), (2.6, 0.78), (4.4, 0.4)]) {
      final p = o + Offset(cos(a), sin(a)) * r * d;
      final lit = ((ang - a) % (2 * pi)) < 1.4;
      c.drawCircle(p, 3, Paint()..color = Colors.white.withOpacity(lit ? 1 : 0.35));
    }
  }

  @override
  bool shouldRepaint(_MiniRadar o) => o.t != t;
}
