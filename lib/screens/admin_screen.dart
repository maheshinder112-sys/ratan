import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../plans.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// Only visible to the admin email(s) in plans.dart.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin panel'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Payments'),
            Tab(text: 'Users'),
            Tab(text: 'Settings'),
          ]),
        ),
        body: const TabBarView(children: [_Payments(), _Users(), _Settings()]),
      ),
    );
  }
}

int _days(String period) => period == 'year' ? 365 : 30;

Future<void> grantPlan(String uid, String plan, int days) async {
  final until = plan == 'free' ? 0 : nowMs() + days * 86400000;
  await userRef(uid).set({'plan': plan, 'planUntil': until}, SetOptions(merge: true));
}

class _Payments extends StatelessWidget {
  const _Payments();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: paymentsRef.orderBy('createdMs', descending: true).limit(100).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Center(
              child: Text('No payment requests yet', style: TextStyle(color: HuntColors.muted)));
        }
        return ListView(padding: const EdgeInsets.all(16), children: [
          for (final d in docs) _PaymentTile(d.reference, d.data()),
        ]);
      },
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final DocumentReference<Map<String, dynamic>> ref;
  final Map<String, dynamic> p;
  const _PaymentTile(this.ref, this.p);

  @override
  Widget build(BuildContext context) {
    final status = p['status'] ?? 'pending';
    final pending = status == 'pending';
    final color = status == 'approved'
        ? const Color(0xFF7EE0A0)
        : (status == 'rejected' ? HuntColors.danger : HuntColors.hider);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: card(border: pending ? HuntColors.hider : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${p['name']} · ${(p['plan'] ?? '').toString().toUpperCase()} ${p['period']}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Text('₹${p['amount']}', style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 4),
        Text('${p['email']}', style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
        SelectableText('UTR: ${p['utr']}', style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 4),
        Text(status.toString().toUpperCase(),
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        if (pending) ...[
          const SizedBox(height: 10),
          const Text('Check that this UTR and amount arrived in your UPI app before approving.',
              style: TextStyle(color: HuntColors.muted, fontSize: 12)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => ref.update({'status': 'rejected', 'decidedMs': nowMs()}),
                child: const Text('Reject'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                onPressed: () async {
                  await grantPlan(p['uid'], p['plan'], _days(p['period'] ?? 'month'));
                  await ref.update({'status': 'approved', 'decidedMs': nowMs()});
                  if (context.mounted) toast(context, 'Plan activated for ${p['name']}');
                },
                child: const Text('Approve'),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}

class _Users extends StatelessWidget {
  const _Users();

  Future<void> edit(BuildContext context, String uid, Map<String, dynamic> u) async {
    final choice = await showModalBottomSheet<List<Object>>(
      context: context,
      backgroundColor: HuntColors.bg,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
          Text('Set plan for ${u['name']}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final o in const [
            ['PRO · 1 month', 'pro', 30],
            ['PRO · 1 year', 'pro', 365],
            ['VIP · 1 month', 'vip', 30],
            ['VIP · 1 year', 'vip', 365],
            ['VIP · forever', 'vip', 36500],
            ['Remove plan (FREE)', 'free', 0],
          ])
            ListTile(
              title: Text(o[0] as String),
              onTap: () => Navigator.pop(ctx, [o[1], o[2]]),
            ),
        ]),
      ),
    );
    if (choice == null) return;
    await grantPlan(uid, choice[0] as String, choice[1] as int);
    if (context.mounted) toast(context, 'Updated ${u['name']}');
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').limit(500).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? [];
        return ListView(padding: const EdgeInsets.all(16), children: [
          Text('${docs.length} players', style: const TextStyle(color: HuntColors.muted)),
          const SizedBox(height: 8),
          for (final d in docs)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Avatar(Player({'name': d.data()['name'] ?? '?'}).initials,
                  color: HuntColors.text, bg: HuntColors.raised, photo: d.data()['photo'] as String?),
              title: Row(children: [
                Flexible(child: Text('${d.data()['name'] ?? 'Player'}', overflow: TextOverflow.ellipsis)),
                PlanBadge(activePlan(d.data()).name),
              ]),
              subtitle: Text('${d.data()['games'] ?? 0} games · ${d.data()['catches'] ?? 0} catches',
                  style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
              trailing: const Icon(Icons.edit, size: 18),
              onTap: () => edit(context, d.id, d.data()),
            ),
        ]);
      },
    );
  }
}

class _Settings extends StatefulWidget {
  const _Settings();
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  final c = <String, TextEditingController>{
    'upiId': TextEditingController(),
    'upiName': TextEditingController(),
    'supportPhone': TextEditingController(),
    for (final k in defaultPrices.keys) k: TextEditingController(),
  };
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    appConfigRef.get().then((s) {
      final d = s.data() ?? {};
      c['upiId']!.text = ((d['upiId'] ?? '') as String).isEmpty ? defaultUpiId : d['upiId'] as String;
      c['upiName']!.text = (d['upiName'] ?? 'HUNT') as String;
      c['supportPhone']!.text = (d['supportPhone'] ?? '') as String;
      for (final k in defaultPrices.keys) {
        c[k]!.text = '${d[k] ?? defaultPrices[k]}';
      }
      if (mounted) setState(() => loaded = true);
    });
  }

  Future<void> save() async {
    final data = <String, dynamic>{
      'upiId': c['upiId']!.text.trim(),
      'upiName': c['upiName']!.text.trim(),
      'supportPhone': c['supportPhone']!.text.trim(),
    };
    for (final k in defaultPrices.keys) {
      data[k] = int.tryParse(c[k]!.text.trim()) ?? defaultPrices[k];
    }
    await appConfigRef.set(data, SetOptions(merge: true));
    if (mounted) toast(context, 'Saved');
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return const Center(child: CircularProgressIndicator());
    Widget field(String k, String label, {bool number = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c[k],
            keyboardType: number ? TextInputType.number : TextInputType.text,
            decoration: InputDecoration(labelText: label),
          ),
        );
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Payments go straight to this UPI ID.',
          style: TextStyle(color: HuntColors.muted)),
      const SizedBox(height: 12),
      field('upiId', 'Your UPI ID (e.g. name@okaxis)'),
      field('upiName', 'Name shown in UPI apps'),
      field('supportPhone', 'WhatsApp number for VIP support (e.g. 9198xxxxxxxx)', number: true),
      const SizedBox(height: 8),
      const Text('Prices (₹)', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      field('pro_month', 'PRO monthly', number: true),
      field('pro_year', 'PRO yearly', number: true),
      field('vip_month', 'VIP monthly', number: true),
      field('vip_year', 'VIP yearly', number: true),
      ElevatedButton(onPressed: save, child: const Text('Save settings')),
    ]);
  }
}
