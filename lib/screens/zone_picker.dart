import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../prefs.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// Host taps the map to place the play zone and picks its size.
class ZonePickerScreen extends StatefulWidget {
  final Game game;
  const ZonePickerScreen({super.key, required this.game});
  @override
  State<ZonePickerScreen> createState() => _ZonePickerScreenState();
}

class _ZonePickerScreenState extends State<ZonePickerScreen> {
  LatLng? center;
  late double km = widget.game.zoneKm > 0 ? widget.game.zoneKm : 1.0;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final g = widget.game;
    if (g.centerLat != null) {
      center = LatLng(g.centerLat!, g.centerLng!);
    } else {
      final p = LocationService.instance.last;
      if (p != null) center = LatLng(p.latitude, p.longitude);
      LocationService.instance.current().then((p) {
        if (p != null && mounted && center == null) setState(() => center = LatLng(p.latitude, p.longitude));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = center;
    return Scaffold(
      appBar: AppBar(title: const Text('Play zone')),
      body: c == null
          ? const Center(child: Text('Finding your location...', style: TextStyle(color: HuntColors.muted)))
          : Stack(children: [
              FlutterMap(
                options: MapOptions(
                  initialCenter: c,
                  initialZoom: 14.5,
                  onTap: (_, p) => setState(() => center = p),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.learnandearn.hunt',
                    tileBuilder: mapTileBuilder,
                  ),
                  CircleLayer(circles: [
                    CircleMarker(
                      point: c,
                      radius: km * 1000,
                      useRadiusInMeter: true,
                      color: HuntColors.text.withOpacity(0.08),
                      borderColor: HuntColors.text,
                      borderStrokeWidth: 2,
                    ),
                  ]),
                  MarkerLayer(markers: [
                    Marker(
                      point: c,
                      width: 18,
                      height: 18,
                      child: Container(
                        decoration: BoxDecoration(
                          color: HuntColors.hunter,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ]),
                ],
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  decoration: const BoxDecoration(
                    color: HuntColors.bg,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Text('Tap the map to move the centre', style: TextStyle(color: HuntColors.muted)),
                      const SizedBox(height: 8),
                      Row(children: [
                        const Text('Radius'),
                        Expanded(
                          child: Slider(
                            value: km,
                            min: 0.2,
                            max: 5,
                            divisions: 48,
                            onChanged: (v) => setState(() => km = double.parse(v.toStringAsFixed(1))),
                          ),
                        ),
                        Text('$km km'),
                      ]),
                      const SizedBox(height: 6),
                      ElevatedButton(
                        onPressed: saving
                            ? null
                            : () async {
                                setState(() => saving = true);
                                try {
                                  await GameService.setZone(widget.game.code, c.latitude, c.longitude, km);
                                  if (context.mounted) Navigator.pop(context);
                                } catch (_) {
                                  if (context.mounted) toast(context, 'Could not save the zone');
                                }
                                if (mounted) setState(() => saving = false);
                              },
                        child: const Text('Save zone'),
                      ),
                    ]),
                  ),
                ),
              ),
            ]),
    );
  }
}
