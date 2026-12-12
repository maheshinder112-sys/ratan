import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'terms_screen.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  String tier = 'pro'; // pro | vip
  bool yearly = false;
  bool busy = false;

  int price(Map<String, dynamic> cfg, String key) =>
      ((cfg[key] ?? defaultPrices[key] ?? 0) as num).toInt();

  Future<void> pay(Map<String, dynamic> cfg) async {
    final cfgUpi = (cfg['upiId'] ?? '') as String;
    final upi = cfgUpi.isEmpty ? defaultUpiId : cfgUpi;
    final payee = (cfg['upiName'] ?? 'HUNT') as String;
    final key = '${tier}_${yearly ? 'year' : 'month'}';
    final amount = price(cfg, key);
    final note = 'HUNT ${tier.toUpperCase()} ${yearly ? 'Yearly' : 'Monthly'}';
    if (upi.isEmpty) {
      toast(context, 'Payments are not set up yet. Please contact the admin.');
      return;
    }
    final uri = Uri.parse(
        'upi://pay?pa=${Uri.encodeComponent(upi)}&pn=${Uri.encodeComponent(payee)}&am=$amount&cu=INR&tn=${Uri.encodeComponent(note)}');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) toast(context, 'No UPI app found. Pay $amount to $upi manually.');
    } catch (_) {
      if (mounted) toast(context, 'No UPI app found. Pay ₹$amount to $upi manually.');
    }
    if (!mounted) return;
    final utr = await askText(context, 'Payment done?',
        'Enter the UPI transaction ID (UTR) from your payment app');
    if (utr == null || utr.trim().isEmpty || !mounted) return;
    setState(() => busy = true);
    final u = (await userRef().get()).data() ?? {};
    await paymentsRef.add({
      'uid': myUid,
      'name': u['name'] ?? 'Player',
      'email': FirebaseAuth.instance.currentUser?.email ?? '',
      'plan': tier,
      'period': yearly ? 'year' : 'month',
      'amount': amount,
      'utr': utr.trim(),
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'createdMs': nowMs(),
    });
    if (mounted) {
      setState(() => busy = false);
      toast(context, 'Request sent! Your plan will be active once the admin confirms it.');
    }
  }

  Widget perks(List<String> items, Color c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final p in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.check_circle, size: 18, color: c),
                const SizedBox(width: 8),
                Expanded(child: Text(p, style: const TextStyle(fontSize: 14))),
              ]),
            ),
        ],
      );

  Widget tierCard(String id, String title, List<String> items, Color c, Map<String, dynamic> cfg) {
    final selected = tier == id;
    final m = price(cfg, '${id}_month'), y = price(cfg, '${id}_year');
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => setState(() => tier = id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: card(border: selected ? c : null, color: selected ? HuntColors.raised : null),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c)),
            const Spacer(),
            Text(yearly ? '₹$y / year' : '₹$m / month',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          perks(items, c),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('HUNT Premium')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: appConfigRef.snapshots(),
        builder: (context, cs) {
          final cfg = cs.data?.data() ?? {};
          return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: userRef().snapshots(),
            builder: (context, us) {
              final u = us.data?.data() ?? {};
              final plan = activePlan(u);
              final until = ((u['planUntil'] ?? 0) as num).toInt();
              return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: card(),
                  child: Row(children: [
                    const Text('Your plan', style: TextStyle(color: HuntColors.muted)),
                    const Spacer(),
                    Text(planLabel(plan), style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (plan != Plan.free && until > 0)
                      Text('  · until ${DateTime.fromMillisecondsSinceEpoch(until).toString().substring(0, 10)}',
                          style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                  ]),
                ),
                const SizedBox(height: 16),
                Segmented(
                  labels: const ['Monthly', 'Yearly (save more)'],
                  index: yearly ? 1 : 0,
                  onChanged: (i) => setState(() => yearly = i == 1),
                ),
                const SizedBox(height: 16),
                tierCard('pro', 'PRO', proPerks, HuntColors.text, cfg),
                tierCard('vip', 'VIP', vipPerks, HuntColors.gold, cfg),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: card(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('FREE', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    perks(freePerks, HuntColors.muted),
                  ]),
                ),
                const SizedBox(height: 20),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: paymentsRef.where('uid', isEqualTo: myUid).snapshots(),
                  builder: (context, ps) {
                    final pending = (ps.data?.docs ?? []).where((d) => d.data()['status'] == 'pending');
                    if (pending.isEmpty) return const SizedBox.shrink();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: card(border: HuntColors.hider),
                      child: const Text('Your payment is waiting for admin approval.',
                          style: TextStyle(color: HuntColors.hider)),
                    );
                  },
                ),
                ElevatedButton(
                  onPressed: busy ? null : () => pay(cfg),
                  child: Text('Pay ₹${price(cfg, '${tier}_${yearly ? 'year' : 'month'}')} with UPI'),
                ),
                const SizedBox(height: 10),
                const Text(
                  'One-time payment, no auto-renew. Prices include all taxes. After paying, enter the transaction ID — your plan starts once the admin confirms it. Power-ups are the same for everyone: no pay-to-win.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: HuntColors.muted, fontSize: 12),
                ),
                TextButton(
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const TermsScreen())),
                  child: const Text('Terms, Refunds & Privacy'),
                ),
              ]);
            },
          );
        },
      ),
    );
  }
}
