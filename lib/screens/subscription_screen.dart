import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../plans.dart';
import '../seasons.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'terms_screen.dart';

/// HUNT Pass: one festival season at a time, one-time payment, never renews.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  bool busy = false;
  Timer? tick;

  @override
  void initState() {
    super.initState();
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  int price(Map<String, dynamic> cfg) => ((cfg['pass'] ?? defaultPrices['pass'] ?? 79) as num).toInt();

  Future<void> pay(Map<String, dynamic> cfg, Season s) async {
    final cfgUpi = (cfg['upiId'] ?? '') as String;
    final upi = cfgUpi.isEmpty ? defaultUpiId : cfgUpi;
    final payee = (cfg['upiName'] ?? 'HUNT') as String;
    final amount = price(cfg);
    final note = 'HUNT Pass ${s.name}';
    final uri = Uri.parse(
        'upi://pay?pa=${Uri.encodeComponent(upi)}&pn=${Uri.encodeComponent(payee)}&am=$amount&cu=INR&tn=${Uri.encodeComponent(note)}');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) toast(context, 'No UPI app found. Pay ₹$amount to $upi manually.');
    } catch (_) {
      if (mounted) toast(context, 'No UPI app found. Pay ₹$amount to $upi manually.');
    }
    if (!mounted) return;
    final utr = await askText(context, 'Payment done?', 'UPI transaction ID (UTR) from your payment app');
    if (utr == null || utr.trim().isEmpty || !mounted) return;
    setState(() => busy = true);
    final u = (await userRef().get()).data() ?? {};
    await paymentsRef.add({
      'uid': myUid,
      'name': u['name'] ?? 'Player',
      'email': FirebaseAuth.instance.currentUser?.email ?? '',
      'plan': 'vip',
      'period': 'season',
      'passId': seasonPassId(),
      'until': seasonEnd().millisecondsSinceEpoch,
      'amount': amount,
      'utr': utr.trim(),
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'createdMs': nowMs(),
    });
    if (mounted) {
      setState(() => busy = false);
      toast(context, 'Got it. Your Pass turns on as soon as we confirm the payment.');
    }
  }

  Widget unlock(IconData icon, String title, String sub, Season s) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: s.a.withOpacity(0.45)),
          color: s.a.withOpacity(0.06),
        ),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: s.a.withOpacity(0.15), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: s.a),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              const SizedBox(height: 2),
              Text(sub, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = currentSeason;
    final left = seasonEnd().difference(DateTime.now());
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: appConfigRef.snapshots(),
          builder: (context, cs) {
            final cfg = cs.data?.data() ?? {};
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: userRef().snapshots(),
              builder: (context, us) {
                final u = us.data?.data() ?? {};
                final has = activePlan(u) == Plan.vip;
                final until = ((u['planUntil'] ?? 0) as num).toInt();
                return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 120), children: [
                  const Text('HUNT PASS',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, letterSpacing: 6, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 14),
                  SeasonArt(
                    season: s,
                    height: 330,
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.35),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text('Festival season',
                              style: TextStyle(color: s.a, fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                        const Spacer(),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(s.name,
                              maxLines: 1,
                              style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w700, height: 1.05)),
                        ),
                        const SizedBox(height: 6),
                        Text(s.tagline, style: const TextStyle(fontSize: 16, color: Color(0xFFDADADA))),
                        const SizedBox(height: 14),
                        Row(children: [
                          const Icon(Icons.timer_outlined, size: 16),
                          const SizedBox(width: 6),
                          Text('${countdown(left)} left', style: const TextStyle(fontWeight: FontWeight.w600)),
                        ]),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text('In this Pass', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  unlock(Icons.palette_outlined, 'Season colour', 'Your pin and name glow in ${s.name} colours', s),
                  unlock(Icons.emoji_emotions_outlined, '3 festival emotes', s.emotes.map((e) => '"$e"').join(' · '), s),
                  unlock(Icons.military_tech_outlined, 'Season badge', 'Proof you played ${s.name}. Yours forever.', s),
                  const SizedBox(height: 18),
                  const Text('Plus, all season long', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  for (final t in const [
                    'Every game mode, including Shrinking Zone and Infection',
                    'Bigger games: up to 30 players and 6 teams',
                    'Faster pings, longer games, bigger zones',
                    'Match history, rematch and room names',
                    'All 7 colours and the exclusive avatars',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(Icons.check, size: 17, color: s.a),
                        const SizedBox(width: 10),
                        Expanded(child: Text(t)),
                      ]),
                    ),
                  const SizedBox(height: 16),
                  StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: paymentsRef.where('uid', isEqualTo: myUid).snapshots(),
                    builder: (context, ps) {
                      final pending = (ps.data?.docs ?? []).where((d) => d.data()['status'] == 'pending');
                      if (pending.isEmpty) return const SizedBox.shrink();
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: card(),
                        child: const Text('Payment received. Waiting for confirmation.',
                            style: TextStyle(color: HuntColors.muted)),
                      );
                    },
                  ),
                  if (has)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: card(border: s.a),
                      child: Text(
                          'Your Pass is on${until > 0 ? ' until ${DateTime.fromMillisecondsSinceEpoch(until).day}/${DateTime.fromMillisecondsSinceEpoch(until).month}' : ''}. Have fun!',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    )
                  else
                    SizedBox(
                      height: 58,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: s.a,
                          foregroundColor: const Color(0xFF0E0E10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        ),
                        onPressed: busy ? null : () => pay(cfg, s),
                        child: Text('Get the Pass · ₹${price(cfg)}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  const SizedBox(height: 10),
                  const Text(
                    'One season, one payment, no auto-renew. Joining a friend\'s game is always free. Power-ups are the same for everyone.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: HuntColors.muted, fontSize: 12),
                  ),
                  TextButton(
                    onPressed: () =>
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsScreen())),
                    child: const Text('Terms and refunds', style: TextStyle(color: HuntColors.muted)),
                  ),
                ]);
              },
            );
          },
        ),
      ),
    );
  }
}
