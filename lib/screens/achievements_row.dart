import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../prefs.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

class _Ach {
  final String name;
  final IconData icon;
  final String field;
  final List<int> tiers;
  final double div; // to show metres as km
  const _Ach(this.name, this.icon, this.field, this.tiers, {this.div = 1});
}

const _achs = [
  _Ach('Distance', Icons.route_outlined, 'totalM', [1, 10, 50, 100, 500], div: 1000),
  _Ach('Tags', Icons.back_hand_outlined, 'catches', [1, 5, 25, 100, 250]),
  _Ach('Rounds', Icons.timer_outlined, 'games', [1, 10, 25, 100, 250]),
  _Ach('Escapes', Icons.visibility_off_outlined, 'survived', [1, 5, 25, 100]),
  _Ach('Wins', Icons.emoji_events_outlined, 'wins', [1, 10, 50, 100]),
  _Ach('Streak', Icons.local_fire_department_outlined, 'bestStreak', [3, 7, 30, 100]),
];

const _tierColors = [Color(0xFFB08D57), Color(0xFFC0C6CF), Color(0xFFE8C872), Color(0xFF8FD3FF), Color(0xFFB9A2FF)];

String _short(int n) => n >= 1000 ? '${n ~/ 1000}K' : '$n';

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
        Text(
            '${_achs.fold<int>(0, (a, x) => a + x.tiers.where((t) => v(x.field) / x.div >= t).length)} of ${_achs.fold<int>(0, (a, x) => a + x.tiers.length)}',
            style: const TextStyle(color: HuntColors.muted)),
      ]),
      const SizedBox(height: 10),
      SizedBox(
        height: 150,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _achs.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final a = _achs[i];
            final have = v(a.field) / a.div;
            final tier = a.tiers.where((t) => have >= t).length; // 0 = none yet
            final next = tier < a.tiers.length ? a.tiers[tier] : a.tiers.last;
            final col = tier == 0 ? const Color(0xFF3A3A40) : _tierColors[min(tier - 1, _tierColors.length - 1)];
            return GestureDetector(
              onTap: () => toast(
                  context,
                  tier == a.tiers.length
                      ? '${a.name}: maxed out!'
                      : '${a.name}: ${have.floor()} / $next for the next level'),
              child: Container(
                width: 118,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: HuntColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: tier > 0 ? col.withOpacity(0.6) : Colors.transparent),
                ),
                child: Column(children: [
                  SizedBox(
                    width: 62,
                    height: 70,
                    child: CustomPaint(
                      painter: _Shield(col),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(a.icon, size: 24, color: tier > 0 ? Colors.black87 : HuntColors.muted),
                          Text(_short(tier == 0 ? a.tiers.first : a.tiers[tier - 1]),
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: tier > 0 ? Colors.black87 : HuntColors.muted)),
                        ]),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(tier == a.tiers.length ? 'Maxed' : '${have.floor()} / $next',
                      style: const TextStyle(color: HuntColors.muted, fontSize: 11)),
                ]),
              ),
            );
          },
        ),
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

class _Shield extends CustomPainter {
  final Color c;
  _Shield(this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final p = Path()
      ..moveTo(w / 2, 0)
      ..lineTo(w, h * 0.18)
      ..lineTo(w, h * 0.58)
      ..quadraticBezierTo(w, h * 0.82, w / 2, h)
      ..quadraticBezierTo(0, h * 0.82, 0, h * 0.58)
      ..lineTo(0, h * 0.18)
      ..close();
    canvas.drawPath(p, Paint()..color = c);
    canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withOpacity(0.25));
  }

  @override
  bool shouldRepaint(_Shield o) => o.c != c;
}
