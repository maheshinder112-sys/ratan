import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../levels.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  int tab = 0; // 0 hunters, 1 hiders

  @override
  Widget build(BuildContext context) {
    final field = tab == 0 ? 'hunterXp' : 'hiderXp';
    final accent = tab == 0 ? const Color(0xFFE6E9F0) : const Color(0xFF9DAAC4);
    return Scaffold(
      appBar: AppBar(title: const Text('LEADERBOARD', style: TextStyle(letterSpacing: 4, fontWeight: FontWeight.w900))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Segmented(
            labels: const ['Top Hunters', 'Top Hiders'],
            index: tab,
            activeColors: const [HuntColors.hunterSoft, HuntColors.hiderSoft],
            onChanged: (i) => setState(() => tab = i),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .orderBy(field, descending: true)
                .limit(50)
                .snapshots(),
            builder: (context, snap) {
              final docs = snap.data?.docs ?? [];
              if (snap.connectionState == ConnectionState.waiting && docs.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (docs.isEmpty) {
                return const Center(
                    child: Text('No players yet', style: TextStyle(color: HuntColors.muted)));
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                itemCount: docs.length,
                itemBuilder: (_, i) {
                  final u = docs[i].data();
                  final xp = ((u[field] ?? 0) as num).toInt();
                  final me = docs[i].id == myUid;
                  final medal = i == 0
                      ? const Color(0xFFE6E9F0)
                      : i == 1
                          ? const Color(0xFFCDD3DE)
                          : i == 2
                              ? const Color(0xFFB8C0D0)
                              : null;
                  final plan = activePlan(u).name;
                  return TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 300 + 40 * (i.clamp(0, 12))),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, child) =>
                        Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child)),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: card(
                        color: me ? accent.withOpacity(0.10) : null,
                        border: me ? accent : (medal ?? HuntColors.line),
                      ),
                      child: Row(children: [
                        SizedBox(
                          width: 36,
                          child: medal != null
                              ? Icon(Icons.emoji_events, color: medal, size: 28)
                              : Text('#${i + 1}',
                                  style: const TextStyle(
                                      fontFamily: 'monospace', fontWeight: FontWeight.w800, color: HuntColors.muted)),
                        ),
                        const SizedBox(width: 6),
                        Avatar(Player({'name': u['name'] ?? '?'}).initials,
                            color: HuntColors.text, bg: HuntColors.raised, size: 44, photo: u['photo'] as String?),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Flexible(
                                child: Text(me ? '${u['name'] ?? 'Player'} (you)' : '${u['name'] ?? 'Player'}',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: plan == 'vip' ? HuntColors.gold : HuntColors.text)),
                              ),
                              PlanBadge(plan),
                            ]),
                            Text(
                                'Lv ${levelForXp(xp)} · ${tab == 0 ? hunterTitle(xp) : hiderTitle(xp)}',
                                style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                          ]),
                        ),
                        Text('$xp XP',
                            style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, color: accent)),
                      ]),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
