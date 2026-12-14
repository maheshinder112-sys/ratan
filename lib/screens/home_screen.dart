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
import '../achievements2.dart';
import 'demo_screen.dart';
import 'qr_scan_screen.dart';
import 'how_it_works.dart';
import 'main_shell.dart';
import '../seasons.dart';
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

  bool achChecking = false;

  /// Celebrates any achievement level reached since last time.
  void checkBadges(Map<String, dynamic> u) {
    if (achChecking) return;
    final now = {for (final a in achievements) a.id: a.tier(u)};
    final saved = u['achTiers'];
    if (saved is! Map) {
      achChecking = true;
      userRef().set({'achTiers': now}, SetOptions(merge: true)).whenComplete(() => achChecking = false);
      return;
    }
    final fresh = [
      for (final a in achievements)
        if ((now[a.id] ?? 0) > ((saved[a.id] ?? 0) as num).toInt()) a,
    ];
    if (fresh.isEmpty) return;
    achChecking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final a in fresh) {
        if (!mounted) break;
        final t = now[a.id]!;
        HapticFeedback.heavyImpact();
        showFx(context, 'ACHIEVEMENT', icon: a.icon, color: tierColors[t - 1], sub: '${a.name} · ${tierNames[t - 1]}');
        await Future.delayed(const Duration(milliseconds: 2200));
      }
      await userRef().set({'achTiers': now}, SetOptions(merge: true));
      achChecking = false;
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
      ...seasonXp(r),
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
        gradient: const LinearGradient(colors: [Color(0xFF18181B), Color(0xFF18181B)]),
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
                  style: const TextStyle(color: Color(0xFF0E0E10), fontWeight: FontWeight.w900, letterSpacing: 1.5)),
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
        shrink: settings.shrink,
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
    final how = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: HuntColors.bg,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Join a game', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          ),
          ListTile(
            leading: const Icon(Icons.keyboard_outlined),
            title: const Text('Enter the code'),
            onTap: () => Navigator.pop(ctx, 'code'),
          ),
          ListTile(
            leading: const Icon(Icons.qr_code_scanner),
            title: const Text('Scan the host\'s QR'),
            onTap: () => Navigator.pop(ctx, 'qr'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted || how == null) return;
    String? code;
    if (how == 'qr') {
      final raw = await Navigator.push<String>(
          context,
          MaterialPageRoute(
              builder: (_) => const QrScanScreen(prefix: 'HUNTJOIN|', hint: 'Point at the QR in the host\'s lobby')));
      code = raw?.split('|').last;
    } else {
      code = await askText(context, 'Join a game', 'Game code');
    }
    if (code == null || code.trim().isEmpty) return;
    codeCtrl.text = code;
    await join();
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
            final hdx = ((u['hiderXp'] ?? 0) as num).toInt();
            final current = u['currentGame'] as String?;
            myPlan = activePlan(u);
            if (snap.hasData) checkBadges(u);

            final today = dayNumber(DateTime.now());
            final last = ((u['lastBonusDay'] ?? 0) as num).toInt();
            final streak = last >= today - 1 ? ((u['streak'] ?? 0) as num).toInt() : 0;
            final canClaim = snap.hasData && last != today;
            return LayoutBuilder(builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
              child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 104),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Avatar(name.isEmpty ? 'P' : name[0].toUpperCase(),
                      photo: u['photo'] as String?, color: HuntColors.text, bg: HuntColors.raised, size: 40),
                  const Spacer(),
                  const SeasonLogo(height: 30, emblem: false),
                  const SizedBox(width: 8),
                  const Text('HUNT',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 6)),
                  const Spacer(),
                  GestureDetector(
                    onTap: canClaim && !claiming ? () => claimBonus(u) : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(30)),
                      child: Row(children: [
                        if (canClaim)
                          Container(
                            margin: const EdgeInsets.only(right: 7),
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(color: HuntColors.hunter, shape: BoxShape.circle),
                          ),
                        Text('$streak', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 4),
                        const Icon(Icons.local_fire_department_outlined, size: 18),
                      ]),
                    ),
                  ),
                ]),
                const SizedBox(height: 28),
                const Text('Find them.',
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1.1)),
                const Text('Or stay hidden.',
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1.1, color: Color(0xFF6E7078))),
                const Spacer(flex: 2),
                GestureDetector(
                  onTap: () => shellTab.value = 2,
                  child: SeasonArt(
                    season: currentSeason,
                    height: 130,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('FESTIVAL SEASON',
                                style: TextStyle(
                                    color: currentSeason.a, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w700)),
                            const Spacer(),
                            Text(currentSeason.name,
                                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                            Text('Ends in ${countdown(seasonEnd().difference(DateTime.now()))}',
                                style: const TextStyle(color: Color(0xFFDADADA), fontSize: 12)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right),
                      ]),
                    ),
                  ),
                ),
                const Spacer(flex: 3),
                _Invites(onJoin: (code) async {
                  codeCtrl.text = code;
                  await join();
                }),
                if (current != null) ...[
                  _CurrentGame(code: current, onOpen: () => openLobby(current)),
                  const SizedBox(height: 12),
                ],
                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    onPressed: busy ? null : create,
                    child: Text(busy ? 'Please wait...' : 'Create game'),
                  ),
                ),
                const SizedBox(height: 12),
                Material(
                  color: HuntColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: busy ? null : joinDialog,
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(20, 16, 18, 16),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Join game', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                            SizedBox(height: 2),
                            Text('Enter a code', style: TextStyle(color: Color(0xFF6E7078), fontSize: 13)),
                          ]),
                        ),
                        Icon(Icons.arrow_forward, color: HuntColors.hunter, size: 22),
                      ]),
                    ),
                  ),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TextButton(
                    onPressed: () =>
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const HowItWorksScreen())),
                    child: const Text('How it works', style: TextStyle(color: HuntColors.muted)),
                  ),
                  const Text('·', style: TextStyle(color: HuntColors.muted)),
                  TextButton(
                    onPressed: () async {
                      final r = await Navigator.push<String>(
                          context, MaterialPageRoute(builder: (_) => const DemoScreen()));
                      if (r == 'host') create();
                      if (r == 'join') joinDialog();
                    },
                    child: const Text('Try a demo', style: TextStyle(color: HuntColors.muted)),
                  ),
                ]),
              ]),
            )))));
          },
        ),
      ),
    );
  }
}

