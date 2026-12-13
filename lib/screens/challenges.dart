import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../fx.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

class Challenge {
  final String id;
  final String title;
  final String stat; // games, catches, survived
  final int goal;
  final int xp;
  const Challenge(this.id, this.title, this.stat, this.goal, this.xp);
}

const weeklyChallenges = [
  Challenge('play3', 'Play 3 games', 'games', 3, 80),
  Challenge('play7', 'Play 7 games', 'games', 7, 200),
  Challenge('catch3', 'Catch 3 hiders', 'catches', 3, 120),
  Challenge('catch8', 'Catch 8 hiders', 'catches', 8, 300),
  Challenge('survive2', 'Survive 2 games as a hider', 'survived', 2, 150),
  Challenge('survive5', 'Survive 5 games as a hider', 'survived', 5, 350),
];

class ChallengesScreen extends StatelessWidget {
  const ChallengesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final wk = weekKey();
    final now = DateTime.now();
    final daysLeft = 8 - now.weekday;
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly challenges')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userRef().snapshots(),
        builder: (context, snap) {
          final u = snap.data?.data() ?? {};
          final claimed = List<String>.from((u['wc_$wk'] ?? const []) as List);
          return ListView(padding: const EdgeInsets.all(20), children: [
            Text('Resets in $daysLeft day${daysLeft == 1 ? '' : 's'} · rewards are XP only',
                style: const TextStyle(color: HuntColors.muted)),
            const SizedBox(height: 16),
            for (final c in weeklyChallenges)
              Builder(builder: (_) {
                final have = ((u['w_${wk}_${c.stat}'] ?? 0) as num).toInt();
                final done = have >= c.goal;
                final got = claimed.contains(c.id);
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(16),
                  decoration: card(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(c.title, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 16))),
                      Text('+${c.xp} XP', style: const TextStyle(color: HuntColors.muted)),
                    ]),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (have / c.goal).clamp(0.0, 1.0).toDouble(),
                        minHeight: 6,
                        color: HuntColors.hunter,
                        backgroundColor: HuntColors.raised,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(children: [
                      Text('${have > c.goal ? c.goal : have} / ${c.goal}',
                          style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                      const Spacer(),
                      if (got)
                        const Text('Claimed', style: TextStyle(color: HuntColors.muted))
                      else if (done)
                        TextButton(
                          onPressed: () async {
                            await GameService.claimChallenge(c.id, c.xp);
                            if (context.mounted) {
                              showFx(context, '+${c.xp} XP', icon: Icons.emoji_events_outlined, sub: c.title);
                            }
                          },
                          child: const Text('Claim'),
                        ),
                    ]),
                  ]),
                );
              }),
          ]);
        },
      ),
    );
  }
}
