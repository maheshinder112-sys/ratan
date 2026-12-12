import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../achievements.dart';
import '../fx.dart';
import '../levels.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'leaderboard_screen.dart';
import 'lobby_screen.dart';
import 'profile_screen.dart';
import 'splash_screen.dart';
import 'subscription_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Plan myPlan = Plan.free;
  final shownBadges = <String>{};
  bool claiming = false;

  void checkBadges(Map<String, dynamic> u) {
    final seen = List<String>.from((u['seenBadges'] ?? const []) as List);
    final fresh = badges.where((b) => hasBadge(b, u) && !seen.contains(b.id) && !shownBadges.contains(b.id)).toList();
    if (fresh.isEmpty) return;
    for (final b in fresh) {
      shownBadges.add(b.id);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final b in fresh) {
        if (!mounted) return;
        showFx(context, 'BADGE UNLOCKED', icon: b.icon, color: b.color, sub: b.name);
        await Future.delayed(const Duration(milliseconds: 2000));
      }
      await userRef().set({'seenBadges': FieldValue.arrayUnion(fresh.map((b) => b.id).toList())}, SetOptions(merge: true));
    });
  }

  Future<void> claimBonus(Map<String, dynamic> u) async {
    if (claiming) return;
    setState(() => claiming = true);
    final today = dayNumber(DateTime.now());
    final last = ((u['lastBonusDay'] ?? 0) as num).toInt();
    final streak = last == today - 1 ? ((u['streak'] ?? 0) as num).toInt() + 1 : 1;
    final r = dailyReward(streak);
    final best = ((u['bestStreak'] ?? 0) as num).toInt();
    await userRef().set({
      'lastBonusDay': today,
      'streak': streak,
      'bestStreak': streak > best ? streak : best,
      'hunterXp': FieldValue.increment(r ~/ 2),
      'hiderXp': FieldValue.increment(r - r ~/ 2),
    }, SetOptions(merge: true));
    if (mounted) {
      setState(() => claiming = false);
      showFx(context, '+$r XP', icon: Icons.card_giftcard, color: HuntColors.gold, sub: 'Day $streak streak! Come back tomorrow');
    }
  }

  Widget bonusCard(Map<String, dynamic> u) {
    final today = dayNumber(DateTime.now());
    final last = ((u['lastBonusDay'] ?? 0) as num).toInt();
    final claimed = last == today;
    final streak = ((u['streak'] ?? 0) as num).toInt();
    final next = last == today - 1 ? streak + 1 : 1;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0xFF12060A), Color(0xFF2A0A10)]),
        border: Border.all(color: HuntColors.gold.withOpacity(0.6)),
      ),
      child: Row(children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(shape: BoxShape.circle, color: HuntColors.gold.withOpacity(0.15)),
          child: const Icon(Icons.card_giftcard, color: HuntColors.gold),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('DAILY BONUS',
                style: TextStyle(color: HuntColors.gold, fontWeight: FontWeight.w900, letterSpacing: 2.5)),
            const SizedBox(height: 2),
            Text(claimed ? '🔥 $streak-day streak · come back tomorrow' : 'Claim +${dailyReward(next)} XP · day $next',
                style: const TextStyle(color: Color(0xFFD8DCE6), fontSize: 13)),
          ]),
        ),
        if (!claimed)
          GestureDetector(
            onTap: () => claimBonus(u),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: HuntColors.gold, borderRadius: BorderRadius.circular(12)),
              child: Text(claiming ? '...' : 'CLAIM',
                  style: const TextStyle(color: Color(0xFF0A1020), fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            ),
          )
        else
          const Icon(Icons.check_circle, color: HuntColors.gold),
      ]),
    );
  }
  final codeCtrl = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // Account made before the user doc existed (or doc deleted): create it.
    final u = FirebaseAuth.instance.currentUser;
    GameService.ensureUser(u?.displayName ?? (u?.email ?? 'Player').split('@').first);
  }

  Future<void> openLobby(String code) async {
    await userRef().set({'currentGame': code}, SetOptions(merge: true));
    if (!mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => LobbyScreen(code: code)));
  }

  Future<void> join() async {
    final code = codeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) {
      toast(context, 'Enter a game code');
      return;
    }
    setState(() => busy = true);
    final err = await GameService.joinGame(code);
    setState(() => busy = false);
    if (!mounted) return;
    if (err != null) {
      toast(context, err);
      return;
    }
    openLobby(code);
  }

  Future<void> create() async {
    final settings = await showModalBottomSheet<_NewGame>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HuntColors.bg,
      builder: (_) => _NewGameSheet(plan: myPlan),
    );
    if (settings == null) return;
    setState(() => busy = true);
    try {
      final code = await GameService.createGame(
        modeId: settings.mode,
        durationMin: settings.duration,
        headStartMin: settings.headStart,
        zoneKm: settings.zoneKm,
        pingSec: settings.pingMin * 60,
        roomName: settings.name,
        hostPlan: myPlan.name,
      );
      await openLobby(code);
    } catch (e) {
      if (mounted) toast(context, 'Could not create game: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return _body(context);
  }

  Future<void> joinDialog() async {
    final code = await askText(context, 'Join a game', 'Game code');
    if (code == null || code.trim().isEmpty) return;
    codeCtrl.text = code;
    await join();
  }

  Widget levelBox(String label, int xp) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: HuntColors.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: HuntColors.muted, fontSize: 14)),
            const SizedBox(height: 4),
            Text('Lv ${levelForXp(xp)}',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
          ]),
        ),
      );

  Widget _body(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: userRef().snapshots(),
          builder: (context, snap) {
            final u = snap.data?.data() ?? {};
            final name = (u['name'] ?? 'Player') as String;
            final hx = ((u['hunterXp'] ?? 0) as num).toInt();
            final hdx = ((u['hiderXp'] ?? 0) as num).toInt();
            final current = u['currentGame'] as String?;
            myPlan = activePlan(u);
            if (snap.hasData) checkBadges(u);
            final today = dayNumber(DateTime.now());
            final last = ((u['lastBonusDay'] ?? 0) as num).toInt();
            final streak = last >= today - 1 ? ((u['streak'] ?? 0) as num).toInt() : 0;
            final canClaim = snap.hasData && last != today;
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Text('HUNT',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: 6)),
                  const Spacer(),
                  GestureDetector(
                    onTap: canClaim && !claiming ? () => claimBonus(u) : null,
                    child: Row(children: [
                      if (canClaim)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(color: HuntColors.hunter, shape: BoxShape.circle),
                        ),
                      Text('$streak',
                          style: const TextStyle(
                              color: HuntColors.hunter, fontSize: 20, fontWeight: FontWeight.w500)),
                      const SizedBox(width: 4),
                      const Icon(Icons.local_fire_department_outlined, color: HuntColors.hunter, size: 22),
                    ]),
                  ),
                ]),
                const SizedBox(height: 40),
                Text('Hey ${name.split(' ').first}',
                    style: const TextStyle(color: HuntColors.muted, fontSize: 16)),
                const SizedBox(height: 4),
                const Text('Ready to hunt?',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w600, height: 1.2)),
                const SizedBox(height: 28),
                Row(children: [
                  levelBox('Hunter', hx),
                  const SizedBox(width: 12),
                  levelBox('Hider', hdx),
                ]),
                if (canClaim) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton(
                      onPressed: claiming ? null : () => claimBonus(u),
                      child: Text('Claim daily bonus  +${dailyReward(last == today - 1 ? ((u['streak'] ?? 0) as num).toInt() + 1 : 1)} XP',
                          style: const TextStyle(color: HuntColors.muted)),
                    ),
                  ),
                ],
                const Spacer(),
                if (current != null) ...[
                  _CurrentGame(code: current, onOpen: () => openLobby(current)),
                  const SizedBox(height: 12),
                ],
                SizedBox(
                  height: 58,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
                    ),
                    onPressed: busy ? null : create,
                    child: Text(busy ? 'Please wait...' : 'Create game'),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 58,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w400),
                    ),
                    onPressed: busy ? null : joinDialog,
                    child: const Text('Join with code'),
                  ),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }
}

