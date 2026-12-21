import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../levels.dart';
import '../plans.dart';
import '../seasons.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'game_history_screen.dart';
import 'achievements_row.dart';
import 'friends.dart';
import 'safety.dart';
import 'main_shell.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {

  Future<void> pickPhoto(Plan plan) async {
    final choice = await showGlassSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Profile picture', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(ctx, 'gallery'),
              icon: Icon(Icons.photo_library_outlined),
              label: Text('Upload from gallery'),
            ),
            SizedBox(height: 16),
            Text('Suggested', style: TextStyle(color: HuntColors.muted)),
            SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (final a in [...freeAvatars, ...vipAvatars])
                InkWell(
                  borderRadius: BorderRadius.circular(32),
                  onTap: () => Navigator.pop(ctx, 'asset:$a'),
                  child: Stack(children: [
                    Avatar('', color: HuntColors.text, bg: HuntColors.raised, size: 64, photo: 'asset:$a'),
                    if (vipAvatars.contains(a))
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(color: HuntColors.gold, borderRadius: BorderRadius.circular(4)),
                          child: Text('PASS',
                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: HuntColors.bg)),
                        ),
                      ),
                  ]),
                ),
            ]),
            SizedBox(height: 12),
            TextButton(onPressed: () => Navigator.pop(ctx, 'remove'), child: Text('Remove picture')),
          ]),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'remove') {
      await userRef().set({'photo': ''}, SetOptions(merge: true));
      return;
    }
    if (choice.startsWith('asset:')) {
      if (vipAvatars.contains(choice.substring(6)) && plan != Plan.vip) {
        toast(context, 'This avatar comes with the HUNT Pass');
        shellTab.value = 2;
        return;
      }
      await userRef().set({'photo': choice}, SetOptions(merge: true));
      return;
    }
    try {
      final f = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 256, maxHeight: 256, imageQuality: 70);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > 300000) {
        if (mounted) toast(context, 'That picture is too big, try another one');
        return;
      }
      await userRef().set({'photo': 'b64:${base64Encode(bytes)}'}, SetOptions(merge: true));
      if (mounted) toast(context, 'Profile picture updated');
    } catch (e) {
      if (mounted) toast(context, 'Could not load the picture');
    }
  }

  Widget statCell(String v, String l) => Expanded(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            SizedBox(height: 2),
            Text(l, style: TextStyle(color: HuntColors.muted, fontSize: 12, letterSpacing: 1.2)),
          ]),
        ),
      );

  Widget navRow(IconData icon, String title, String sub, VoidCallback onTap) => ListTile(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: Icon(icon),
        title: Text(title, style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(sub, style: TextStyle(color: HuntColors.muted, fontSize: 12)),
        trailing: Icon(Icons.chevron_right, color: HuntColors.muted),
        onTap: onTap,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: userRef().snapshots(),
          builder: (context, snap) {
            final u = snap.data?.data() ?? {};
            final name = (u['name'] ?? 'Player') as String;
            final plan = activePlan(u);
            final games = ((u['games'] ?? 0) as num).toInt();
            final catches = ((u['catches'] ?? 0) as num).toInt();
            final survived = ((u['survived'] ?? 0) as num).toInt();
            final hx = ((u['hunterXp'] ?? 0) as num).toInt();
            final hdx = ((u['hiderXp'] ?? 0) as num).toInt();
            final code = (u['friendCode'] ?? friendCodeFor(myUid)) as String;
            final s = currentSeason;

            Widget levelRow(String role, int xp, IconData icon) {
              final lv = levelForXp(xp);
              final lo = xpForLevel(lv), hi = xpForLevel(lv + 1);
              final f = ((xp - lo) / (hi - lo)).clamp(0.0, 1.0).toDouble();
              return Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Icon(icon, size: 20, color: HuntColors.muted),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text('$role · Lv $lv', style: TextStyle(fontWeight: FontWeight.w700)),
                        SizedBox(width: 8),
                        Text(role == 'Hunter' ? hunterTitle(xp) : hiderTitle(xp),
                            style: TextStyle(color: HuntColors.muted, fontSize: 13)),
                        Spacer(),
                        Text('$xp / $hi XP', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                      ]),
                      SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: f,
                          minHeight: 5,
                          color: HuntColors.text,
                          backgroundColor: HuntColors.raised,
                        ),
                      ),
                    ]),
                  ),
                ]),
              );
            }

            Widget tile(String v, String l) => Expanded(
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: 16, horizontal: 14),
                    decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(18)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(v, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                      SizedBox(height: 2),
                      Text(l, style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                    ]),
                  ),
                );

            return ListView(padding: EdgeInsets.fromLTRB(20, 10, 20, 120), children: [
              Row(children: [
                Text('Profile', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                Spacer(),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen())),
                  icon: Icon(Icons.settings_outlined),
                ),
              ]),
              SizedBox(height: 18),
              Center(
                child: GestureDetector(
                  onTap: () => pickPhoto(plan),
                  child: Stack(children: [
                    Container(
                      padding: EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: plan == Plan.vip ? s.a : HuntColors.line, width: 2),
                      ),
                      child: Avatar(Player({'name': name}).initials,
                          color: HuntColors.text, bg: HuntColors.raised, size: 92, photo: u['photo'] as String?),
                    ),
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: Container(
                        padding: EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: HuntColors.text,
                          shape: BoxShape.circle,
                          border: Border.all(color: HuntColors.bg, width: 2),
                        ),
                        child: Icon(Icons.edit, size: 14, color: HuntColors.bg),
                      ),
                    ),
                  ]),
                ),
              ),
              SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(
                  child: Text(name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                ),
                PlanBadge(plan.name),
              ]),
              SizedBox(height: 4),
              Center(
                child: Text('${u['username'] != null ? '@${u['username']}  ·  ' : ''}#$code',
                    style: TextStyle(color: HuntColors.muted, letterSpacing: 0.5)),
              ),
              SizedBox(height: 22),
              StatsBlock(u: u),
              SizedBox(height: 16),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(18)),
                child: Column(children: [
                  levelRow('Hunter', hx, Icons.gps_fixed),
                  Divider(height: 1, color: HuntColors.line),
                  levelRow('Hider', hdx, Icons.visibility_off_outlined),
                ]),
              ),
              SizedBox(height: 16),
              GestureDetector(
                onTap: () => shellTab.value = 2,
                child: SeasonArt(
                  season: s,
                  height: 92,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 18),
                    child: Row(children: [
                      Icon(s.icon, color: s.a),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(plan == Plan.vip ? 'Your Pass is on' : 'HUNT Pass',
                                  style: TextStyle(color: s.a, fontSize: 12, fontWeight: FontWeight.w700)),
                              Text(s.name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                            ]),
                      ),
                      Icon(Icons.chevron_right),
                    ]),
                  ),
                ),
              ),
              SizedBox(height: 24),
              Text('Recent games', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              SizedBox(height: 10),
              if (!atLeast(plan, Plan.pro))
                Container(
                  padding: EdgeInsets.all(16),
                  decoration: card(),
                  child: Row(children: [
                    Icon(Icons.lock_outline, color: HuntColors.muted),
                    SizedBox(width: 12),
                    Expanded(
                        child: Text('Your match history comes with the HUNT Pass.',
                            style: TextStyle(color: HuntColors.muted))),
                  ]),
                )
              else
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: userRef().collection('history').orderBy('ms', descending: true).limit(10).snapshots(),
                  builder: (context, hs) {
                    final docs = hs.data?.docs ?? [];
                    if (docs.isEmpty) {
                      return Text('No games yet. Your next round shows up here.',
                          style: TextStyle(color: HuntColors.muted));
                    }
                    return Container(
                      decoration: card(),
                      child: Column(children: [
                        for (final d in docs)
                          Builder(builder: (_) {
                            final h = d.data();
                            final hunter = h['role'] == 'hunter';
                            final dt = DateTime.fromMillisecondsSinceEpoch(((h['ms'] ?? 0) as num).toInt());
                            return ListTile(
                              leading: Icon(Icons.route_rounded, color: hunter ? HuntColors.hunter : HuntColors.text),
                              title: Text(
                                  (h['roomName'] ?? '').toString().isNotEmpty
                                      ? '${h['roomName']}'
                                      : modeById(h['mode'] as String?).name,
                                  overflow: TextOverflow.ellipsis),
                              subtitle: Text('${hunter ? 'Hunter' : 'Hider'} · ${dt.day}/${dt.month} · ${h['result']}',
                                  style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text('+${h['xp']} XP'),
                                SizedBox(width: 4),
                                Icon(Icons.chevron_right, color: HuntColors.muted),
                              ]),
                              onTap: () => Navigator.push(
                                  context, MaterialPageRoute(builder: (_) => GameHistoryScreen(h: h))),
                            );
                          }),
                      ]),
                    );
                  },
                ),
              SizedBox(height: 24),
              Container(
                decoration: card(),
                child: Column(children: [
                  navRow(Icons.group_outlined, 'Friends', 'Add friends and invite them to games',
                      () => Navigator.push(context, _page('Friends', FriendsPanel(user: u)))),
                  navRow(Icons.palette_outlined, 'Style', 'Your pin and name colour',
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => StyleScreen()))),
                  navRow(Icons.shield_outlined, 'Safety', 'Emergency contact and helplines',
                      () => Navigator.push(context, _page('Safety', SafetyPanel(user: u)))),
                ]),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

