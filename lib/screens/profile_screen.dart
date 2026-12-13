import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../achievements.dart';
import '../levels.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_screen.dart';
import 'friends.dart';
import 'safety.dart';
import 'subscription_screen.dart';
import 'terms_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int path = 0; // 0 hunter, 1 hider
  int tab = 0;
  static const _tabs = ['Overview', 'Badges', 'History', 'Ranks', 'More', '', 'Friends', 'Style', 'Safety'];
  static const _tabOrder = [0, 5, 6, 1, 2, 3, 7, 8, 4];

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
                          child: const Text('VIP',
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
        toast(context, 'This avatar is for VIP members');
        Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userRef().snapshots(),
        builder: (context, snap) {
          final u = snap.data?.data() ?? {};
          final name = (u['name'] ?? 'Player') as String;
          final hunting = path == 0;
          final xp = ((hunting ? u['hunterXp'] : u['hiderXp']) ?? 0) as num;
          final level = levelForXp(xp.toInt());
          final ranks = hunting ? hunterRanks : hiderRanks;
          final current = rankFor(ranks, level);
          final next = xpForLevel(level + 1);
          final prev = xpForLevel(level);
          final frac = ((xp - prev) / (next - prev)).clamp(0.0, 1.0).toDouble();
          final accent = hunting ? HuntColors.hunter : HuntColors.hider;
          final initials = Player({'name': name}).initials;
          final plan = activePlan(u);
          final games = ((u['games'] ?? 0) as num).toInt();
          final catches = ((u['catches'] ?? 0) as num).toInt();
          final survived = ((u['survived'] ?? 0) as num).toInt();

          Widget tile(IconData ic, Color col, String v, String l) => Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                  decoration: card(),
                  child: Column(children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                          color: col.withOpacity(0.14), borderRadius: BorderRadius.circular(14)),
                      child: Icon(ic, color: col),
                    ),
                    const SizedBox(height: 12),
                    Text(v,
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
                    const SizedBox(height: 4),
                    Text(l,
                        style: const TextStyle(color: HuntColors.muted, letterSpacing: 1.5, fontSize: 13)),
                  ]),
                ),
              );

          Widget stat(String v, String l) => Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: card(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    Text(l, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                  ]),
                ),
              );

          return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
            Row(children: [
              InkWell(
                borderRadius: BorderRadius.circular(40),
                onTap: () => pickPhoto(plan),
                child: Stack(children: [
                  Avatar(initials,
                      color: accent,
                      bg: hunting ? HuntColors.hunterSoft : HuntColors.hiderSoft,
                      size: 72,
                      photo: u['photo'] as String?),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(color: HuntColors.text, shape: BoxShape.circle),
                      child: const Icon(Icons.edit, size: 14, color: HuntColors.bg),
                    ),
                  ),
                ]),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                      child: Text(name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: plan == Plan.vip ? HuntColors.gold : HuntColors.text)),
                    ),
                    PlanBadge(plan.name),
                  ]),
                  Text('Level $level · ${current.name}',
                      style: const TextStyle(color: HuntColors.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 18),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _tabOrder.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final t = _tabOrder[i];
                  final on = t == tab;
                  final label = t == 5
                      ? (plan == Plan.vip ? 'VIP' : (plan == Plan.pro ? 'PRO' : 'Premium'))
                      : _tabs[t];
                  return GestureDetector(
                    onTap: () => setState(() => tab = t),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: on ? HuntColors.text : Colors.transparent,
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: on ? HuntColors.text : HuntColors.line),
                      ),
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: on ? HuntColors.bg : HuntColors.muted)),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
            if (tab == 0) ...[
              Segmented(
                labels: const ['Hunter', 'Hider'],
                index: path,
                activeColors: const [HuntColors.hunterSoft, HuntColors.hiderSoft],
                onChanged: (i) => setState(() => path = i),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: card(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('Level $level', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Text('${xp.toInt()} / $next XP', style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                  ]),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: frac),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => LinearProgressIndicator(
                        value: v,
                        minHeight: 6,
                        color: HuntColors.hunter,
                        backgroundColor: HuntColors.raised,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Builder(builder: (_) {
                    final nx = ranks.where((r) => r.minLevel > level).toList();
                    return Text(
                        nx.isEmpty ? 'Max rank reached' : 'Next: ${nx.first.name} at level ${nx.first.minLevel}',
                        style: const TextStyle(color: HuntColors.muted, fontSize: 13));
                  }),
                ]),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: card(),
                child: Column(children: [
                  for (final row in [
                    ('Games played', '$games'),
                    ('Catches', '$catches'),
                    ('Escapes', '$survived'),
                    ('Best streak', '${((u['bestStreak'] ?? 0) as num).toInt()}'),
                    if (atLeast(plan, Plan.pro)) ...[
                      ('Catches per game', games == 0 ? '0.0' : (catches / games).toStringAsFixed(1)),
                      ('Survival rate', games == 0 ? '0%' : '${(survived * 100 / games).round()}%'),
                    ],
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      child: Row(children: [
                        Text(row.$1, style: const TextStyle(color: HuntColors.muted, fontSize: 15)),
                        const Spacer(),
                        Text(row.$2, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                      ]),
                    ),
                ]),
              ),
            ],
            if (tab == 1) ...[
              Text('${badges.where((b) => hasBadge(b, u)).length} of ${badges.length} unlocked',
                  style: const TextStyle(color: HuntColors.muted)),
              for (final g in badgeGroups) ...[
                const SizedBox(height: 20),
                Text(g.$1, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                Text(g.$2, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                const SizedBox(height: 10),
                for (final b in badges.where((b) => g.$3.contains(b.id)))
                  Builder(builder: (_) {
                    final got = hasBadge(b, u);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: card(),
                      child: Row(children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: got ? HuntColors.text : HuntColors.raised,
                          ),
                          child: Icon(got ? b.icon : Icons.lock_outline,
                              size: 20, color: got ? HuntColors.bg : HuntColors.muted),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(b.name,
                                style: TextStyle(
                                    fontWeight: FontWeight.w500,
                                    color: got ? HuntColors.text : HuntColors.muted)),
                            Text(b.how, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                          ]),
                        ),
                        if (got) const Icon(Icons.check, size: 18, color: HuntColors.hunter),
                      ]),
                    );
                  }),
              ],
            ],
            if (tab == 2 && !atLeast(plan, Plan.pro))
              Container(
                padding: const EdgeInsets.all(22),
                decoration: card(),
                child: const Column(children: [
                  Icon(Icons.lock_outline, color: HuntColors.muted),
                  SizedBox(height: 10),
                  Text('Match history is a PRO feature', style: TextStyle(fontWeight: FontWeight.w500)),
                  SizedBox(height: 4),
                  Text('Upgrade from the Premium tab to see your last 20 games.',
                      textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted, fontSize: 13)),
                ]),
              ),
            if (tab == 2 && atLeast(plan, Plan.pro)) ...[
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: userRef().collection('history').orderBy('ms', descending: true).limit(20).snapshots(),
                builder: (context, hs) {
                  final docs = hs.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
                      decoration: card(),
                      child: const Column(children: [
                        Icon(Icons.sports_esports_outlined, size: 40, color: HuntColors.muted),
                        SizedBox(height: 10),
                        Text('No matches yet', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        SizedBox(height: 4),
                        Text('Start a hunt with your friends and your games will show up here.',
                            textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted)),
                      ]),
                    );
                  }
                  return Column(children: [
                    for (final d in docs)
                      Builder(builder: (_) {
                        final h = d.data();
                        final hunter = h['role'] == 'hunter';
                        final res = (h['result'] ?? '') as String;
                        final win = res == 'Survived' || res == 'Hunted';
                        final c = hunter ? const Color(0xFFF2F2F2) : const Color(0xFFF2F2F2);
                        final ms = ((h['ms'] ?? 0) as num).toInt();
                        final dt = DateTime.fromMillisecondsSinceEpoch(ms);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: card(),
                          child: Row(children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                  color: c.withOpacity(0.14), borderRadius: BorderRadius.circular(12)),
                              child: Icon(hunter ? Icons.gps_fixed : Icons.visibility_off, color: c),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(
                                    (h['roomName'] ?? '').toString().isNotEmpty
                                        ? h['roomName']
                                        : modeById(h['mode'] as String?).name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text('${hunter ? 'Hunter' : 'Hider'} · ${dt.day}/${dt.month}',
                                    style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                              ]),
                            ),
                            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: (win ? const Color(0xFFF2F2F2) : HuntColors.danger).withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(res.toUpperCase(),
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1,
                                        color: win ? const Color(0xFFF2F2F2) : HuntColors.danger)),
                              ),
                              const SizedBox(height: 4),
                              Text('+${h['xp']} XP',
                                  style: const TextStyle(
                                      fontFamily: 'monospace', fontWeight: FontWeight.w700, color: HuntColors.gold)),
                            ]),
                          ]),
                        );
                      }),
                  ]);
                },
              ),
            ],
            if (tab == 3) ...[
            Segmented(
              labels: const ['Hunter path', 'Hider path'],
              index: path,
              activeColors: const [HuntColors.hunterSoft, HuntColors.hiderSoft],
              onChanged: (i) => setState(() => path = i),
            ),
            const SizedBox(height: 16),
            for (var ri = 0; ri < ranks.length; ri++)
              Builder(builder: (_) {
                final r = ranks[ri];
                final isNow = r == current;
                final unlocked = level >= r.minLevel;
                final lastRow = ri == ranks.length - 1;
                return IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(
                      width: 44,
                      child: Column(children: [
                        Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: unlocked ? accent.withOpacity(isNow ? 1 : 0.18) : HuntColors.surface,
                            border: Border.all(color: unlocked ? accent : HuntColors.line, width: 2),
                            boxShadow: isNow ? [BoxShadow(color: accent.withOpacity(0.6), blurRadius: 16)] : null,
                          ),
                          child: unlocked
                              ? Text('${r.minLevel}',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: isNow ? HuntColors.bg : accent))
                              : const Icon(Icons.lock, size: 16, color: HuntColors.muted),
                        ),
                        if (!lastRow)
                          Expanded(
                            child: Container(
                              width: 3,
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              color: level >= ranks[ri + 1].minLevel ? accent : HuntColors.line,
                            ),
                          ),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: card(
                          color: isNow ? accent.withOpacity(0.08) : null,
                          border: isNow ? accent : null,
                        ),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(r.name.toUpperCase(),
                                  style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.5,
                                      color: isNow ? accent : (unlocked ? HuntColors.text : HuntColors.muted))),
                              const SizedBox(height: 3),
                              Text(r.perk, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                            ]),
                          ),
                          if (isNow)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(8)),
                              child: const Text('YOU',
                                  style: TextStyle(
                                      fontSize: 11, fontWeight: FontWeight.w900, color: HuntColors.bg, letterSpacing: 1)),
                            )
                          else
                            Text(unlocked ? 'DONE' : 'LV ${r.minLevel}',
                                style: TextStyle(
                                    color: unlocked ? accent : HuntColors.muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1)),
                        ]),
                      ),
                    ),
                  ]),
                );
              }),
            ],
            if (tab == 5) ...[
              _PlanCard(
                plan: plan,
                until: ((u['planUntil'] ?? 0) as num).toInt(),
                onSupport: () async {
                  final cfg = (await appConfigRef.get()).data() ?? {};
                  final phone = ((cfg['supportPhone'] ?? '') as String).replaceAll(RegExp(r'[^0-9]'), '');
                  if (phone.isEmpty) {
                    if (context.mounted) toast(context, 'Support number not set yet');
                    return;
                  }
                  await launchUrl(
                      Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent('Hi! I am a HUNT VIP member ($name).')}'),
                      mode: LaunchMode.externalApplication);
                },
              ),
            ],
            if (tab == 6) FriendsPanel(user: u),
            if (tab == 8) SafetyPanel(user: u),
            if (tab == 7) ...[
              const Text('Map and name colour', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              const Text('How your pin and name look to other players. Looks only, no advantage.',
                  style: TextStyle(color: HuntColors.muted, fontSize: 13)),
              const SizedBox(height: 14),
              Builder(builder: (_) {
                final mine = ((u['color'] ?? 0) as num).toInt();
                final names = markerColors.keys.toList();
                return Wrap(spacing: 14, runSpacing: 14, children: [
                  for (var i = 0; i < names.length; i++)
                    Builder(builder: (_) {
                      final c = markerColors[names[i]]!;
                      final open = i < colorsAllowed(plan);
                      final on = mine == c || (mine == 0 && i == 0);
                      return GestureDetector(
                        onTap: () async {
                          if (!open) {
                            toast(context, i < 4 ? 'PRO colour' : 'VIP colour');
                            return;
                          }
                          await userRef().set({'color': i == 0 ? 0 : c}, SetOptions(merge: true));
                        },
                        child: Column(children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: Color(c).withOpacity(open ? 1 : 0.25),
                              shape: BoxShape.circle,
                              border: Border.all(color: on ? HuntColors.text : Colors.transparent, width: 3),
                            ),
                            child: open
                                ? (on ? const Icon(Icons.check, color: Color(0xFF0E0E10)) : null)
                                : const Icon(Icons.lock_outline, size: 18, color: HuntColors.text),
                          ),
                          const SizedBox(height: 6),
                          Text(names[i], style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                        ]),
                      );
                    }),
                ]);
              }),
              const SizedBox(height: 16),
              Text(
                  plan == Plan.vip
                      ? 'All colours unlocked.'
                      : (plan == Plan.pro ? 'Go VIP for all 7 colours.' : 'PRO unlocks 3 more colours, VIP unlocks all 7.'),
                  style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
            ],
            if (tab == 4) ...[
            if (atLeast(plan, Plan.vip)) ...[
              _row(
                icon: Icons.support_agent,
                color: HuntColors.gold,
                title: 'VIP priority support',
                sub: 'Chat with us on WhatsApp',
                onTap: () async {
                  final cfg = (await appConfigRef.get()).data() ?? {};
                  final phone = ((cfg['supportPhone'] ?? '') as String).replaceAll(RegExp(r'[^0-9]'), '');
                  if (phone.isEmpty) {
                    if (context.mounted) toast(context, 'Support number not set yet');
                    return;
                  }
                  await launchUrl(
                      Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent('Hi! I am a HUNT VIP member ($name).')}'),
                      mode: LaunchMode.externalApplication);
                },
              ),
            ],
            if (isAdmin)
              _row(
                icon: Icons.admin_panel_settings,
                color: const Color(0xFFF2F2F2),
                title: 'Admin panel',
                sub: 'Payments, players, prices',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminScreen())),
              ),
            _row(
              icon: Icons.gavel,
              color: HuntColors.muted,
              title: 'Terms, Refunds & Privacy',
              sub: 'How HUNT keeps you safe',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsScreen())),
            ),
            _row(
              icon: Icons.logout,
              color: HuntColors.muted,
              title: 'Log out',
              sub: 'Sign out of this phone',
              onTap: () async {
                if (await confirm(context, 'Log out?', 'You can log back in anytime.')) {
                  await FirebaseAuth.instance.signOut();
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
            ),
            ],
            const SizedBox(height: 20),
          ]);
        },
      ),
    );
  }
}


