import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../achievements2.dart';
import '../prefs.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

String _fmt(double v) => v >= 10 || v == v.roundToDouble() ? v.floor().toString() : v.toStringAsFixed(1);

/// Stats grid, tiered achievements and the distance card for the profile.
class StatsBlock extends StatelessWidget {
  final Map<String, dynamic> u;
  const StatsBlock({super.key, required this.u});

  num v(String k) => (u[k] ?? 0) as num;

  @override
  Widget build(BuildContext context) {
    final games = v('games').toInt();
    final wins = v('wins').toInt();
    final survived = v('survived').toInt();
    final best = v('bestEscapeMs').toInt() ~/ 1000;
    final totalM = v('totalM').toDouble();

    Widget cell(String big, String unit, String label) => Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 14, horizontal: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: big, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                TextSpan(text: unit, style: TextStyle(fontSize: 13, color: HuntColors.hunter, fontWeight: FontWeight.w800)),
              ])),
              SizedBox(height: 2),
              Text(label, style: TextStyle(color: HuntColors.muted, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
            ]),
          ),
        );
    Widget row(List<Widget> c) => IntrinsicHeight(
          child: Row(children: [c[0], Container(width: 1, color: HuntColors.line), c[1]]),
        );
    final far = distText(v('farthestM').toDouble()).split(' ');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(20)),
        child: Column(children: [
          row([cell('$games', '', 'ROUNDS'), cell('$wins', '', 'WON')]),
          Divider(height: 1, color: HuntColors.line),
          row([
            cell(games == 0 ? '-' : '${(wins * 100 / games).round()}', games == 0 ? '' : '%', 'WIN RATE'),
            cell('$survived', ' of $games', 'NEVER CAUGHT'),
          ]),
          Divider(height: 1, color: HuntColors.line),
          row([
            cell('${best ~/ 60}:${(best % 60).toString().padLeft(2, '0')}', '', 'BEST ESCAPE'),
            cell(far.first, far.length > 1 ? ' ${far[1]}' : '', 'FARTHEST'),
          ]),
          Divider(height: 1, color: HuntColors.line),
          row([cell(v('topKmh').toStringAsFixed(1), ' km/h', 'TOP SPEED'), cell('${v('catches')}', '', 'TAGS')]),
        ]),
      ),
      SizedBox(height: 22),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 0, 14),
        decoration: BoxDecoration(
          color: HuntColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: HuntColors.hunter.withOpacity(0.55), width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Row(children: [
              Text('ACHIEVEMENTS',
                  style: TextStyle(color: HuntColors.muted, fontSize: 12, letterSpacing: 1.8, fontWeight: FontWeight.w900)),
              const Spacer(),
              Text('${achDone(u)} of ${achLevels()}', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
            ]),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 14),
              itemCount: achievements.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final a = achievements[i];
                final t = a.tier(u);
                return GestureDetector(
                  onTap: () => openAchievement(context, a, u),
                  child: Container(
                    width: 104,
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                    decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(16)),
                    child: Stack(clipBehavior: Clip.none, children: [
                      Column(children: [
                        Center(child: Medal(a, t, size: 62)),
                        const Spacer(),
                        Text(a.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: HuntColors.text)),
                      ]),
                      if (t > 0)
                        Positioned(
                          right: -2,
                          top: -6,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(color: HuntColors.danger, shape: BoxShape.circle),
                            child: const Icon(Icons.check, size: 12, color: Colors.white),
                          ),
                        ),
                    ]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
      SizedBox(height: 22),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: userRef().collection('history').orderBy('ms', descending: true).limit(5).snapshots(),
        builder: (context, hs) {
          final last = (hs.data?.docs ?? []).map((d) => ((d.data()['distM'] ?? 0) as num).toDouble()).toList().reversed.toList();
          final top = last.isEmpty ? 1.0 : max(1.0, last.reduce(max));
          final total = Prefs.useMiles ? totalM / 1609.34 : totalM / 1000;
          return Container(
            padding: EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: HuntColors.line),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: HuntColors.light
                    ? [Color(0xFFDDEFFB), Colors.white]
                    : [Color(0xFF1C2A36), Color(0xFF141418)],
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('DISTANCE MOVED',
                  style: TextStyle(color: HuntColors.hunter, fontSize: 12, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
              SizedBox(height: 4),
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: total.toStringAsFixed(total < 10 ? 1 : 0),
                    style: TextStyle(fontSize: 56, fontWeight: FontWeight.w900, height: 1)),
                TextSpan(
                    text: Prefs.useMiles ? ' mi' : ' km',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ])),
              SizedBox(height: 6),
              Text('In $games rounds. Farthest in one: ${distText(v('farthestM').toDouble())}.',
                  style: TextStyle(color: HuntColors.muted)),
              SizedBox(height: 14),
              Text('LAST 5 ROUNDS',
                  style: TextStyle(color: HuntColors.muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
              SizedBox(height: 8),
              SizedBox(
                height: 64,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (var i = 0; i < 5; i++)
                    Expanded(
                      child: Container(
                        margin: EdgeInsets.symmetric(horizontal: 3),
                        height: i < last.length ? max(6.0, 64 * last[i] / top) : 6,
                        decoration: BoxDecoration(
                          color: i == last.length - 1 ? HuntColors.text : HuntColors.hunter.withOpacity(i < last.length ? 0.55 : 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                ]),
              ),
            ]),
          );
        },
      ),
    ]);
  }
}

