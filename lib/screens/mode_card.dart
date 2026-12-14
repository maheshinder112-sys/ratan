import 'package:flutter/material.dart';

import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// A game mode shown as a picture card with its name on top.
class ModeCard extends StatelessWidget {
  final GameMode mode;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;
  final double height;
  final Widget? trailing;
  const ModeCard(this.mode,
      {super.key, this.selected = false, this.locked = false, this.onTap, this.height = 128, this.trailing});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Duration(milliseconds: 180),
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? HuntColors.hunter : HuntColors.line, width: selected ? 3 : 1.5),
          boxShadow: selected ? [BoxShadow(color: HuntColors.hunter.withOpacity(0.35), blurRadius: 16)] : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(fit: StackFit.expand, children: [
            Image.asset('assets/modes/${mode.id}.jpg', fit: BoxFit.cover),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black.withOpacity(0.85), Colors.black.withOpacity(0.15)],
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 12,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Text(mode.name,
                          style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                      if (locked) ...[SizedBox(width: 6), PlanBadge('vip')],
                    ]),
                    SizedBox(height: 2),
                    Text(mode.info,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ]),
                ),
                if (trailing != null) trailing!,
              ]),
            ),
            if (selected)
              Positioned(
                right: 10,
                top: 10,
                child: Container(
                  padding: EdgeInsets.all(4),
                  decoration: BoxDecoration(color: HuntColors.hunter, shape: BoxShape.circle),
                  child: Icon(Icons.check, size: 16, color: Colors.black),
                ),
              ),
            if (locked)
              Positioned(
                right: 10,
                top: 10,
                child: Container(
                  padding: EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                  child: Icon(Icons.lock, size: 16, color: Colors.white),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Bottom sheet to pick a mode. Returns the mode id, or null.
Future<String?> pickModeSheet(BuildContext context, {required String current, required Plan plan}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: HuntColors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (_, sc) => ListView(controller: sc, padding: EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        Center(
            child: Container(
                width: 40, height: 4, decoration: BoxDecoration(color: HuntColors.line, borderRadius: BorderRadius.circular(2)))),
        SizedBox(height: 14),
        Text('Game mode', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        SizedBox(height: 12),
        for (final m in gameModes)
          Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: ModeCard(
              m,
              selected: m.id == current,
              locked: proModes.contains(m.id) && !atLeast(plan, Plan.pro),
              onTap: () {
                if (proModes.contains(m.id) && !atLeast(plan, Plan.pro)) {
                  toast(ctx, '${m.name} needs the HUNT Pass');
                  return;
                }
                Navigator.pop(ctx, m.id);
              },
            ),
          ),
      ]),
    ),
  );
}
