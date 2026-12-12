import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../levels.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_screen.dart';
import 'subscription_screen.dart';
import 'terms_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int path = 0; // 0 hunter, 1 hider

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
                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF1A1406))),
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
      appBar: AppBar(title: const Text('Profile & Levels')),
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
            Container(
              padding: const EdgeInsets.all(16),
              decoration: card(),
              child: Column(children: [
                Row(children: [
                  Container(
                    width: 92,
                    height: 92,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: accent, width: 2.5),
                      boxShadow: [BoxShadow(color: accent.withOpacity(0.25), blurRadius: 18)],
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('LEVEL', style: TextStyle(color: HuntColors.muted, letterSpacing: 3, fontSize: 12)),
                      Text('$level',
                          style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: accent, height: 1.1)),
                    ]),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Text('PROGRESSION',
                            style: TextStyle(color: HuntColors.muted, letterSpacing: 2.5, fontWeight: FontWeight.w700, fontSize: 13)),
                        const Spacer(),
                        Text('${(frac * 100).round()}%',
                            style: TextStyle(color: accent, fontFamily: 'monospace', fontWeight: FontWeight.w700)),
                      ]),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: frac),
                          duration: const Duration(milliseconds: 900),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, __) => LinearProgressIndicator(
                            value: v,
                            minHeight: 10,
                            color: accent,
                            backgroundColor: const Color(0xFF1E2333),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text('${xp.toInt()} / $next XP',
                          style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 15)),
                    ]),
                  ),
                ]),
                const Divider(height: 28, color: HuntColors.line),
                Row(children: [
                  Icon(Icons.card_giftcard, color: accent, size: 20),
                  const SizedBox(width: 10),
                  const Text('Next rank',
                      style: TextStyle(color: HuntColors.muted, letterSpacing: 1.5, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Builder(builder: (_) {
                    final nx = ranks.where((r) => r.minLevel > level).toList();
                    return Text(
                        nx.isEmpty ? 'Max rank reached. Legend!' : 'Lv. ${nx.first.minLevel}: ${nx.first.name} — ${nx.first.perk}',
                        style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700));
                  }),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              tile(Icons.sports_esports, const Color(0xFF4FD6FF), '$games', 'Games played'),
              const SizedBox(width: 10),
              tile(Icons.gps_fixed, const Color(0xFF4ADE9B), '$catches', 'Catches'),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              tile(Icons.shield_moon, const Color(0xFFB18CFF), '$survived', 'Escapes'),
              const SizedBox(width: 10),
              tile(Icons.local_fire_department, const Color(0xFFFF5A6E),
                  '${levelForXp(((u['hunterXp'] ?? 0) as num).toInt()) + levelForXp(((u['hiderXp'] ?? 0) as num).toInt())}',
                  'Total level'),
            ]),
            if (atLeast(plan, Plan.pro)) ...[
              const SizedBox(height: 10),
              Row(children: [
                stat(games == 0 ? '-' : (catches / games).toStringAsFixed(1), 'Catches / game'),
                const SizedBox(width: 10),
                stat(games == 0 ? '-' : '${(survived * 100 / games).round()}%', 'Survival rate'),
              ]),
            ],
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: card(border: plan == Plan.vip ? HuntColors.gold : null),
                child: Row(children: [
                  Icon(Icons.workspace_premium,
                      color: plan == Plan.vip ? HuntColors.gold : HuntColors.text),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(plan == Plan.free ? 'Upgrade to PRO or VIP' : 'Your plan: ${planLabel(plan)}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const Icon(Icons.chevron_right),
                ]),
              ),
            ),
            if (atLeast(plan, Plan.vip)) ...[
              const SizedBox(height: 16),
              const Text('VIP · Your map marker colour', style: TextStyle(color: HuntColors.gold)),
              const SizedBox(height: 8),
              Wrap(spacing: 10, children: [
                for (final e in markerColors.entries)
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => userRef().set({'markerColor': e.value}, SetOptions(merge: true)),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(e.value),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: u['markerColor'] == e.value ? HuntColors.text : Colors.transparent,
                            width: 3),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final cfg = (await appConfigRef.get()).data() ?? {};
                  final phone = ((cfg['supportPhone'] ?? '') as String).replaceAll(RegExp(r'[^0-9]'), '');
                  if (phone.isEmpty) {
                    if (context.mounted) toast(context, 'Support number not set yet');
                    return;
                  }
                  await launchUrl(Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent('Hi! I am a HUNT VIP member ($name).')}'),
                      mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.support_agent, color: HuntColors.gold),
                label: const Text('VIP priority support (WhatsApp)'),
              ),
            ],
            if (atLeast(plan, Plan.pro)) ...[
              const SizedBox(height: 16),
              const Text('Match history', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: userRef().collection('history').orderBy('ms', descending: true).limit(20).snapshots(),
                builder: (context, hs) {
                  final docs = hs.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return const Text('Play a game to see it here', style: TextStyle(color: HuntColors.muted));
                  }
                  return Column(children: [
                    for (final d in docs)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: card(),
                        child: Row(children: [
                          Icon(d.data()['role'] == 'hunter' ? Icons.gps_fixed : Icons.visibility_off,
                              size: 18, color: d.data()['role'] == 'hunter' ? HuntColors.hunter : HuntColors.hider),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                                '${(d.data()['roomName'] ?? '').toString().isNotEmpty ? d.data()['roomName'] : modeById(d.data()['mode'] as String?).name} · ${d.data()['result']}',
                                overflow: TextOverflow.ellipsis),
                          ),
                          Text('+${d.data()['xp']} XP', style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                        ]),
                      ),
                  ]);
                },
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsScreen())),
              child: const Text('Terms, Refunds & Privacy'),
            ),
            if (isAdmin) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminScreen())),
                icon: const Icon(Icons.admin_panel_settings),
                label: const Text('Admin panel'),
              ),
            ],
            const SizedBox(height: 16),
            Segmented(
              labels: const ['Hunter path', 'Hider path'],
              index: path,
              activeColors: const [HuntColors.hunterSoft, HuntColors.hiderSoft],
              onChanged: (i) => setState(() => path = i),
            ),
            const SizedBox(height: 12),
            for (final r in ranks)
              Builder(builder: (_) {
                final isNow = r == current;
                final unlocked = level >= r.minLevel;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: card(
                    color: isNow ? (hunting ? const Color(0xFF151927) : const Color(0xFF0E1630)) : null,
                    border: isNow ? accent : const Color(0xFF1E2333),
                  ),
                  child: Row(children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: HuntColors.bg, borderRadius: BorderRadius.circular(10)),
                      child: Text('${r.minLevel}',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: unlocked ? accent : HuntColors.muted)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.name,
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isNow ? accent : (unlocked ? HuntColors.text : HuntColors.muted))),
                        Text(r.perk, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                      ]),
                    ),
                    Text(isNow ? 'Current' : (unlocked ? 'Unlocked' : 'Lv ${r.minLevel}'),
                        style: const TextStyle(color: HuntColors.muted, fontSize: 11)),
                  ]),
                );
              }),
          ]);
        },
      ),
    );
  }
}