MaterialPageRoute _page(String title, Widget child) => MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(padding: EdgeInsets.all(20), children: [child]),
      ),
    );

/// Pin and name colour picker.
class StyleScreen extends StatelessWidget {
  const StyleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Style')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userRef().snapshots(),
        builder: (context, snap) {
          final u = snap.data?.data() ?? {};
          final plan = activePlan(u);
          final mine = ((u['color'] ?? 0) as num).toInt();
          final names = markerColors.keys.toList();
          return ListView(padding: EdgeInsets.all(20), children: [
            Text('How your pin and name look to other players. Looks only, no advantage.',
                style: TextStyle(color: HuntColors.muted)),
            SizedBox(height: 20),
            Wrap(spacing: 16, runSpacing: 16, children: [
              for (var i = 0; i < names.length; i++)
                Builder(builder: (_) {
                  final c = markerColors[names[i]]!;
                  final open = i < colorsAllowed(plan);
                  final on = mine == c || (mine == 0 && i == 0);
                  return GestureDetector(
                    onTap: () async {
                      if (!open) {
                        toast(context, 'Comes with the HUNT Pass');
                        return;
                      }
                      await userRef().set({'color': i == 0 ? 0 : c}, SetOptions(merge: true));
                    },
                    child: Column(children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: Color(c).withOpacity(open ? 1 : 0.25),
                          shape: BoxShape.circle,
                          border: Border.all(color: on ? HuntColors.text : Colors.transparent, width: 3),
                        ),
                        child: open
                            ? (on ? Icon(Icons.check, color: HuntColors.bg) : null)
                            : Icon(Icons.lock_outline, size: 18),
                      ),
                      SizedBox(height: 6),
                      Text(names[i], style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                    ]),
                  );
                }),
            ]),
          ]);
        },
      ),
    );
  }
}
