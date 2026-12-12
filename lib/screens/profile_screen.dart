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
                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF0A1020))),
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
                            backgroundColor: const Color(0xFF1E2A48),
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
              tile(Icons.sports_esports, const Color(0xFF5CC8FF), '$games', 'Games played'),
              const SizedBox(width: 10),
              tile(Icons.gps_fixed, const Color(0xFF5CC8FF), '$catches', 'Catches'),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              tile(Icons.shield_moon, const Color(0xFFEAF6FF), '$survived', 'Escapes'),
              const SizedBox(width: 10),
              tile(Icons.local_fire_department, const Color(0xFF5CC8FF),
                  '${levelForXp(((u['hunterXp'] ?? 0) as num).toInt()) + levelForXp(((u['hiderXp'] ?? 0) as num).toInt())}',
                  'Total level'),
            ]),
            if (atLeast(plan, Plan.pro)) ...[
              const SizedBox(height: 10),
              Row(children: [
                tile(Icons.track_changes, const Color(0xFF5CC8FF),
                    games == 0 ? '0.0' : (catches / games).toStringAsFixed(1), 'Catches / game'),
                const SizedBox(width: 10),
                tile(Icons.shield, const Color(0xFFEAF6FF),
                    games == 0 ? '0%' : '${(survived * 100 / games).round()}%', 'Survival rate'),
              ]),
            ],
            const SizedBox(height: 22),
            Row(children: [
              Expanded(child: _section(Icons.military_tech, 'BADGES', const Color(0xFF5CC8FF))),
              Text('${badges.where((b) => hasBadge(b, u)).length} / ${badges.length}',
                  style: const TextStyle(color: HuntColors.muted, fontFamily: 'monospace', fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.78,
              children: [
                for (final b in badges)
                  Builder(builder: (_) {
                    final got = hasBadge(b, u);
                    return GestureDetector(
                      onTap: () => toast(context, got ? '${b.name} unlocked!' : '${b.name}: ${b.how}'),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: card(color: got ? b.color.withOpacity(0.10) : null, border: got ? b.color.withOpacity(0.7) : null),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: got ? b.color.withOpacity(0.2) : HuntColors.raised,
                              boxShadow: got ? [BoxShadow(color: b.color.withOpacity(0.4), blurRadius: 12)] : null,
                            ),
                            child: Icon(got ? b.icon : Icons.lock, size: 22, color: got ? b.color : HuntColors.muted),
                          ),
                          const SizedBox(height: 6),
                          Text(b.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: got ? HuntColors.text : HuntColors.muted)),
                        ]),
                      ),
                    );
                  }),
              ],
            ),
            const SizedBox(height: 22),
            _PlanCard(plan: plan, until: ((u['planUntil'] ?? 0) as num).toInt()),
            if (atLeast(plan, Plan.vip)) ...[
              const SizedBox(height: 22),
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
            if (atLeast(plan, Plan.pro)) ...[
              const SizedBox(height: 22),
              _section(Icons.history, 'MATCH HISTORY', const Color(0xFF5CC8FF)),
              const SizedBox(height: 12),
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
                        final c = hunter ? const Color(0xFF5CC8FF) : const Color(0xFFEAF6FF);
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
                                  color: (win ? const Color(0xFF5CC8FF) : HuntColors.danger).withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(res.toUpperCase(),
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1,
                                        color: win ? const Color(0xFF5CC8FF) : HuntColors.danger)),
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
            const SizedBox(height: 22),
            _section(hunting ? Icons.gps_fixed : Icons.visibility_off, 'RANK PATH', accent),
            const SizedBox(height: 12),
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
            const SizedBox(height: 10),
            _section(Icons.tune, 'MORE', HuntColors.muted),
            const SizedBox(height: 12),
            if (isAdmin)
              _row(
                icon: Icons.admin_panel_settings,
                color: const Color(0xFF5CC8FF),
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
class _PlanCard extends StatefulWidget {
  final Plan plan;
  final int until;
  const _PlanCard({required this.plan, required this.until});
  @override
  State<_PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<_PlanCard> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    final colors = p == Plan.vip
        ? const [Color(0xFF1A0A0E), Color(0xFF4A0A14), Color(0xFF12060A)]
        : p == Plan.pro
            ? const [Color(0xFF1A1D26), Color(0xFF2E3444), Color(0xFF12141C)]
            : const [Color(0xFF1A0A0E), Color(0xFF4A0A14), Color(0xFF12060A)];
    final edge = p == Plan.pro ? HuntColors.text : HuntColors.hunter;
    final title = p == Plan.vip ? 'VIP MEMBER' : (p == Plan.pro ? 'PRO MEMBER' : 'GO PREMIUM');
    final sub = p == Plan.free
        ? 'Unlock all modes, bigger games and gold extras'
        : (widget.until > 0
            ? 'Active until ${DateTime.fromMillisecondsSinceEpoch(widget.until).day}/${DateTime.fromMillisecondsSinceEpoch(widget.until).month}/${DateTime.fromMillisecondsSinceEpoch(widget.until).year}'
            : 'Active');
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
      child: AnimatedBuilder(
        animation: c,
        builder: (_, child) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: edge, width: 1.6),
            gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
            boxShadow: [BoxShadow(color: edge.withOpacity(0.25), blurRadius: 24)],
          ),
          child: Stack(children: [
            Positioned.fill(
              child: FractionalTranslation(
                translation: Offset(-1.2 + 2.4 * c.value, 0),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.white.withOpacity(0),
                      Colors.white.withOpacity(0.10),
                      Colors.white.withOpacity(0),
                    ]),
                  ),
                ),
              ),
            ),
            child!,
          ]),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: edge.withOpacity(0.15),
                border: Border.all(color: edge.withOpacity(0.6)),
              ),
              child: Icon(p == Plan.vip ? Icons.workspace_premium : (p == Plan.pro ? Icons.bolt : Icons.diamond_outlined),
                  color: edge, size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(title,
                      maxLines: 1,
                      style: TextStyle(color: edge, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 2)),
                ),
                const SizedBox(height: 4),
                Text(sub, style: const TextStyle(color: Color(0xFFD8DCE6), fontSize: 13)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: edge, borderRadius: BorderRadius.circular(12)),
              child: Text(p == Plan.free ? 'UPGRADE' : 'VIEW',
                  style: TextStyle(
                      color: edge.computeLuminance() > 0.5 ? const Color(0xFF0A1020) : Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 1.5)),
            ),
          ]),
        ),
      ),
    );
  }
}
