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
import 'mode_card.dart';
import 'gates.dart';
import '../ui/fx.dart';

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
        await Future.delayed(Duration(milliseconds: 2200));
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
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(colors: [HuntColors.surface, HuntColors.surface]),
        border: Border.all(color: HuntColors.gold.withOpacity(0.6)),
      ),
      child: Row(children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(shape: BoxShape.circle, color: HuntColors.gold.withOpacity(0.15)),
          child: Icon(Icons.card_giftcard, color: HuntColors.gold),
        ),
        SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('DAILY BONUS',
                style: TextStyle(color: HuntColors.gold, fontWeight: FontWeight.w900, letterSpacing: 2.5)),
            SizedBox(height: 2),
            Text(claimed ? '🔥 $streak-day streak · come back tomorrow' : 'Claim +${dailyReward(next)} XP · day $next',
                style: TextStyle(color: HuntColors.muted, fontSize: 13)),
          ]),
        ),
        if (!claimed)
          GestureDetector(
            onTap: () => claimBonus(u),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: HuntColors.gold, borderRadius: BorderRadius.circular(12)),
              child: Text(claiming ? '...' : 'CLAIM',
                  style: TextStyle(color: HuntColors.bg, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            ),
          )
        else
          Icon(Icons.check_circle, color: HuntColors.gold),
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
    final settings = await showGlassSheet<_NewGame>(
      context: context,
      isScrollControlled: true,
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
    final how = await showGlassSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Join a game', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          ),
          ListTile(
            leading: Icon(Icons.keyboard_outlined),
            title: Text('Enter the code'),
            onTap: () => Navigator.pop(ctx, 'code'),
          ),
          ListTile(
            leading: Icon(Icons.qr_code_scanner),
            title: Text('Scan the host\'s QR'),
            onTap: () => Navigator.pop(ctx, 'qr'),
          ),
          SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted || how == null) return;
    String? code;
    if (how == 'qr') {
      final raw = await Navigator.push<String>(
          context,
          MaterialPageRoute(
              builder: (_) => QrScanScreen(prefix: 'HUNTJOIN|', hint: 'Point at the QR in the host\'s lobby')));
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
              padding: EdgeInsets.fromLTRB(22, 16, 22, 104),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  PressScale(
                    onTap: () => shellTab.value = 3,
                    child: Container(
                      padding: EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: accentGradient(), begin: Alignment.topLeft, end: Alignment.bottomRight),
                      ),
                      child: Container(
                        padding: EdgeInsets.all(2),
                        decoration: BoxDecoration(color: HuntColors.bg, shape: BoxShape.circle),
                        child: Avatar(name.isEmpty ? 'P' : name[0].toUpperCase(),
                            photo: u['photo'] as String?, color: HuntColors.text, bg: HuntColors.raised, size: 38),
                      ),
                    ),
                  ),
                  Spacer(),
                  SeasonLogo(height: 28, emblem: false),
                  SizedBox(width: 8),
                  Text('HUNT', style: display(17, weight: FontWeight.w900, letterSpacing: 4)),
                  Spacer(),
                  PressScale(
                    onTap: canClaim && !claiming ? () => claimBonus(u) : null,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        color: streak > 0 ? null : HuntColors.raised,
                        gradient: streak > 0
                            ? LinearGradient(colors: [Color(0xFFFFA43D), Color(0xFFFF5A3D)])
                            : null,
                        boxShadow: streak > 0
                            ? [BoxShadow(color: Color(0xFFFF6A3D).withOpacity(0.35), blurRadius: 14, offset: Offset(0, 4))]
                            : null,
                      ),
                      child: Row(children: [
                        if (canClaim)
                          Container(
                            margin: EdgeInsets.only(right: 7),
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                                color: streak > 0 ? Colors.white : HuntColors.hunter, shape: BoxShape.circle),
                          ),
                        Icon(Icons.local_fire_department_rounded,
                            size: 18, color: streak > 0 ? Colors.white : HuntColors.muted),
                        SizedBox(width: 3),
                        Text('$streak',
                            style: display(14,
                                weight: FontWeight.w800, color: streak > 0 ? Colors.white : HuntColors.text)),
                      ]),
                    ),
                  ),
                ]),
                const HomeAnnouncement(),
                SizedBox(height: 26),
                Stack(clipBehavior: Clip.none, children: [
                  Positioned(
                    right: -78,
                    top: -36,
                    child: IgnorePointer(
                      child: Opacity(opacity: HuntColors.light ? 0.75 : 0.95, child: HeroRadar(size: 230)),
                    ),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Find them.',
                        style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, height: 1.02, letterSpacing: -0.8)),
                    Text('Or stay hidden.',
                        style: TextStyle(
                            fontSize: 42,
                            fontWeight: FontWeight.w900,
                            height: 1.02,
                            letterSpacing: -0.8,
                            color: HuntColors.muted)),
                    SizedBox(height: 10),
                    Text('Real-life hide and seek with your crew.',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: HuntColors.muted)),
                  ]),
                ]),
                Spacer(flex: 2),
                GestureDetector(
                  onTap: () => shellTab.value = 2,
                  child: SeasonArt(
                    season: currentSeason,
                    height: 130,
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Padding(
                          padding: EdgeInsets.only(left: 4, top: 2),
                          child: Text('FESTIVAL SEASON',
                              style: TextStyle(
                                  color: currentSeason.a, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w700)),
                        ),
                        Spacer(),
                        Glass(
                          padding: EdgeInsets.fromLTRB(14, 8, 8, 8),
                          radius: BorderRadius.circular(16),
                          tint: Colors.black,
                          opacity: 0.25,
                          blur: 12,
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(currentSeason.name,
                                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                                Text('Ends in ${countdown(seasonEnd().difference(DateTime.now()))}',
                                    style: TextStyle(color: Color(0xFFDADADA), fontSize: 12)),
                              ]),
                            ),
                            Icon(Icons.chevron_right, color: Colors.white),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
                Spacer(flex: 3),
                _Invites(onJoin: (code) async {
                  codeCtrl.text = code;
                  await join();
                }),
                if (current != null) ...[
                  _CurrentGame(code: current, onOpen: () => openLobby(current)),
                  SizedBox(height: 12),
                ],
                GlowButton(
                  label: busy ? 'Please wait...' : 'Create game',
                  icon: Icons.add_location_alt_rounded,
                  onTap: busy ? null : create,
                ),
                SizedBox(height: 12),
                PressScale(
                  scale: 0.98,
                  onTap: busy ? null : joinDialog,
                  child: Container(
                    padding: EdgeInsets.fromLTRB(12, 12, 14, 12),
                    decoration: card(),
                    child: Row(children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: HuntColors.hunter.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.qr_code_scanner_rounded, color: HuntColors.hunter, size: 24),
                      ),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Join game', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                          SizedBox(height: 1),
                          Text('Enter a code or scan the QR',
                              style: TextStyle(color: HuntColors.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(color: HuntColors.raised, shape: BoxShape.circle),
                        child: Icon(Icons.arrow_forward_rounded, color: HuntColors.text, size: 19),
                      ),
                    ]),
                  ),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TextButton.icon(
                    onPressed: () =>
                        Navigator.push(context, MaterialPageRoute(builder: (_) => HowItWorksScreen())),
                    icon: Icon(Icons.menu_book_rounded, size: 17, color: HuntColors.muted),
                    label: Text('How it works', style: TextStyle(color: HuntColors.muted)),
                  ),
                  Text('·', style: TextStyle(color: HuntColors.muted)),
                  TextButton(
                    onPressed: () async {
                      final r = await Navigator.push<String>(
                          context, MaterialPageRoute(builder: (_) => DemoScreen()));
                      if (r == 'host') create();
                      if (r == 'join') joinDialog();
                    },
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.play_circle_rounded, size: 17, color: HuntColors.hunter),
                      SizedBox(width: 6),
                      Text('Try a demo', style: TextStyle(color: HuntColors.hunter)),
                    ]),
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
      AnimationController(vsync: this, duration: Duration(seconds: 3))..repeat();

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
      ..color = Color(0xFF2A2C33);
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
        if (fresh.isEmpty) return SizedBox.shrink();
        return Column(children: [
          for (final d in fresh)
            Container(
              margin: EdgeInsets.only(bottom: 12),
              padding: EdgeInsets.fromLTRB(16, 10, 8, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: HuntColors.hunter.withOpacity(0.6)),
              ),
              child: Row(children: [
                Icon(Icons.mail_outline, color: HuntColors.hunter, size: 20),
                SizedBox(width: 12),
                Expanded(
                  child: Text('${d.data()['fromName'] ?? 'A friend'} invited you',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                TextButton(
                  onPressed: () => d.reference.delete(),
                  child: Text('Later', style: TextStyle(color: HuntColors.muted)),
                ),
                TextButton(
                  onPressed: () async {
                    final code = (d.data()['code'] ?? '') as String;
                    await d.reference.delete();
                    await onJoin(code);
                  },
                  child: Text('Join'),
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
        if (d == null || d['status'] == 'finished') return SizedBox.shrink();
        final g = Game(code, d);
        final live = g.status == 'running';
        return Container(
          padding: EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: HuntColors.line)),
          child: Row(children: [
            Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: HuntColors.hunter, shape: BoxShape.circle)),
            SizedBox(width: 12),
            Expanded(
              child: Text('Game $code · ${live ? 'live now' : 'lobby'}',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            TextButton(onPressed: onOpen, child: Text('Rejoin')),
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
      Text(label, style: TextStyle(color: HuntColors.muted)),
      SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final v in values)
          ChoiceChip(
            label: Text(fmt(v)),
            selected: v == selected,
            onSelected: (_) => onPick(v),
          ),
      ]),
      SizedBox(height: 16),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('New game', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            SizedBox(height: 16),
            if (atLeast(widget.plan, Plan.pro)) ...[
              TextField(
                controller: nameCtrl,
                maxLength: 24,
                decoration: InputDecoration(labelText: 'Room name (optional)', hintText: 'e.g. College Gang'),
              ),
              SizedBox(height: 8),
            ],
            for (final m in gameModes)
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: ModeCard(
                  m,
                  selected: mode == m.id,
                  locked: proModes.contains(m.id) && !atLeast(widget.plan, Plan.pro),
                  onTap: () {
                    if (proModes.contains(m.id) && !atLeast(widget.plan, Plan.pro)) {
                      Navigator.pop(context);
                      Navigator.push(context,
                          MaterialPageRoute(builder: (_) => SubscriptionScreen()));
                      return;
                    }
                    setState(() => mode = m.id);
                  },
                ),
              ),
            SizedBox(height: 8),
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
              child: Text('Create game'),
            ),
          ]),
        ),
      ),
    );
  }
}
