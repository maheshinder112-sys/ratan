import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../prefs.dart';
import '../services/game_service.dart';
import '../theme.dart';

/// After the game: everyone's path drawn on one map.
class ReplayMap extends StatelessWidget {
  final List<Player> players;
  const ReplayMap({super.key, required this.players});

  static List<LatLng> trailOf(Player p) {
    final raw = List<Map>.from((p.d['trail'] ?? const []) as List);
    raw.sort((a, b) => ((a['t'] ?? 0) as num).compareTo((b['t'] ?? 0) as num));
    return [
      for (final s in raw)
        if (s['a'] != null && s['o'] != null) LatLng((s['a'] as num).toDouble(), (s['o'] as num).toDouble()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final paths = {for (final p in players) p: trailOf(p)}..removeWhere((_, v) => v.isEmpty);
    if (paths.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: card(),
        child: const Text('No route was recorded in this game.',
            textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted)),
      );
    }
    final all = [for (final v in paths.values) ...v];
    Color colorOf(Player p) => p.color != 0 ? Color(p.color) : (p.isHunter ? HuntColors.hunter : HuntColors.hider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 300,
          child: FlutterMap(
            options: MapOptions(
              initialCameraFit: all.length == 1
                  ? null
                  : CameraFit.coordinates(coordinates: all, padding: const EdgeInsets.all(36)),
              initialCenter: all.first,
              initialZoom: 16,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.learnandearn.hunt',
                tileBuilder: mapTileBuilder,
              ),
              PolylineLayer(polylines: [
                for (final e in paths.entries)
                  Polyline(points: e.value, strokeWidth: 4, color: colorOf(e.key)),
              ]),
              MarkerLayer(markers: [
                for (final e in paths.entries)
                  Marker(
                    point: e.value.last,
                    width: 16,
                    height: 16,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colorOf(e.key),
                        shape: BoxShape.circle,
                        border: Border.all(color: HuntColors.bg, width: 3),
                      ),
                    ),
                  ),
              ]),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 14, runSpacing: 6, children: [
        for (final p in paths.keys)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: colorOf(p), shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(p.name, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
          ]),
      ]),
    ]);
  }
}
