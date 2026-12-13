import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../levels.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'challenges.dart';
import '../seasons.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  int tab = 0; // 0 this month, 1 hunters, 2 hiders

  @override
  Widget build(BuildContext context) {
    final field = tab == 0 ? 's_${seasonKey()}' : (tab == 1 ? 'hunterXp' : 'hiderXp');
    final accent = tab == 0 ? const Color(0xFFF2F2F2) : const Color(0xFFF2F2F2);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Row(children: [
            const Text('Ranks', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
            const Spacer(),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(currentSeason.name, style: TextStyle(color: currentSeason.a, fontWeight: FontWeight.w600)),
              Text('ends in ${countdown(seasonEnd().difference(DateTime.now()))}',
                  style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
          child: Material(
            color: HuntColors.surface,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Weekly challenges'),
              subtitle: const Text('Earn bonus XP this week', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChallengesScreen())),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Segmented(
            labels: const ['Season', 'Hunters', 'Hiders'],
            index: tab,
            activeColors: const [HuntColors.raised, HuntColors.hunterSoft, HuntColors.hiderSoft],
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
                return Center(
                    child: Text(tab == 0 ? 'No one has scored this season yet. Play a game!' : 'No players yet',
                        style: const TextStyle(color: HuntColors.muted)));
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                itemCount: docs.length,
                itemBuilder: (_, i) {
                  final u = docs[i].data();
                  final xp = ((u[field] ?? 0) as num).toInt();
                  final me = docs[i].id == myUid;
                  final medal = i == 0
                      ? const Color(0xFFF2F2F2)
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
                                tab == 0
                                    ? currentSeason.name
                                    : 'Lv ${levelForXp(xp)} · ${tab == 1 ? hunterTitle(xp) : hiderTitle(xp)}',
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
      ),
    );
  }
}