String _short(int n) => n >= 1000 ? '${n ~/ 1000}K' : '$n';

/// Shield badge in the achievement's colour, with the level number on a ribbon
/// and a tick when earned. Grey with a lock until the first level.
class Medal extends StatelessWidget {
  final Ach a;
  final int tier; // 0 = locked
  final double size;
  const Medal(this.a, this.tier, {super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    final on = tier > 0;
    final c = on ? a.color : const Color(0xFF8B8B93);
    return SizedBox(
      width: size,
      height: size * 1.12,
      child: Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
        CustomPaint(size: Size(size, size * 1.12), painter: _ShieldPainter(c, on, tier)),
        Positioned(
          top: size * 0.2,
          child: Icon(a.icon, size: size * 0.38, color: Colors.white.withOpacity(on ? 1 : 0.7)),
        ),
        Positioned(
          bottom: size * 0.12,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: size * 0.1, vertical: 1),
            decoration: BoxDecoration(
              color: Color.lerp(c, Colors.black, 0.45),
              borderRadius: BorderRadius.circular(4),
            ),
            child: on
                ? Text(_short(a.tiers[tier - 1]),
                    style: TextStyle(color: Colors.white, fontSize: size * 0.15, fontWeight: FontWeight.w900))
                : Icon(Icons.lock, size: size * 0.15, color: Colors.white70),
          ),
        ),
      ]),
    );
  }
}

class _ShieldPainter extends CustomPainter {
  final Color c;
  final bool on;
  final int tier;
  _ShieldPainter(this.c, this.on, this.tier);

  Path shield(Size s, double i) {
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(w * 0.5, i)
      ..lineTo(w * 0.88 - i * 0.4, h * 0.12 + i * 0.6)
      ..lineTo(w * 0.88 - i * 0.6, h * 0.55)
      ..quadraticBezierTo(w * 0.86, h * 0.8, w * 0.5, h - i * 1.6)
      ..quadraticBezierTo(w * 0.14, h * 0.8, w * 0.12 + i * 0.6, h * 0.55)
      ..lineTo(w * 0.12 + i * 0.4, h * 0.12 + i * 0.6)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    if (tier >= 3) {
      // laurel wings for the top level
      final wing = Paint()..color = const Color(0xFFF0C95A);
      for (final side in [-1.0, 1.0]) {
        for (var k = 0; k < 3; k++) {
          final cx = s.width * (0.5 + side * (0.42 + k * 0.03));
          final cy = s.height * (0.45 + k * 0.14);
          canvas.save();
          canvas.translate(cx, cy);
          canvas.rotate(side * (0.5 + k * 0.25));
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: s.width * 0.14, height: s.width * 0.28), wing);
          canvas.restore();
        }
      }
    }
    canvas.drawPath(
        shield(s, 0),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(c, Colors.white, on ? 0.35 : 0.15)!, c, Color.lerp(c, Colors.black, 0.3)!],
          ).createShader(rect));
    canvas.drawPath(
        shield(s, s.width * 0.08),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = Colors.white.withOpacity(on ? 0.55 : 0.3));
    if (tier >= 2) {
      canvas.drawCircle(Offset(s.width * 0.5, s.height * 0.07), s.width * 0.05, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_ShieldPainter o) => o.c != c || o.on != on || o.tier != tier;
}

/// Detail sheet: every level of one achievement and your progress.
Future<void> openAchievement(BuildContext context, Ach a, Map<String, dynamic> u) {
  final t = a.tier(u);
  final val = a.value(u);
  return showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Medal(a, t, size: 110),
          SizedBox(height: 12),
          Text(a.name, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          Text(a.about, textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted)),
          SizedBox(height: 6),
          Text(t == 0 ? 'Not unlocked yet' : '${tierNames[t - 1]} level',
              style: TextStyle(color: t == 0 ? HuntColors.muted : tierColors[t - 1], fontWeight: FontWeight.w800)),
          SizedBox(height: 18),
          for (var i = 0; i < a.tiers.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Medal(a, i < t ? i + 1 : 0, size: 34),
                SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${tierNames[i]} · ${a.tiers[i]}${a.unit.isEmpty ? '' : ' ${a.unit}'}',
                        style: TextStyle(fontWeight: FontWeight.w700, color: i < t ? HuntColors.text : HuntColors.muted)),
                    SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: (val / a.tiers[i]).clamp(0.0, 1.0).toDouble(),
                        minHeight: 5,
                        color: tierColors[i],
                        backgroundColor: HuntColors.raised,
                      ),
                    ),
                  ]),
                ),
                SizedBox(width: 10),
                i < t
                    ? Icon(Icons.check_circle, color: tierColors[i], size: 20)
                    : Text('${_fmt(val)}/${a.tiers[i]}', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
              ]),
            ),
        ]),
      ),
    ),
  );
}
