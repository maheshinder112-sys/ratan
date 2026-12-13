import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../fx.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'lobby_screen.dart';
import 'replay_map.dart';

class ResultScreen extends StatefulWidget {
  final String code;
  const ResultScreen({super.key, required this.code});
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  List<Player> players = [];
  Map<String, dynamic> game = {};
  bool rematching = false;

  Future<void> rematch() async {
    setState(() => rematching = true);
    try {
      final g = Game(widget.code, game);
      final code = await GameService.createGame(
        modeId: g.modeId,
        durationMin: g.durationMin,
        headStartMin: g.headStartMin,
        zoneKm: g.zoneKm,
        pingSec: g.pingMs ~/ 1000,
        roomName: g.roomName,
        hostPlan: g.hostPlan,
      );
      await userRef().set({'currentGame': code}, SetOptions(merge: true));
      if (!mounted) return;
      toast(context, 'Rematch ready! Share code $code with your friends');
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => LobbyScreen(code: code)));
    } catch (e) {
      if (mounted) toast(context, 'Could not create rematch');
    }
    if (mounted) setState(() => rematching = false);
  }
  int? earned;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    await LocationService.instance.stop();
    final snap = await playersRef(widget.code).get();
    players = snap.docs.map((d) => Player(d.data())).toList();
    game = (await gameRef(widget.code).get()).data() ?? {};
    final me = players.where((p) => p.uid == myUid);
    int xp = 0;
    if (me.isNotEmpty) xp = await GameService.awardEndXp(widget.code, me.first);
    await userRef().set({'currentGame': FieldValue.delete()}, SetOptions(merge: true));
    if (mounted) setState(() => earned = xp);
  }

  @override
  Widget build(BuildContext context) {
    final survivors = players.where((p) => p.role == 'hider' && !p.caught).toList();
    final hidersWin = survivors.isNotEmpty;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: Sparks(color: hidersWin ? HuntColors.hider : HuntColors.hunter)),
        SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 24),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Icon(hidersWin ? Icons.visibility_off : Icons.gps_fixed,
                size: 72, color: hidersWin ? HuntColors.hider : HuntColors.hunter),
          ),
          const SizedBox(height: 16),
          Text(hidersWin ? 'Hiders win!' : 'Hunters win!',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (earned != null)
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: earned!),
              duration: const Duration(milliseconds: 1200),
              builder: (_, v, __) => Text('+$v XP',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: HuntColors.gold)),
            ),
          Text(earned == null ? 'Adding XP...' : 'added to your level',
              textAlign: TextAlign.center,
              style: const TextStyle(color: HuntColors.muted, fontSize: 16)),
          if ((game['endReason'] ?? '') != '') ...[
            const SizedBox(height: 12),
            Text('${game['endReason']}',
                textAlign: TextAlign.center, style: const TextStyle(color: HuntColors.danger)),
          ],
          const SizedBox(height: 28),
          const Text('Replay', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text('Everyone\'s route in this game', style: TextStyle(color: HuntColors.muted, fontSize: 13)),
          const SizedBox(height: 12),
          if (players.isNotEmpty) ReplayMap(players: players),
          const SizedBox(height: 24),
          for (final p in players)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: card(),
              child: Row(children: [
                Avatar(p.initials, photo: p.photo,
                    color: p.isHunter ? HuntColors.hunter : HuntColors.hider,
                    bg: p.isHunter ? HuntColors.hunterSoft : HuntColors.hiderSoft),
                const SizedBox(width: 12),
                Expanded(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                Text(
                  p.role == 'hider' ? (p.caught ? 'Caught' : 'Survived') : 'Hunter',
                  style: const TextStyle(color: HuntColors.muted),
                ),
              ]),
            ),
          const SizedBox(height: 20),
          if (game['hostId'] == myUid && atLeast(planFromString(game['hostPlan'] as String?), Plan.pro)) ...[
            OutlinedButton.icon(
              onPressed: rematching ? null : rematch,
              icon: const Icon(Icons.replay),
              label: const Text('Rematch (same settings)'),
            ),
            const SizedBox(height: 10),
          ],
          ElevatedButton(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            child: const Text('Back to home'),
          ),
        ]),
      ),
      ]),
    );
  }
}
