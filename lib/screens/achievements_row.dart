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
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: big, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                TextSpan(text: unit, style: const TextStyle(fontSize: 13, color: HuntColors.hunter, fontWeight: FontWeight.w800)),
              ])),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(color: HuntColors.muted, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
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
          const Divider(height: 1, color: HuntColors.line),
          row([
            cell(games == 0 ? '-' : '${(wins * 100 / games).round()}', games == 0 ? '' : '%', 'WIN RATE'),
            cell('$survived', ' of $games', 'NEVER CAUGHT'),
          ]),
          const Divider(height: 1, color: HuntColors.line),
          row([
            cell('${best ~/ 60}:${(best % 60).toString().padLeft(2, '0')}', '', 'BEST ESCAPE'),
            cell(far.first, far.length > 1 ? ' ${far[1]}' : '', 'FARTHEST'),
          ]),
          const Divider(height: 1, color: HuntColors.line),
          row([cell(v('topKmh').toStringAsFixed(1), ' km/h', 'TOP SPEED'), cell('${v('catches')}', '', 'TAGS')]),
        ]),
      ),
      const SizedBox(height: 22),
      Row(children: [
        const Text('Achievements', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const Spacer(),
        Text('${achDone(u)} of ${achLevels()}', style: const TextStyle(color: HuntColors.muted)),
      ]),
      const SizedBox(height: 4),
      const Text('Tap any row to see every level.', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
      const SizedBox(height: 12),
      Container(
        decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(20)),
        child: Column(children: [
          for (var i = 0; i < achievements.length; i++) ...[
            Builder(builder: (_) {
              final a = achievements[i];
              final t = a.tier(u);
              final val = a.value(u);
              final maxed = t == a.tiers.length;
              final next = maxed ? a.tiers.last : a.tiers[t];
              final col = t > 0 ? tierColors[t - 1] : HuntColors.muted;
              return InkWell(
                onTap: () => openAchievement(context, a, u),
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Row(children: [
                    Medal(a, t, size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Flexible(
                            child: Text(a.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          ),
                          if (t > 0) ...[
                            const SizedBox(width: 8),
                            Text(tierNames[t - 1],
                                style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w800)),
                          ],
                        ]),
                        Text(a.about,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                        const SizedBox(height: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: maxed ? 1 : (val / next).clamp(0.0, 1.0).toDouble(),
                            minHeight: 5,
                            color: maxed ? col : tierColors[t],
                            backgroundColor: HuntColors.raised,
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(maxed ? 'MAX' : '${_fmt(val)}/$next',
                          style: TextStyle(fontWeight: FontWeight.w800, color: maxed ? col : HuntColors.text)),
                      if (a.unit.isNotEmpty)
                        Text(a.unit, style: const TextStyle(color: HuntColors.muted, fontSize: 11)),
                    ]),
                  ]),
                ),
              );
            }),
            if (i < achievements.length - 1) const Divider(height: 1, indent: 76, color: HuntColors.line),
          ],
        ]),
      ),
      const SizedBox(height: 22),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: userRef().collection('history').orderBy('ms', descending: true).limit(5).snapshots(),
        builder: (context, hs) {
          final last = (hs.data?.docs ?? []).map((d) => ((d.data()['distM'] ?? 0) as num).toDouble()).toList().reversed.toList();
          final top = last.isEmpty ? 1.0 : max(1.0, last.reduce(max));
          final total = Prefs.useMiles ? totalM / 1609.34 : totalM / 1000;
          return Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1C2A36), Color(0xFF141418)],
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('DISTANCE MOVED',
                  style: TextStyle(color: HuntColors.hunter, fontSize: 12, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: total.toStringAsFixed(total < 10 ? 1 : 0),
                    style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900, height: 1)),
                TextSpan(
                    text: Prefs.useMiles ? ' mi' : ' km',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ])),
              const SizedBox(height: 6),
              Text('In $games rounds. Farthest in one: ${distText(v('farthestM').toDouble())}.',
                  style: const TextStyle(color: HuntColors.muted)),
              const SizedBox(height: 14),
              const Text('LAST 5 ROUNDS',
                  style: TextStyle(color: HuntColors.muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              SizedBox(
                height: 64,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (var i = 0; i < 5; i++)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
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

const _roman = ['I', 'II', 'III', 'IV', 'V'];

/// Medal: a faceted badge in the tier's metal colour with the icon and level.
class Medal extends StatelessWidget {
  final Ach a;
  final int tier; // 0 = locked
  final double size;
  const Medal(this.a, this.tier, {super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    final on = tier > 0;
    final c = on ? tierColors[tier - 1] : const Color(0xFF2E2E34);
    return SizedBox(
      width: size,
      height: size * 1.12,
      child: Stack(alignment: Alignment.topCenter, children: [
        CustomPaint(size: Size(size, size), painter: _MedalPainter(c, on)),
        SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Icon(a.icon, size: size * 0.4, color: on ? const Color(0xFF1A1A1E) : const Color(0xFF5A5A62)),
          ),
        ),
        Positioned(
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: on ? const Color(0xFF111114) : const Color(0xFF222226),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: on ? c : const Color(0xFF3A3A40), width: 1.2),
            ),
            child: on
                ? Text(_roman[tier - 1], style: TextStyle(color: c, fontSize: size * 0.16, fontWeight: FontWeight.w900))
                : Icon(Icons.lock, size: size * 0.16, color: const Color(0xFF6A6A72)),
          ),
        ),
      ]),
    );
  }
}

