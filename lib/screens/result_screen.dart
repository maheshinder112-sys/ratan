import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';

class ResultScreen extends StatefulWidget {
  final String code;
  const ResultScreen({super.key, required this.code});
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  List<Player> players = [];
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
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 24),
          Icon(hidersWin ? Icons.visibility_off : Icons.gps_fixed,
              size: 64, color: hidersWin ? HuntColors.hider : HuntColors.hunter),
          const SizedBox(height: 16),
          Text(hidersWin ? 'Hiders jeet gaye!' : 'Hunters jeet gaye!',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(earned == null ? 'XP jod rahe hain...' : 'Aapko mile +$earned XP',
              textAlign: TextAlign.center,
              style: const TextStyle(color: HuntColors.muted, fontSize: 16)),
          const SizedBox(height: 28),
          for (final p in players)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: card(),
              child: Row(children: [
                Avatar(p.initials,
                    color: p.isHunter ? HuntColors.hunter : HuntColors.hider,
                    bg: p.isHunter ? HuntColors.hunterSoft : HuntColors.hiderSoft),
                const SizedBox(width: 12),
                Expanded(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                Text(
                  p.role == 'hider' ? (p.caught ? 'Pakda gaya' : 'Bach gaya') : 'Hunter',
                  style: const TextStyle(color: HuntColors.muted),
                ),
              ]),
            ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            child: const Text('Home pe jao'),
          ),
        ]),
      ),
    );
  }
}
