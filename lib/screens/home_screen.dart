import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../levels.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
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
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        if (await confirmExit(context) && context.mounted) {
          await playExitAnimation(context);
          SystemNavigator.pop();
        }
      },
      child: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: userRef().snapshots(),
          builder: (context, snap) {
            final u = snap.data?.data() ?? {};
            final name = (u['name'] ?? 'Player') as String;
            final hx = ((u['hunterXp'] ?? 0) as num).toInt();
            final current = u['currentGame'] as String?;
            myPlan = activePlan(u);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Welcome back', style: TextStyle(color: HuntColors.muted)),
                      Text(name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                      decoration: BoxDecoration(
                        color: HuntColors.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: HuntColors.line),
                      ),
                      child: Row(children: [
                        Avatar('L${levelForXp(hx)}', photo: u['photo'] as String?,
                            color: HuntColors.hunter, bg: HuntColors.hunterSoft, size: 32),
                        const SizedBox(width: 8),
                        Text(hunterTitle(hx), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: card(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('Start a game',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: busy ? null : create,
                      icon: const Icon(Icons.add),
                      label: const Text('Create new game'),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: codeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                              labelText: 'Game code', hintText: 'e.g. HX42K'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 90,
                        height: 56,
                        child: OutlinedButton(
                            onPressed: busy ? null : join, child: const Text('Join')),
                      ),
                    ]),
                  ]),
                ),
                if (current != null) ...[
                  const SizedBox(height: 14),
                  _CurrentGame(code: current, onOpen: () => openLobby(current)),
                ],
                const SizedBox(height: 20),
                const Text('GAME MODES',
                    style: TextStyle(
                        color: HuntColors.muted, fontWeight: FontWeight.w600, letterSpacing: 1)),
                const SizedBox(height: 10),
                for (final m in gameModes)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: card(),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 4),
                      Text(m.info, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                    ]),
                  ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => FirebaseAuth.instance.signOut(),
                  child: const Text('Log out'),
                ),
              ],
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
          decoration: card(color: const Color(0xFF0E1630), border: const Color(0xFF2A3D6E)),
          child: Row(children: [
            Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(color: HuntColors.hider, shape: BoxShape.circle)),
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
