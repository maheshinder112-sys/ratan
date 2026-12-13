import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../plans.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'friends.dart';
import 'game_screen.dart';
import 'result_screen.dart';
import 'subscription_screen.dart';
import 'zone_picker.dart';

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
      toast(context, 'You need at least 1 hunter and 1 hider');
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
    if (!await confirm(context, 'Leave this game?', 'You will be removed from this game.')) return;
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
            final hostPlan = planFromString(
                players.where((p) => p.uid == g.hostId).map((p) => p.plan).firstOrNull);
            final canAddTeam = g.teams.length < maxTeams(hostPlan);
            return Scaffold(
              appBar: AppBar(
                title: Text(g.roomName.isNotEmpty ? g.roomName : g.mode.name),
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
                      toast(context, 'Code copied — send it to your friends');
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: card(),
                      child: Row(children: [
                        const Expanded(
                          child: Text('Game code (tap to copy)',
                              style: TextStyle(color: HuntColors.muted)),
                        ),
                        Text(widget.code,
                            style: const TextStyle(
                                fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 3)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () => launchUrl(
                        Uri.parse('https://wa.me/?text=${Uri.encodeComponent('Join my HUNT game! 🐺 Open HUNT, tap Join and enter code: ${widget.code}')}'),
                        mode: LaunchMode.externalApplication),
                    child: Container(
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F2F2),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [BoxShadow(color: const Color(0xFFF2F2F2).withOpacity(0.3), blurRadius: 16)],
                      ),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.share, color: Color(0xFF0E0E10)),
                        SizedBox(width: 10),
                        Text('INVITE ON WHATSAPP',
                            style: TextStyle(color: Color(0xFF0E0E10), fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (g.isHost) ...[
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => ZonePickerScreen(game: g))),
                      icon: const Icon(Icons.radio_button_unchecked),
                      label: Text(g.d['zoneSet'] == true ? 'Play zone set · change' : 'Set play zone on map'),
                    ),
                    const SizedBox(height: 8),
                  ],
                  OutlinedButton.icon(
                    onPressed: () => inviteFriendsSheet(context, widget.code),
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('Invite friends in HUNT'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${g.durationMin} min · ${g.pingsOff ? 'pings off' : 'ping every ${g.pingMs ~/ 60000} min'} · head start ${g.headStartMin} min · ${g.hasZone ? 'area ${g.zoneKm} km' : 'no zone'}',
                    style: const TextStyle(color: HuntColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text('${players.length} / ${maxPlayers(planFromString(g.hostPlan))} players · ${g.mode.name}',
                      style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                  const SizedBox(height: 16),
                  for (var i = 0; i < g.teams.length; i++)
                    _TeamCard(
                      name: g.teams[i]['name'] as String,
                      hunter: g.teams[i]['role'] == 'hunter',
                      players: players.where((p) => p.team == i).toList(),
                      mine: players.any((p) => p.uid == myUid && p.team == i),
                      onJoin: () => GameService.switchTeam(widget.code, g, i),
                    ),
                  if (g.isHost && !canAddTeam && g.teams.length < 6)
                    OutlinedButton(
                      onPressed: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
                      child: const Text('More teams — PRO'),
                    ),
                  if (g.isHost && canAddTeam)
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
                      child: Text(starting ? 'Starting...' : 'Start game'),
                    )
                  else
                    const Center(
                      child: Text('Waiting for the host to start the game...',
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
        color: hunter ? const Color(0xFF1A0E12) : const Color(0xFF1A1D26),
        border: hunter ? const Color(0xFF3A404C) : const Color(0xFF3A404C),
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
            TextButton(onPressed: onJoin, child: const Text('Join this team'))
          else
            const Text('Your team', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
        ]),
        const SizedBox(height: 6),
        if (players.isEmpty)
          const Text('No one yet', style: TextStyle(color: HuntColors.muted)),
        for (final p in players)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Avatar(p.initials, color: c, bg: soft, photo: p.photo),
              const SizedBox(width: 10),
              Expanded(
                child: Row(children: [
                  Flexible(
                    child: Text(p.uid == myUid ? '${p.name} (you)' : p.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: p.plan == 'vip' ? HuntColors.gold : HuntColors.text)),
                  ),
                  PlanBadge(p.plan),
                ]),
              ),
              Text(p.title, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
          ),
      ]),
    );
  }
}
