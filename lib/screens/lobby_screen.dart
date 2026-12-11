import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'game_screen.dart';
import 'result_screen.dart';

class LobbyScreen extends StatefulWidget {
  final String code;
  const LobbyScreen({super.key, required this.code});
  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  bool moved = false;
  bool starting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final err = await LocationService.instance.ensurePermission();
      if (err != null && mounted) toast(context, err);
    });
  }

  void goTo(Widget screen) {
    if (moved) return;
    moved = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => screen));
      }
    });
  }

  Future<void> start(Game g, List<Player> players) async {
    final hunters = players.where((p) => p.isHunter).length;
    final hiders = players.where((p) => !p.isHunter).length;
    if (hunters == 0 || hiders == 0) {
      toast(context, 'Kam se kam 1 hunter aur 1 hider chahiye');
      return;
    }
    setState(() => starting = true);
    final err = await LocationService.instance.ensurePermission();
    if (err != null) {
      if (mounted) toast(context, err);
      setState(() => starting = false);
      return;
    }
    final pos = await LocationService.instance.current();
    await GameService.startGame(widget.code, g, lat: pos?.latitude, lng: pos?.longitude);
  }

  Future<void> leave() async {
    if (!await confirm(context, 'Game chhodna hai?', 'Aap is game se bahar ho jaoge.')) return;
    await GameService.leaveGame(widget.code);
    await userRef().set({'currentGame': FieldValue.delete()}, SetOptions(merge: true));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: gameRef(widget.code).snapshots(),
      builder: (context, gs) {
        final gd = gs.data?.data();
        if (gd == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final g = Game(widget.code, gd);
        if (g.status == 'running') goTo(GameScreen(code: widget.code));
        if (g.status == 'finished') goTo(ResultScreen(code: widget.code));

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: playersRef(widget.code).snapshots(),
          builder: (context, ps) {
            final players = (ps.data?.docs ?? []).map((d) => Player(d.data())).toList();
            return Scaffold(
              appBar: AppBar(
                title: Text(g.mode.name),
                actions: [
                  TextButton(onPressed: leave, child: const Text('Leave')),
                ],
              ),
              body: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: widget.code));
                      toast(context, 'Code copy ho gaya — doston ko bhejo');
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: card(),
                      child: Row(children: [
                        const Expanded(
                          child: Text('Game code (tap karke copy karo)',
                              style: TextStyle(color: HuntColors.muted)),
                        ),
                        Text(widget.code,
                            style: const TextStyle(
                                fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 3)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${g.durationMin} min · ping har ${g.pingMs ~/ 60000} min · head start ${g.headStartMin} min · area ${g.zoneKm} km',
                    style: const TextStyle(color: HuntColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  for (var i = 0; i < g.teams.length; i++)
                    _TeamCard(
                      name: g.teams[i]['name'] as String,
                      hunter: g.teams[i]['role'] == 'hunter',
                      players: players.where((p) => p.team == i).toList(),
                      mine: players.any((p) => p.uid == myUid && p.team == i),
                      onJoin: () => GameService.switchTeam(widget.code, g, i),
                    ),
                  if (g.isHost && g.teams.length < 6)
                    Row(children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => GameService.addTeam(widget.code, g, 'hider'),
                          child: const Text('+ Hider team'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => GameService.addTeam(widget.code, g, 'hunter'),
                          child: const Text('+ Hunter team'),
                        ),
                      ),
                    ]),
                  const SizedBox(height: 20),
                  if (g.isHost)
                    ElevatedButton(
                      onPressed: starting ? null : () => start(g, players),
                      child: Text(starting ? 'Shuru ho raha hai...' : 'Start game'),
                    )
                  else
                    const Center(
                      child: Text('Host ke game start karne ka wait karo...',
                          style: TextStyle(color: HuntColors.muted)),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _TeamCard extends StatelessWidget {
  final String name;
  final bool hunter;
  final List<Player> players;
  final bool mine;
  final VoidCallback onJoin;
  const _TeamCard({
    required this.name,
    required this.hunter,
    required this.players,
    required this.mine,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    final c = hunter ? HuntColors.hunter : HuntColors.hider;
    final soft = hunter ? HuntColors.hunterSoft : HuntColors.hiderSoft;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: card(
        color: hunter ? const Color(0xFF1E150D) : const Color(0xFF0F1D27),
        border: hunter ? const Color(0xFF5A3212) : const Color(0xFF1F4A63),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(hunter ? Icons.gps_fixed : Icons.visibility_off, color: c, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(name,
                style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          if (!mine)
            TextButton(onPressed: onJoin, child: const Text('Is team mein jao'))
          else
            const Text('Aapki team', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
        ]),
        const SizedBox(height: 6),
        if (players.isEmpty)
          const Text('Abhi koi nahi', style: TextStyle(color: HuntColors.muted)),
        for (final p in players)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Avatar(p.initials, color: c, bg: soft),
              const SizedBox(width: 10),
              Expanded(
                child: Text(p.uid == myUid ? '${p.name} (aap)' : p.name,
                    style: const TextStyle(fontWeight: FontWeight.w500)),
              ),
              Text(p.title, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
          ),
      ]),
    );
  }
}
