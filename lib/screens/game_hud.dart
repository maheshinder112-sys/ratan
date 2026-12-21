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

/// Full-screen flash when a ping goes out.
class PingFlash extends StatelessWidget {
  final double t; // seconds since the ping, 0..1.8
  final bool hunter;
  const PingFlash({super.key, required this.t, required this.hunter});

  @override
  Widget build(BuildContext context) {
    final a = t < 0.12 ? t / 0.12 : (t > 1.3 ? (1 - (t - 1.3) / 0.5).clamp(0.0, 1.0) : 1.0);
    final s = 0.85 + 0.15 * Curves.easeOutBack.transform((t / 0.4).clamp(0.0, 1.0));
    const red = Color(0xFFC81E1E);
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: Opacity(
        opacity: a,
        child: Container(
          color: red.withOpacity(0.95),
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: 28),
          child: Transform.scale(
            scale: s,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hunter ? 'RUNNERS REVEALED' : 'YOUR SPOT WAS SENT',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 2.5)),
              SizedBox(height: 4),
              FittedBox(child: Text('Ping!', style: display(110, weight: FontWeight.w900, color: Colors.white))),
              Text(hunter ? 'Check the map. Go get them.' : 'Hunters can see where you were. Move!',
                  style: TextStyle(color: Colors.white.withOpacity(0.85), fontWeight: FontWeight.w700, fontSize: 15)),
            ]),
          ),
        ),
      ),
      ),
    );
  }
}