class _MedalPainter extends CustomPainter {
  final Color c;
  final bool on;
  _MedalPainter(this.c, this.on);

  Path hex(Size s, double inset) {
    final w = s.width, h = s.height;
    final r = (min(w, h) / 2) - inset;
    final o = Offset(w / 2, h / 2);
    final p = Path();
    for (var i = 0; i < 6; i++) {
      final a = -pi / 2 + i * pi / 3;
      final pt = o + Offset(cos(a) * r, sin(a) * r);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    if (on) {
      canvas.drawPath(
          hex(s, 0),
          Paint()
            ..color = c.withOpacity(0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }
    canvas.drawPath(
        hex(s, 1),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: on
                ? [Color.lerp(c, Colors.white, 0.45)!, c, Color.lerp(c, Colors.black, 0.35)!]
                : [const Color(0xFF34343A), const Color(0xFF26262B)],
          ).createShader(rect));
    canvas.drawPath(
        hex(s, s.width * 0.11),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = on ? Colors.white.withOpacity(0.45) : Colors.white10);
    if (on) {
      // light sweep
      final shine = Path()
        ..moveTo(s.width * 0.22, s.height * 0.2)
        ..lineTo(s.width * 0.5, s.height * 0.08)
        ..lineTo(s.width * 0.42, s.height * 0.3)
        ..close();
      canvas.drawPath(shine, Paint()..color = Colors.white.withOpacity(0.35));
    }
  }

  @override
  bool shouldRepaint(_MedalPainter o) => o.c != c || o.on != on;
}

/// Detail sheet: every level of one achievement and your progress.
Future<void> openAchievement(BuildContext context, Ach a, Map<String, dynamic> u) {
  final t = a.tier(u);
  final val = a.value(u);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: HuntColors.bg,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Medal(a, t, size: 110),
          const SizedBox(height: 12),
          Text(a.name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          Text(a.about, textAlign: TextAlign.center, style: const TextStyle(color: HuntColors.muted)),
          const SizedBox(height: 6),
          Text(t == 0 ? 'Not unlocked yet' : '${tierNames[t - 1]} level',
              style: TextStyle(color: t == 0 ? HuntColors.muted : tierColors[t - 1], fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          for (var i = 0; i < a.tiers.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Medal(a, i < t ? i + 1 : 0, size: 34),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${tierNames[i]} · ${a.tiers[i]}${a.unit.isEmpty ? '' : ' ${a.unit}'}',
                        style: TextStyle(fontWeight: FontWeight.w700, color: i < t ? HuntColors.text : HuntColors.muted)),
                    const SizedBox(height: 6),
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
                const SizedBox(width: 10),
                i < t
                    ? Icon(Icons.check_circle, color: tierColors[i], size: 20)
                    : Text('${_fmt(val)}/${a.tiers[i]}', style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
              ]),
            ),
        ]),
      ),
    ),
  );
}
