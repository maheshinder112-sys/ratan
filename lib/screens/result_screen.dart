import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../fx.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../ui/fx.dart';
import '../widgets.dart';
import 'lobby_screen.dart';
import 'replay_map.dart';
import 'share_card.dart';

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
    final imp = game['mode'] == 'imposter';
    final hidersWin = imp ? game['winner'] == 'crew' : survivors.isNotEmpty;
    final meList = players.where((p) => p.uid == myUid);
    final iWon = !imp &&
        meList.isNotEmpty &&
        (meList.first.isHunter && meList.first.d['caughtBy'] == null ? !hidersWin : (hidersWin && !meList.first.caught));
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: Sparks(color: hidersWin ? HuntColors.hider : HuntColors.hunter)),
        Positioned.fill(child: ConfettiLayer(shot: iWon && earned != null ? 1 : 0, from: const Alignment(0, -0.45))),
        SafeArea(
        child: ListView(padding: EdgeInsets.all(24), children: [
          SizedBox(height: 24),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Icon(hidersWin ? Icons.visibility_off : Icons.gps_fixed,
                size: 72, color: hidersWin ? HuntColors.hider : HuntColors.hunter),
          ),
          SizedBox(height: 16),
          Text(imp ? (hidersWin ? 'The crew wins!' : 'The imposter wins!') : (hidersWin ? 'Hiders win!' : 'Hunters win!'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1.1)),
          SizedBox(height: 8),
          if (earned != null)
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: earned!),
              duration: Duration(milliseconds: 1200),
              builder: (_, v, __) => Text('+$v XP',
                  textAlign: TextAlign.center,
                  style: display(30, weight: FontWeight.w900, color: HuntColors.hunter)),
            ),
          Text(earned == null ? 'Adding XP...' : 'added to your level',
              textAlign: TextAlign.center,
              style: TextStyle(color: HuntColors.muted, fontSize: 16)),
          if ((game['endReason'] ?? '') != '') ...[
            SizedBox(height: 12),
            Text('${game['endReason']}',
                textAlign: TextAlign.center, style: TextStyle(color: HuntColors.danger)),
          ],
          SizedBox(height: 18),
          if (players.any((p) => p.uid == myUid))
            OutlinedButton.icon(
              onPressed: () {
                final me = players.firstWhere((p) => p.uid == myUid);
                final imp = game['mode'] == 'imposter';
                final start = ((game['startedAt'] ?? 0) as num).toInt();
                final end = ((game['endedAt'] ?? game['endsAt'] ?? nowMs()) as num).toInt();
                final caughtAt = ((me.d['caughtAt'] ?? 0) as num).toInt();
                final timeMs = max(0, (caughtAt > 0 ? caughtAt : end) - start);
                final iAmImp = imp && game['imposterUid'] == myUid;
                final role = imp ? (iAmImp ? 'Imposter' : 'Crew') : (me.isHunter && me.d['caughtBy'] == null ? 'Hunter' : 'Hider');
                final String headline;
                if (imp) {
                  final crewWon = game['winner'] == 'crew';
                  headline = (iAmImp ? !crewWon : crewWon) ? 'Won the round.' : 'Lost this one.';
                } else if (role == 'Hider') {
                  headline = me.caught ? 'Caught at ${clockText(timeMs)}.' : 'Survived ${clockText(timeMs)}.';
                } else {
                  final n = players.where((p) => p.d['caughtBy'] == myUid).length;
                  headline = n == 0 ? 'Hunted for ${clockText(timeMs)}.' : 'Tagged $n in ${clockText(timeMs)}.';
                }
                final trail = ReplayMap.trailOf(me).map((l) => Offset(l.longitude, l.latitude)).toList();
                openShareRound(
                  context,
                  RoundShare(
                      me.name,
                      role,
                      headline,
                      ((me.d['distM'] ?? (RoundStats.code == widget.code ? RoundStats.distM : 0)) as num).toDouble(),
                      timeMs,
                      ((me.d['topKmh'] ?? (RoundStats.code == widget.code ? RoundStats.topKmh : 0)) as num).toDouble(),
                      trail),
                );
              },
              icon: Icon(Icons.ios_share),
              label: Text('Share this round'),
            ),
          SizedBox(height: 28),
          Text('Replay', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          SizedBox(height: 4),
          Text('Everyone\'s route in this game', style: TextStyle(color: HuntColors.muted, fontSize: 13)),
          SizedBox(height: 12),
          if (players.isNotEmpty) ReplayMap(players: players),
          SizedBox(height: 24),
          for (final p in players)
            Container(
              margin: EdgeInsets.only(bottom: 8),
              padding: EdgeInsets.all(12),
              decoration: card(),
              child: Row(children: [
                Avatar(p.initials, photo: p.photo,
                    color: p.isHunter ? HuntColors.hunter : HuntColors.hider,
                    bg: p.isHunter ? HuntColors.hunterSoft : HuntColors.hiderSoft),
                SizedBox(width: 12),
                Expanded(child: Text(p.name, style: TextStyle(fontWeight: FontWeight.w700))),
                Text(
                  p.role == 'hider' ? (p.caught ? 'Caught' : 'Survived') : 'Hunter',
                  style: TextStyle(color: HuntColors.muted),
                ),
              ]),
            ),
          SizedBox(height: 20),
          if (game['hostId'] == myUid && atLeast(planFromString(game['hostPlan'] as String?), Plan.pro)) ...[
            OutlinedButton.icon(
              onPressed: rematching ? null : rematch,
              icon: Icon(Icons.replay),
              label: Text('Rematch (same settings)'),
            ),
            SizedBox(height: 10),
          ],
          ElevatedButton(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            child: Text('Back to home'),
          ),
        ]),
      ),
      ]),
    );
  }
}