class _CurrentGame extends StatelessWidget {
  final String code;
  final VoidCallback onOpen;
  const _CurrentGame({required this.code, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: gameRef(code).snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data();
        if (d == null || d['status'] == 'finished') return const SizedBox.shrink();
        final g = Game(code, d);
        final live = g.status == 'running';
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: HuntColors.line)),
          child: Row(children: [
            Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(color: HuntColors.hunter, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Game $code · ${live ? 'live now' : 'lobby'}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            TextButton(onPressed: onOpen, child: const Text('Rejoin')),
          ]),
        );
      },
    );
  }
}

class _NewGame {
  final String mode;
  final int duration;
  final int headStart;
  final double zoneKm;
  final int pingMin;
  final String name;
  _NewGame(this.mode, this.duration, this.headStart, this.zoneKm, this.pingMin, this.name);
}

class _NewGameSheet extends StatefulWidget {
  final Plan plan;
  const _NewGameSheet({required this.plan});
  @override
  State<_NewGameSheet> createState() => _NewGameSheetState();
}

class _NewGameSheetState extends State<_NewGameSheet> {
  String mode = 'classic';
  int duration = 60;
  int headStart = 5;
  double zone = 1.5;
  int ping = 3;
  final nameCtrl = TextEditingController();

  Widget chips<T>(String label, List<T> values, T selected, String Function(T) fmt,
      ValueChanged<T> onPick) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: HuntColors.muted)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final v in values)
          ChoiceChip(
            label: Text(fmt(v)),
            selected: v == selected,
            onSelected: (_) => onPick(v),
          ),
      ]),
      const SizedBox(height: 16),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('New game', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            if (atLeast(widget.plan, Plan.pro)) ...[
              TextField(
                controller: nameCtrl,
                maxLength: 24,
                decoration: const InputDecoration(labelText: 'Room name (optional)', hintText: 'e.g. College Gang'),
              ),
              const SizedBox(height: 8),
            ],
            for (final m in gameModes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    if (proModes.contains(m.id) && !atLeast(widget.plan, Plan.pro)) {
                      Navigator.pop(context);
                      Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
                      return;
                    }
                    setState(() => mode = m.id);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: card(border: mode == m.id ? HuntColors.hunter : null),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (proModes.contains(m.id) && !atLeast(widget.plan, Plan.pro))
                          const PlanBadge('pro'),
                      ]),
                      Text(m.info, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                    ]),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            chips<int>('Game length', [30, 45, 60, if (atLeast(widget.plan, Plan.pro)) 90], duration, (v) => '$v min',
                (v) => setState(() => duration = v)),
            chips<int>('Hider head start', [2, 5, 10], headStart, (v) => '$v min',
                (v) => setState(() => headStart = v)),
            chips<int>('Location ping every', pingChoices(widget.plan), ping, (v) => '$v min',
                (v) => setState(() => ping = v)),
            chips<double>('Play area', areaChoices(widget.plan), zone, (v) => '$v km',
                (v) => setState(() => zone = v)),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pop(context, _NewGame(mode, duration, headStart, zone,
                      mode == 'night' && ping == 3 ? 5 : ping, nameCtrl.text.trim())),
              child: const Text('Create game'),
            ),
          ]),
        ),
      ),
    );
  }
}
