import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../services/game_service.dart';
import '../theme.dart';
import '../ui/fx.dart';
import 'round_recap.dart';

/// A past game from "Recent games": where everyone went, played back.
class GameHistoryScreen extends StatefulWidget {
  final Map<String, dynamic> h; // my history entry
  const GameHistoryScreen({super.key, required this.h});
  @override
  State<GameHistoryScreen> createState() => _GameHistoryScreenState();
}

class _GameHistoryScreenState extends State<GameHistoryScreen> {
  RoundRecap? recap;
  bool onlyMe = false;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final h = widget.h;
    final code = '${h['code'] ?? ''}';
    try {
      if (code.isNotEmpty) {
        final g = (await gameRef(code).get()).data();
        if (g != null) {
          final ps = (await playersRef(code).get()).docs.map((d) => Player({...d.data(), 'uid': d.data()['uid'] ?? d.id})).toList();
          if (ps.isNotEmpty) recap = RoundRecap.fromGame({...g, 'code': code}, ps);
        }
      }
    } catch (_) {}
    if (recap == null) {
      // The game was cleared (games are deleted after 7 days): show my own route.
      onlyMe = true;
      final start = ((h['startedAt'] ?? 0) as num).toInt();
      final end = ((h['ms'] ?? 0) as num).toInt();
      final s0 = start > 0 ? start : end - ((h['timeMs'] ?? 0) as num).toInt();
      final pts = <RecapPoint>[];
      for (final x in List<Map>.from((h['trail'] ?? []) as List)) {
        if (x['a'] == null) continue;
        pts.add(RecapPoint(((x['t'] ?? 0) as num).toInt(), LatLng((x['a'] as num).toDouble(), (x['o'] as num).toDouble())));
      }
      final flat = (h['path'] ?? []) as List;
      for (var i = 0; i + 2 < flat.length; i += 3) {
        pts.add(RecapPoint(s0 + ((flat[i] as num) * 1000).toInt(),
            LatLng((flat[i + 1] as num).toDouble(), (flat[i + 2] as num).toDouble())));
      }
      pts.sort((a, b) => a.t.compareTo(b.t));
      final hunter = h['role'] == 'hunter';
      recap = RoundRecap(
        modeName: modeById(h['mode'] as String?).name,
        title: '${h['result'] ?? ''}.',
        sub: '',
        startMs: pts.isEmpty ? s0 : pts.first.t,
        endMs: pts.isEmpty ? end : pts.last.t,
        center: null,
        zoneAt: null,
        players: [
          RecapPlayer(
            uid: 'me',
            name: 'You',
            photo: '',
            hunter: hunter,
            caught: h['result'] == 'Caught',
            caughtAt: 0,
            caughtBy: null,
            color: HuntColors.hunter,
            trail: pts,
          ),
        ],
        events: const [],
        meUid: 'me',
        myDistM: ((h['distM'] ?? 0) as num).toDouble(),
      );
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.h;
    final dt = DateTime.fromMillisecondsSinceEpoch(((h['ms'] ?? 0) as num).toInt());
    final r = recap;
    return Scaffold(
      backgroundColor: HuntColors.bg,
      appBar: AppBar(title: Text('Game on ${dt.day}/${dt.month}')),
      body: loading || r == null
          ? Center(child: CircularProgressIndicator())
          : ListView(padding: EdgeInsets.fromLTRB(20, 8, 20, 30), children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in [
                  modeById(h['mode'] as String?).name,
                  h['role'] == 'hunter' ? 'Hunter' : 'Runner',
                  '${h['result'] ?? ''}',
                  '+${h['xp'] ?? 0} XP',
                ])
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(99)),
                    child: Text(t, style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
              ]),
              SizedBox(height: 16),
              Text(onlyMe ? r.myHeadline : r.title, style: display(40, weight: FontWeight.w900, height: 1.05)),
              if (r.sub.isNotEmpty) ...[
                SizedBox(height: 8),
                Text(r.sub, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ],
              SizedBox(height: 18),
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: () => openShareBanner(context, r),
                  icon: Icon(Icons.ios_share_rounded),
                  label: Text('Share this round'),
                ),
              ),
              SizedBox(height: 24),
              Text('Round history', style: display(22, weight: FontWeight.w900)),
              SizedBox(height: 4),
              Text(
                  onlyMe
                      ? 'This game is older than 7 days, so only your own route is kept.'
                      : 'Where everyone went. Press play to watch the round again.',
                  style: TextStyle(color: HuntColors.muted, fontSize: 13.5)),
              SizedBox(height: 12),
              RoundHistory(r: r),
            ]),
    );
  }
}
