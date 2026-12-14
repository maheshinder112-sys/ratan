import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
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
    if (g.modeId == 'imposter') {
      if (players.length < 3) {
        toast(context, 'Imposter needs at least 3 players');
        return;
      }
    } else if (hunters == 0 || hiders == 0) {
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
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
                    decoration: card(),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(g.isHost ? 'Game code · you are hosting' : 'Game code',
                              style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(widget.code,
                                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, letterSpacing: 4)),
                          ),
                        ]),
                      ),
                      TextButton(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: widget.code));
                          toast(context, 'Code copied');
                        },
                        child: const Text('Copy'),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Scan to join'),
                            content: Column(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                                child: QrImageView(data: 'HUNTJOIN|${widget.code}', size: 220, padding: EdgeInsets.zero),
                              ),
                              const SizedBox(height: 12),
                              Text(widget.code,
                                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 4)),
                              const Text('Friends tap Join, then Scan QR', style: TextStyle(color: HuntColors.muted)),
                            ]),
                            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
                          ),
                        ),
                        icon: const Icon(Icons.qr_code_2),
                        label: const Text('Show QR'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Share.share(
                            'Join my HUNT game${g.roomName.isNotEmpty ? ' "${g.roomName}"' : ''}! Open HUNT, tap Join and use code ${widget.code}'),
                        icon: const Icon(Icons.ios_share),
                        label: const Text('Invite'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: card(),
                    child: Row(children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(14)),
                        child: Icon(
                            const {
                                  'classic': Icons.travel_explore,
                                  'zone': Icons.radio_button_checked,
                                  'night': Icons.nightlight_outlined,
                                  'infection': Icons.coronavirus_outlined,
                                  'imposter': Icons.theater_comedy_outlined,
                                }[g.modeId] ??
                                Icons.travel_explore),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('GAME MODE',
                              style: TextStyle(color: HuntColors.muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w700)),
                          Text(g.mode.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          Text(g.mode.info, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  _HouseRules(game: g, host: g.isHost),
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
                  if (g.isHost && !canAddTeam && g.teams.length < 6 && g.modeId != 'imposter')
                    OutlinedButton(
                      onPressed: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
                      child: const Text('More teams — PRO'),
                    ),
                  if (g.isHost && canAddTeam && g.modeId != 'imposter')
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
                            fontWeight: FontWeight.w700,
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


/// Presets and steppers for round length, head start, pings and zone size.
class _HouseRules extends StatelessWidget {
  final Game game;
  final bool host;
  const _HouseRules({required this.game, required this.host});

  static const presets = [
    ('Quick', 15, 2, 120, 0.8),
    ('Standard', 30, 3, 180, 1.5),
    ('Big park', 60, 5, 300, 3.0),
  ];

  Future<void> set(Map<String, dynamic> v) => gameRef(game.code).update(v);

  @override
  Widget build(BuildContext context) {
    final plan = planFromString(game.hostPlan);
    final pings = [0, 60, 120, 180, 300, 600];
    final pingIdx = max(0, pings.indexOf(game.pingMs ~/ 1000));
    String pingLabel(int sec) => sec == 0 ? 'Off' : (sec < 60 ? '$sec s' : 'every ${sec ~/ 60} min');
    final current = presets.indexWhere((p) =>
        p.$2 == game.durationMin && p.$3 == game.headStartMin && p.$4 == game.pingMs ~/ 1000 && p.$5 == game.zoneKm);

    Widget stepper(String label, String value, VoidCallback? minus, VoidCallback? plus) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
            ),
            if (host)
              Container(
                decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  IconButton(onPressed: minus, icon: const Icon(Icons.remove), visualDensity: VisualDensity.compact),
                  Container(width: 1, height: 22, color: HuntColors.line),
                  IconButton(onPressed: plus, icon: const Icon(Icons.add), visualDensity: VisualDensity.compact),
                ]),
              ),
          ]),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Text('House rules', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const Spacer(),
        if (!host) const Text('Set by the host', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
      ]),
      if (host) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          for (var i = 0; i < presets.length; i++)
            ChoiceChip(
              label: Text(presets[i].$1),
              selected: current == i,
              onSelected: (_) {
                final p = presets[i];
                set({
                  'durationMin': min(p.$2, maxMinutes(plan)),
                  'headStartMin': p.$3,
                  'pingSec': p.$4,
                  'zoneKm': p.$5,
                });
              },
            ),
        ]),
      ],
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: card(),
        child: Column(children: [
          stepper(
            'Round length',
            '${game.durationMin} min',
            game.durationMin > 5 ? () => set({'durationMin': game.durationMin - 5}) : null,
            game.durationMin + 5 <= maxMinutes(plan) ? () => set({'durationMin': game.durationMin + 5}) : null,
          ),
          const Divider(height: 1, color: HuntColors.line),
          stepper(
            'Head start',
            game.headStartMin == 0 ? 'None' : '${game.headStartMin} min',
            game.headStartMin > 0 ? () => set({'headStartMin': game.headStartMin - 1}) : null,
            game.headStartMin < 10 ? () => set({'headStartMin': game.headStartMin + 1}) : null,
          ),
          const Divider(height: 1, color: HuntColors.line),
          stepper(
            'Pings',
            pingLabel(game.pingMs ~/ 1000),
            pingIdx > 0 ? () => set({'pingSec': pings[pingIdx - 1]}) : null,
            pingIdx < pings.length - 1 ? () => set({'pingSec': pings[pingIdx + 1]}) : null,
          ),
          const Divider(height: 1, color: HuntColors.line),
          stepper(
            'Zone size',
            game.zoneKm == 0 ? 'No zone' : '${game.zoneKm} km',
            game.zoneKm > 0 ? () => set({'zoneKm': game.zoneKm <= 0.5 ? 0.0 : game.zoneKm - 0.5}) : null,
            game.zoneKm < (plan == Plan.free ? 3.0 : 5.0)
                ? () => set({'zoneKm': game.zoneKm == 0 ? 0.5 : game.zoneKm + 0.5})
                : null,
          ),
        ]),
      ),
    ]);
  }
}