class _Radar extends StatefulWidget {
  const _Radar();
  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      height: 170,
      child: AnimatedBuilder(
        animation: c,
        builder: (_, __) => CustomPaint(painter: _RadarPainter(c.value)),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double t;
  _RadarPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero);
    final r = size.width / 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF2A2C33);
    canvas.drawCircle(o, r - 1, ring);
    canvas.drawCircle(o, r * 0.64, ring);
    canvas.drawCircle(o, r * 0.3, ring);
    final pulse = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = HuntColors.hunter.withOpacity((1 - t) * 0.5);
    canvas.drawCircle(o, r * 0.08 + (r - r * 0.08) * t, pulse);
    canvas.drawCircle(o, 6, Paint()..color = HuntColors.hunter);
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.t != t;
}

class _Invites extends StatelessWidget {
  final Future<void> Function(String code) onJoin;
  const _Invites({required this.onJoin});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: invitesRef.where('to', isEqualTo: myUid).snapshots(),
      builder: (context, snap) {
        final fresh = (snap.data?.docs ?? [])
            .where((d) => nowMs() - ((d.data()['ms'] ?? 0) as num).toInt() < 30 * 60000)
            .toList();
        if (fresh.isEmpty) return const SizedBox.shrink();
        return Column(children: [
          for (final d in fresh)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: HuntColors.hunter.withOpacity(0.6)),
              ),
              child: Row(children: [
                const Icon(Icons.mail_outline, color: HuntColors.hunter, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${d.data()['fromName'] ?? 'A friend'} invited you',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                TextButton(
                  onPressed: () => d.reference.delete(),
                  child: const Text('Later', style: TextStyle(color: HuntColors.muted)),
                ),
                TextButton(
                  onPressed: () async {
                    final code = (d.data()['code'] ?? '') as String;
                    await d.reference.delete();
                    await onJoin(code);
                  },
                  child: const Text('Join'),
                ),
              ]),
            ),
        ]);
      },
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
                  style: const TextStyle(fontWeight: FontWeight.w700)),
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
  final double shrink;
  _NewGame(this.mode, this.duration, this.headStart, this.zoneKm, this.pingMin, this.name, this.shrink);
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
  double? shrink;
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
            chips<int>('Location ping every', [...pingChoices(widget.plan), 0], ping,
                (v) => v == 0 ? 'Off' : '$v min', (v) => setState(() => ping = v)),
            chips<double>('Play area', [...areaChoices(widget.plan), 0.0], zone,
                (v) => v == 0 ? 'No zone' : '$v km', (v) => setState(() => zone = v)),
            if (zone > 0)
              chips<double>('Zone shrinks', [0.0, 0.25, 0.5, 0.75], shrink ?? (mode == 'zone' ? 0.5 : 0.0),
                  (v) => v == 0 ? 'Never' : (v == 0.25 ? 'Slow' : (v == 0.5 ? 'Medium' : 'Fast')),
                  (v) => setState(() => shrink = v)),
            ElevatedButton(
              onPressed: () => Navigator.pop(
                  context,
                  _NewGame(mode, duration, headStart, zone, mode == 'night' && ping == 3 ? 5 : ping,
                      nameCtrl.text.trim(), zone == 0 ? 0 : (shrink ?? (mode == 'zone' ? 0.5 : 0.0)))),
              child: const Text('Create game'),
            ),
          ]),
        ),
      ),
    );
  }
}
