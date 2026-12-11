import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../levels.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int path = 0; // 0 hunter, 1 hider

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Levels')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userRef().snapshots(),
        builder: (context, snap) {
          final u = snap.data?.data() ?? {};
          final name = (u['name'] ?? 'Player') as String;
          final hunting = path == 0;
          final xp = ((hunting ? u['hunterXp'] : u['hiderXp']) ?? 0) as num;
          final level = levelForXp(xp.toInt());
          final ranks = hunting ? hunterRanks : hiderRanks;
          final current = rankFor(ranks, level);
          final next = xpForLevel(level + 1);
          final prev = xpForLevel(level);
          final frac = ((xp - prev) / (next - prev)).clamp(0.0, 1.0).toDouble();
          final accent = hunting ? HuntColors.hunter : HuntColors.hider;
          final initials = Player({'name': name}).initials;

          Widget stat(String v, String l) => Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: card(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    Text(l, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                  ]),
                ),
              );

          return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
            Row(children: [
              Avatar(initials, color: accent, bg: hunting ? HuntColors.hunterSoft : HuntColors.hiderSoft, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  Text('Level $level · ${current.name}',
                      style: const TextStyle(color: HuntColors.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Text('${xp.toInt()} / $next XP',
                  style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
              const Spacer(),
              Text('Level ${level + 1} ke liye ${next - xp.toInt()} XP',
                  style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: frac,
                minHeight: 10,
                color: accent,
                backgroundColor: const Color(0xFF222935),
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              stat('${u['games'] ?? 0}', 'Games'),
              const SizedBox(width: 10),
              stat('${u['catches'] ?? 0}', 'Catches'),
              const SizedBox(width: 10),
              stat('${u['survived'] ?? 0}', 'Bach gaye'),
            ]),
            const SizedBox(height: 16),
            Segmented(
              labels: const ['Hunter path', 'Hider path'],
              index: path,
              activeColors: const [HuntColors.hunterSoft, HuntColors.hiderSoft],
              onChanged: (i) => setState(() => path = i),
            ),
            const SizedBox(height: 12),
            for (final r in ranks)
              Builder(builder: (_) {
                final isNow = r == current;
                final unlocked = level >= r.minLevel;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: card(
                    color: isNow ? (hunting ? const Color(0xFF1E150D) : const Color(0xFF0F1D27)) : null,
                    border: isNow ? accent : const Color(0xFF222935),
                  ),
                  child: Row(children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: HuntColors.bg, borderRadius: BorderRadius.circular(10)),
                      child: Text('${r.minLevel}',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: unlocked ? accent : HuntColors.muted)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.name,
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isNow ? accent : (unlocked ? HuntColors.text : HuntColors.muted))),
                        Text(r.perk, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                      ]),
                    ),
                    Text(isNow ? 'Abhi' : (unlocked ? 'Unlocked' : 'Lv ${r.minLevel}'),
                        style: const TextStyle(color: HuntColors.muted, fontSize: 11)),
                  ]),
                );
              }),
          ]);
        },
      ),
    );
  }
}
