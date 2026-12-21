import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../prefs.dart';
import '../theme.dart';
import '../ui/fx.dart';

/// Lobby card: which map style this player sees in the game.
class MapStyleCard extends StatefulWidget {
  final LatLng? center;
  final double zoneM;
  const MapStyleCard({super.key, this.center, this.zoneM = 750});
  @override
  State<MapStyleCard> createState() => _MapStyleCardState();
}

class _MapStyleCardState extends State<MapStyleCard> {
  @override
  Widget build(BuildContext context) {
    final cur = mapStyles.firstWhere((s) => s.$1 == Prefs.mapStyle, orElse: () => mapStyles[1]);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () async {
        await showMapStylePicker(context, center: widget.center, zoneM: widget.zoneM);
        if (mounted) setState(() {});
      },
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: card(),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(width: 56, height: 56, child: _Preview(style: cur.$1, center: widget.center, zoneM: widget.zoneM, mini: true)),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('YOUR MAP', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w900, fontSize: 11.5, letterSpacing: 1.5)),
              Text(cur.$2, style: display(20, weight: FontWeight.w900)),
              Text('Only you see it. Everyone picks their own.', style: TextStyle(color: HuntColors.muted, fontSize: 12.5)),
            ]),
          ),
          Text('Change', style: TextStyle(color: HuntColors.hunter, fontWeight: FontWeight.w900)),
        ]),
      ),
    );
  }
}

Future<void> showMapStylePicker(BuildContext context, {LatLng? center, double zoneM = 750}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: HuntColors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 0, 10),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(
              child: Container(
                  width: 40, height: 5, decoration: BoxDecoration(color: HuntColors.line, borderRadius: BorderRadius.circular(9))),
            ),
            SizedBox(height: 16),
            Text('Pick your map.', style: display(28, weight: FontWeight.w900)),
            SizedBox(height: 4),
            Text('Only you see it. Everyone picks their own.', style: TextStyle(color: HuntColors.muted, fontSize: 15)),
            SizedBox(height: 16),
            SizedBox(
              height: 270,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final st in mapStyles)
                  GestureDetector(
                    onTap: () async {
                      await Prefs.setMapStyle(st.$1);
                      set(() {});
                    },
                    child: AnimatedContainer(
                      duration: Duration(milliseconds: 180),
                      width: 190,
                      margin: EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        color: HuntColors.raised,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Prefs.mapStyle == st.$1 ? HuntColors.hunter : Colors.transparent, width: 3),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(height: 150, width: double.infinity, child: _Preview(style: st.$1, center: center, zoneM: zoneM)),
                        Padding(
                          padding: EdgeInsets.fromLTRB(14, 12, 14, 0),
                          child: Row(children: [
                            Expanded(child: Text(st.$2, style: display(19, weight: FontWeight.w900))),
                            if (Prefs.mapStyle == st.$1) Icon(Icons.check_circle, color: HuntColors.hunter, size: 22),
                          ]),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(14, 4, 14, 0),
                          child: Text(st.$3, style: TextStyle(color: HuntColors.muted, fontSize: 13)),
                        ),
                      ]),
                    ),
                  ),
              ]),
            ),
            SizedBox(height: 8),
            Center(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Done', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)))),
          ]),
        ),
      ),
    ),
  );
}

class _Preview extends StatelessWidget {
  final String style;
  final LatLng? center;
  final double zoneM;
  final bool mini;
  const _Preview({required this.style, this.center, required this.zoneM, this.mini = false});

  @override
  Widget build(BuildContext context) {
    final c = center ?? LatLng(30.9010, 75.8573);
    return IgnorePointer(
      child: FlutterMap(
        key: ValueKey('$style$mini'),
        options: MapOptions(initialCenter: c, initialZoom: mini ? 13.2 : 14.2),
        children: [
          mapTiles(style),
          CircleLayer(circles: [
            CircleMarker(
              point: c,
              radius: zoneM,
              useRadiusInMeter: true,
              color: Colors.transparent,
              borderColor: HuntColors.danger,
              borderStrokeWidth: mini ? 1.5 : 2.5,
            ),
          ]),
        ],
      ),
    );
  }
}
