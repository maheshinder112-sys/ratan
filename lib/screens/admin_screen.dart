import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../achievements.dart';
import '../levels.dart';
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
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Admin panel'),
          bottom: TabBar(isScrollable: true, tabs: [
            Tab(text: 'ME'),
            Tab(text: 'Payments'),
            Tab(text: 'Users'),
            Tab(text: 'Settings'),
          ]),
        ),
        body: TabBarView(children: [_GodMode(), _Payments(), _Users(), _Settings()]),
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
          return Center(
              child: Text('No payment requests yet', style: TextStyle(color: HuntColors.muted)));
        }
        return ListView(padding: EdgeInsets.all(16), children: [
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
        ? HuntColors.text
        : (status == 'rejected' ? HuntColors.danger : HuntColors.hider);
    return Container(
      margin: EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.all(14),
      decoration: card(border: pending ? HuntColors.hider : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${p['name']} · ${(p['plan'] ?? '').toString().toUpperCase()} ${p['period']}',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          Text('₹${p['amount']}', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        SizedBox(height: 4),
        Text('${p['email']}', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
        SelectableText('UTR: ${p['utr']}', style: TextStyle(fontSize: 13)),
        SizedBox(height: 4),
        Text(status.toString().toUpperCase(),
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        if (pending) ...[
          SizedBox(height: 10),
          Text('Check that this UTR and amount arrived in your UPI app before approving.',
              style: TextStyle(color: HuntColors.muted, fontSize: 12)),
          SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => ref.update({'status': 'rejected', 'decidedMs': nowMs()}),
                child: Text('Reject'),
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                onPressed: () async {
                  if (p['until'] != null) {
                    await userRef(p['uid']).set({
                      'plan': 'vip',
                      'planUntil': p['until'],
                      if (p['passId'] != null) 'pass_${p['passId']}': true,
                    }, SetOptions(merge: true));
                  } else {
                    await grantPlan(p['uid'], p['plan'], _days(p['period'] ?? 'month'));
                  }
                  await ref.update({'status': 'approved', 'decidedMs': nowMs()});
                  if (context.mounted) toast(context, 'Plan activated for ${p['name']}');
                },
                child: Text('Approve'),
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
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Edit ${u['name'] ?? 'Player'}')),
          body: _GodMode(uid: uid),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').limit(500).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? [];
        return ListView(padding: EdgeInsets.all(16), children: [
          Text('${docs.length} players', style: TextStyle(color: HuntColors.muted)),
          SizedBox(height: 8),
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
                  style: TextStyle(color: HuntColors.muted, fontSize: 12)),
              trailing: Icon(Icons.edit, size: 18),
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
    'agoraAppId': TextEditingController(),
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
      c['agoraAppId']!.text = (d['agoraAppId'] ?? '') as String;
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
      'agoraAppId': c['agoraAppId']!.text.trim(),
    };
    for (final k in defaultPrices.keys) {
      data[k] = int.tryParse(c[k]!.text.trim()) ?? defaultPrices[k];
    }
    await appConfigRef.set(data, SetOptions(merge: true));
    if (mounted) toast(context, 'Saved');
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return Center(child: CircularProgressIndicator());
    Widget field(String k, String label, {bool number = false}) => Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c[k],
            keyboardType: number ? TextInputType.number : TextInputType.text,
            decoration: InputDecoration(labelText: label),
          ),
        );
    return ListView(padding: EdgeInsets.all(16), children: [
      Text('Payments go straight to this UPI ID.',
          style: TextStyle(color: HuntColors.muted)),
      SizedBox(height: 12),
      field('upiId', 'Your UPI ID (e.g. name@okaxis)'),
      field('upiName', 'Name shown in UPI apps'),
      field('supportPhone', 'WhatsApp support number (e.g. 9198xxxxxxxx)', number: true),
      SizedBox(height: 8),
      Text('Prices (₹)', style: TextStyle(fontWeight: FontWeight.w700)),
      SizedBox(height: 12),
      field('pass', 'HUNT Pass (one season)', number: true),
      SizedBox(height: 8),
      Text('Team radio', style: TextStyle(fontWeight: FontWeight.w700)),
      SizedBox(height: 4),
      Text('Paste the App ID from console.agora.io (project in Testing mode, no certificate).',
          style: TextStyle(color: HuntColors.muted)),
      SizedBox(height: 12),
      field('agoraAppId', 'Agora App ID'),
      ElevatedButton(onPressed: save, child: Text('Save settings')),
    ]);
  }
}


/// Admin's own super powers.
class _GodMode extends StatelessWidget {
  final String? uid;
  const _GodMode({this.uid});

  String get id => uid ?? myUid;
  bool get me => id == myUid;

  Future<void> setLevel(BuildContext context, String field, String label) async {
    final v = await askText(context, 'Set $label level', '1 - 100', keyboard: TextInputType.number);
    final lv = int.tryParse(v ?? '');
    if (lv == null || lv < 1) return;
    await userRef(id).set({field: xpForLevel(lv.clamp(1, 100))}, SetOptions(merge: true));
    if (context.mounted) toast(context, '$label level set to ${lv.clamp(1, 100)}');
  }

  Future<void> setNum(BuildContext context, String field, String label) async {
    final v = await askText(context, 'Set $label', 'any number', keyboard: TextInputType.number);
    final n = int.tryParse(v ?? '');
    if (n == null || n < 0) return;
    await userRef(id).set({field: n}, SetOptions(merge: true));
    if (context.mounted) toast(context, '$label set to $n');
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: userRef(id).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? {};
        final hx = ((u['hunterXp'] ?? 0) as num).toInt();
        final dx = ((u['hiderXp'] ?? 0) as num).toInt();
        final god = u['godMode'] == true;
        Widget btn(IconData ic, Color c, String t, String sub, VoidCallback onTap) => Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Material(
                color: HuntColors.surface,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onTap,
                  child: Container(
                    padding: EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16), border: Border.all(color: c.withOpacity(0.5))),
                    child: Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: c.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
                        child: Icon(ic, color: c),
                      ),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t, style: TextStyle(fontWeight: FontWeight.w800)),
                          Text(sub, style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            );
        return ListView(padding: EdgeInsets.all(16), children: [
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(colors: [Color(0xFF1A0A0E), Color(0xFF4A0A14)]),
              border: Border.all(color: HuntColors.text),
            ),
            child: Row(children: [
              Icon(Icons.bolt, color: Colors.white, size: 34),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me ? 'GOD MODE' : '${u['name'] ?? 'Player'}'.toUpperCase(), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 3, fontSize: 18)),
                  Text('Hunter Lv ${levelForXp(hx)} · Hider Lv ${levelForXp(dx)} · ${planLabel(activePlan(u))}',
                      style: TextStyle(color: Color(0xFFD8DCE6), fontSize: 12)),
                ]),
              ),
            ]),
          ),
          SizedBox(height: 16),
          btn(Icons.workspace_premium, HuntColors.gold, me ? 'Give me the Pass forever' : 'Give Pass forever', 'All premium features, never expires',
              () async {
            await grantPlan(id, 'vip', 36500);
            if (context.mounted) toast(context, me ? 'You have the Pass forever' : '${u['name']} has the Pass forever');
          }),
          btn(Icons.gps_fixed, HuntColors.text, me ? 'Set my Hunter level' : 'Set Hunter level', 'Jump to any level 1 - 100',
              () => setLevel(context, 'hunterXp', 'Hunter')),
          btn(Icons.visibility_off, HuntColors.text, me ? 'Set my Hider level' : 'Set Hider level', 'Jump to any level 1 - 100',
              () => setLevel(context, 'hiderXp', 'Hider')),
          btn(Icons.military_tech, HuntColors.text, 'Unlock all badges', 'Every badge on your profile', () async {
            final ids = badges.map((b) => b.id).toList();
            await userRef(id).set({'forceBadges': ids, 'seenBadges': ids}, SetOptions(merge: true));
            if (context.mounted) toast(context, 'All ${ids.length} badges unlocked');
          }),
          btn(Icons.sports_esports, HuntColors.text, 'Set games played', 'Change your stats',
              () => setNum(context, 'games', 'Games played')),
          btn(Icons.track_changes, HuntColors.text, 'Set catches', 'Change your stats',
              () => setNum(context, 'catches', 'Catches')),
          btn(Icons.shield, HuntColors.text, 'Set escapes', 'Change your stats',
              () => setNum(context, 'survived', 'Escapes')),
          btn(Icons.local_fire_department, HuntColors.text, 'Set daily streak', 'Change your streak',
              () => setNum(context, 'streak', 'Streak')),
          btn(Icons.lock_reset, HuntColors.muted, 'Reset badges', 'Back to only the badges really earned', () async {
            await userRef(id).set({'forceBadges': []}, SetOptions(merge: true));
            if (context.mounted) toast(context, 'Badges reset');
          }),
          btn(Icons.money_off, HuntColors.danger, 'Remove plan', 'Back to FREE', () async {
            await grantPlan(id, 'free', 0);
            if (context.mounted) toast(context, 'Plan removed');
          }),
          if (me) ...[
          SizedBox(height: 6),
          Container(
            padding: EdgeInsets.all(14),
            decoration: card(border: god ? HuntColors.text : null),
            child: Row(children: [
              Icon(Icons.all_inclusive, color: HuntColors.text),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Unlimited power-ups in games', style: TextStyle(fontWeight: FontWeight.w800)),
                  Text('99 Radar / Ghost / Decoy / Freeze from your next game',
                      style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                ]),
              ),
              Switch(
                value: god,
                activeColor: HuntColors.text,
                onChanged: (v) => userRef(id).set({'godMode': v}, SetOptions(merge: true)),
              ),
            ]),
          ),
          ],
        ]);
      },
    );
  }
}