Widget _section(IconData icon, String title, Color color) => Row(children: [
      Icon(icon, size: 20, color: color),
      const SizedBox(width: 10),
      Text(title,
          style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 3)),
    ]);

Widget _row({
  required IconData icon,
  required Color color,
  required String title,
  required String sub,
  required VoidCallback onTap,
}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: HuntColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: HuntColors.line),
            ),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: color.withOpacity(0.14), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(sub, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: HuntColors.muted),
            ]),
          ),
        ),
      ),
    );

/// Premium plan card with a gradient and a moving shine.
class _PlanCard extends StatelessWidget {
  final Plan plan;
  final int until;
  final VoidCallback? onSupport;
  const _PlanCard({required this.plan, required this.until, this.onSupport});

  @override
  Widget build(BuildContext context) {
    void openPlans() =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
    final d = DateTime.fromMillisecondsSinceEpoch(until);
    final validity = until > 0 ? 'Active until ${d.day}/${d.month}/${d.year}' : 'Active';

    Widget perk(String t, {bool on = true}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(on ? Icons.check : Icons.lock_outline,
                size: 17, color: on ? HuntColors.text : HuntColors.muted),
            const SizedBox(width: 12),
            Expanded(
                child: Text(t,
                    style: TextStyle(fontSize: 14, color: on ? HuntColors.text : HuntColors.muted))),
          ]),
        );

    Widget head(String label, String sub, {bool filled = false}) => Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: filled ? HuntColors.text : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: HuntColors.text),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.5,
                    color: filled ? HuntColors.bg : HuntColors.text)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(sub, style: const TextStyle(color: HuntColors.muted, fontSize: 13))),
        ]);

    final List<Widget> body;
    if (plan == Plan.vip) {
      body = [
        head('VIP', validity, filled: true),
        const SizedBox(height: 18),
        const Text('Your VIP perks', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        for (final t in vipPerks.skip(1)) perk(t),
        perk('All PRO features included'),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: OutlinedButton(onPressed: openPlans, child: const Text('Manage')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: onSupport,
              child: const Text('Support'),
            ),
          ),
        ]),
      ];
    } else if (plan == Plan.pro) {
      body = [
        head('PRO', validity),
        const SizedBox(height: 18),
        const Text('Your PRO perks', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        for (final t in proPerks.take(6)) perk(t),
        const SizedBox(height: 4),
        const Text('Go VIP for', style: TextStyle(color: HuntColors.muted, fontSize: 13)),
        const SizedBox(height: 10),
        for (final t in vipPerks.skip(1).take(3)) perk(t, on: false),
        const SizedBox(height: 6),
        OutlinedButton(onPressed: openPlans, child: const Text('Upgrade to VIP')),
      ];
    } else {
      body = [
        head('FREE', 'Basic plan'),
        const SizedBox(height: 18),
        const Text('You have', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        for (final t in freePerks) perk(t),
        const SizedBox(height: 4),
        const Text('Unlock with PRO', style: TextStyle(color: HuntColors.muted, fontSize: 13)),
        const SizedBox(height: 10),
        for (final t in proPerks.take(4)) perk(t, on: false),
        const SizedBox(height: 6),
        ElevatedButton(onPressed: openPlans, child: const Text('See plans')),
      ];
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: card(border: plan == Plan.free ? null : HuntColors.text.withOpacity(0.35)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
    );
  }
}
