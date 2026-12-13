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
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HuntColors.bg,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Profile picture', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(ctx, 'gallery'),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Upload from gallery'),
            ),
            const SizedBox(height: 16),
            const Text('Suggested', style: TextStyle(color: HuntColors.muted)),
            const SizedBox(height: 10),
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
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(color: HuntColors.gold, borderRadius: BorderRadius.circular(4)),
                          child: const Text('PASS',
                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF0E0E10))),
                        ),
                      ),
                  ]),
                ),
            ]),
            const SizedBox(height: 12),
            TextButton(onPressed: () => Navigator.pop(ctx, 'remove'), child: const Text('Remove picture')),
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
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(l, style: const TextStyle(color: HuntColors.muted, fontSize: 12, letterSpacing: 1.2)),
          ]),
        ),
      );

  Widget navRow(IconData icon, String title, String sub, VoidCallback onTap) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: Icon(icon),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
        subtitle: Text(sub, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
        trailing: const Icon(Icons.chevron_right, color: HuntColors.muted),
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
            final best = ((u['bestStreak'] ?? 0) as num).toInt();
            final code = (u['friendCode'] ?? friendCodeFor(myUid)) as String;
            final s = currentSeason;

            Widget levelRow(String role, int xp, IconData icon) {
              final lv = levelForXp(xp);
              final lo = xpForLevel(lv), hi = xpForLevel(lv + 1);
              final f = ((xp - lo) / (hi - lo)).clamp(0.0, 1.0).toDouble();
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Icon(icon, size: 20, color: HuntColors.muted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text('$role · Lv $lv', style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        Text(role == 'Hunter' ? hunterTitle(xp) : hiderTitle(xp),
                            style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                        const Spacer(),
                        Text('$xp / $hi XP', style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                      ]),
                      const SizedBox(height: 8),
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
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
                    decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(18)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(v, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(l, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                    ]),
                  ),
                );

            return ListView(padding: const EdgeInsets.fromLTRB(20, 10, 20, 120), children: [
              Row(children: [
                const Text('Profile', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                  icon: const Icon(Icons.settings_outlined),
                ),
              ]),
              const SizedBox(height: 18),
              Center(
                child: GestureDetector(
                  onTap: () => pickPhoto(plan),
                  child: Stack(children: [
                    Container(
                      padding: const EdgeInsets.all(3),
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
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: HuntColors.text,
                          shape: BoxShape.circle,
                          border: Border.all(color: HuntColors.bg, width: 2),
                        ),
                        child: const Icon(Icons.edit, size: 14, color: HuntColors.bg),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(
                  child: Text(name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                ),
                PlanBadge(plan.name),
              ]),
              const SizedBox(height: 4),
              Center(
                child: Text('#$code  ·  best streak $best',
                    style: const TextStyle(color: HuntColors.muted, letterSpacing: 0.5)),
              ),
              const SizedBox(height: 22),
              Row(children: [
                tile('$games', 'Games'),
                const SizedBox(width: 10),
                tile('$catches', 'Catches'),
                const SizedBox(width: 10),
                tile('$survived', 'Escapes'),
              ]),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(18)),
                child: Column(children: [
                  levelRow('Hunter', hx, Icons.gps_fixed),
                  const Divider(height: 1, color: HuntColors.line),
                  levelRow('Hider', hdx, Icons.visibility_off_outlined),
                ]),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => shellTab.value = 2,
                child: SeasonArt(
                  season: s,
                  height: 92,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(children: [
                      Icon(s.icon, color: s.a),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(plan == Plan.vip ? 'Your Pass is on' : 'HUNT Pass',
                                  style: TextStyle(color: s.a, fontSize: 12, fontWeight: FontWeight.w600)),
                              Text(s.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                            ]),
                      ),
                      const Icon(Icons.chevron_right),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Recent games', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              if (!atLeast(plan, Plan.pro))
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: card(),
                  child: const Row(children: [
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
                      return const Text('No games yet. Your next round shows up here.',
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
                              leading: Icon(hunter ? Icons.gps_fixed : Icons.visibility_off_outlined),
                              title: Text(
                                  (h['roomName'] ?? '').toString().isNotEmpty
                                      ? '${h['roomName']}'
                                      : modeById(h['mode'] as String?).name,
                                  overflow: TextOverflow.ellipsis),
                              subtitle: Text('${hunter ? 'Hunter' : 'Hider'} · ${dt.day}/${dt.month} · ${h['result']}',
                                  style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                              trailing: Text('+${h['xp']} XP'),
                            );
                          }),
                      ]),
                    );
                  },
                ),
              const SizedBox(height: 24),
              Container(
                decoration: card(),
                child: Column(children: [
                  navRow(Icons.group_outlined, 'Friends', 'Add friends and invite them to games',
                      () => Navigator.push(context, _page('Friends', FriendsPanel(user: u)))),
                  navRow(Icons.palette_outlined, 'Style', 'Your pin and name colour',
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StyleScreen()))),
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
        body: ListView(padding: const EdgeInsets.all(20), children: [child]),
      ),
    );

/// Pin and name colour picker.
class StyleScreen extends StatelessWidget {
  const StyleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Style')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userRef().snapshots(),
        builder: (context, snap) {
          final u = snap.data?.data() ?? {};
          final plan = activePlan(u);
          final mine = ((u['color'] ?? 0) as num).toInt();
          final names = markerColors.keys.toList();
          return ListView(padding: const EdgeInsets.all(20), children: [
            const Text('How your pin and name look to other players. Looks only, no advantage.',
                style: TextStyle(color: HuntColors.muted)),
            const SizedBox(height: 20),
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
                            ? (on ? const Icon(Icons.check, color: Color(0xFF0E0E10)) : null)
                            : const Icon(Icons.lock_outline, size: 18),
                      ),
                      const SizedBox(height: 6),
                      Text(names[i], style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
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
