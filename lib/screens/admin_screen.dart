import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../achievements2.dart';
import '../levels.dart';
import '../plans.dart';
import '../seasons.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import '../live_ops.dart';
import 'approvals.dart';

// =====================================================================
// HUNT Command Center: the admin panel. Only visible to the admin email.
// =====================================================================

final _db = FirebaseFirestore.instance;

int _ms(dynamic v) {
  if (v is Timestamp) return v.millisecondsSinceEpoch;
  if (v is num) return v.toInt();
  return 0;
}

String _ago(int ms) {
  if (ms == 0) return '—';
  final s = (nowMs() - ms) ~/ 1000;
  if (s < 60) return 'just now';
  if (s < 3600) return '${s ~/ 60}m ago';
  if (s < 86400) return '${s ~/ 3600}h ago';
  if (s < 86400 * 30) return '${s ~/ 86400}d ago';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day}/${d.month}/${d.year}';
}

String _rupees(num n) {
  final s = n.round().toString();
  if (s.length <= 3) return '₹$s';
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '₹${parts.join(',')},$last3';
}

int _amount(Map<String, dynamic> p) => ((p['amount'] ?? 0) as num).toInt();
int _xp(Map<String, dynamic> u) => ((u['hunterXp'] ?? 0) as num).toInt() + ((u['hiderXp'] ?? 0) as num).toInt();
String _initials(Map<String, dynamic> u) => Player({'name': u['name'] ?? '?'}).initials;

Future<void> grantPlan(String uid, String plan, int days) async {
  final until = plan == 'free' ? 0 : nowMs() + days * 86400000;
  await userRef(uid).set({'plan': plan, 'planUntil': until}, SetOptions(merge: true));
}

Future<void> grantSeasonPass(String uid) => userRef(uid).set({
      'plan': 'vip',
      'planUntil': seasonEnd().millisecondsSinceEpoch,
      'pass_${seasonPassId()}': true,
    }, SetOptions(merge: true));

// ---------------------------------------------------------------- SHELL

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 8, vsync: this);

  static const _tabs = [
    (Icons.dashboard_outlined, 'Overview'),
    (Icons.verified_outlined, 'Approvals'),
    (Icons.payments_outlined, 'Payments'),
    (Icons.people_alt_outlined, 'Players'),
    (Icons.map_outlined, 'Games'),
    (Icons.campaign_outlined, 'Broadcast'),
    (Icons.tune, 'Settings'),
    (Icons.bolt, 'God mode'),
  ];

  @override
  void initState() {
    super.initState();
    tabs.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: HuntColors.hunter, borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.shield_moon_outlined, color: HuntColors.onHunter, size: 20),
          ),
          SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Command Center', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            Text('HUNT admin', style: TextStyle(fontSize: 11, color: HuntColors.muted)),
          ]),
        ]),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(56),
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: paymentsRef.where('status', isEqualTo: 'pending').snapshots(),
            builder: (context, snap) {
              final pending = snap.data?.docs.length ?? 0;
              return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
               stream: proposalsDoc.snapshots(),
               builder: (context, snap2) {
              final ideas = proposalsFrom(snap2.data).where((p) => p.data['status'] == 'pending').length;
              return SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.fromLTRB(12, 6, 12, 10),
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: _TabPill(
                          icon: _tabs[i].$1,
                          label: _tabs[i].$2,
                          on: tabs.index == i,
                          badge: i == 2 ? pending : (i == 1 ? ideas : 0),
                          onTap: () => tabs.animateTo(i),
                        ),
                      ),
                  ],
                ),
              );
               });
            },
          ),
        ),
      ),
      body: TabBarView(controller: tabs, children: [
        _Overview(goTo: (i) => tabs.animateTo(i)),
        const ApprovalsTab(),
        const _Payments(),
        const _Players(),
        const _Games(),
        const _Broadcast(),
        const _Settings(),
        _PlayerActions(uid: myUid),
      ]),
    );
  }
}

class _TabPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool on;
  final int badge;
  final VoidCallback onTap;
  const _TabPill({required this.icon, required this.label, required this.on, required this.badge, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: on ? HuntColors.text : HuntColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? HuntColors.text : HuntColors.line),
        ),
        child: Row(children: [
          Icon(icon, size: 17, color: on ? HuntColors.bg : HuntColors.muted),
          SizedBox(width: 6),
          Text(label,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: on ? HuntColors.bg : HuntColors.text)),
          if (badge > 0) ...[
            SizedBox(width: 6),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: HuntColors.danger, borderRadius: BorderRadius.circular(10)),
              child: Text('$badge', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
            ),
          ],
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- SMALL PARTS

Widget _section(String t, {Widget? trailing}) => Padding(
      padding: EdgeInsets.fromLTRB(2, 22, 2, 10),
      child: Row(children: [
        Expanded(
          child: Text(t.toUpperCase(),
              style: TextStyle(color: HuntColors.muted, fontSize: 12, letterSpacing: 1.8, fontWeight: FontWeight.w800)),
        ),
        if (trailing != null) trailing,
      ]),
    );

class _Stat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? sub;
  final Color? color;
  final VoidCallback? onTap;
  const _Stat(this.icon, this.label, this.value, {this.sub, this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = color ?? HuntColors.hunter;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(14),
        decoration: card(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: c.withOpacity(0.15), borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, size: 17, color: c),
            ),
            Spacer(),
            if (onTap != null) Icon(Icons.chevron_right, size: 18, color: HuntColors.muted),
          ]),
          SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, height: 1.1)),
          ),
          SizedBox(height: 2),
          Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          if (sub != null)
            Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: HuntColors.muted, fontSize: 11.5)),
        ]),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Chip(this.label, this.on, this.onTap);
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Duration(milliseconds: 150),
          margin: EdgeInsets.only(right: 8),
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: on ? HuntColors.hunter : HuntColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? HuntColors.hunter : HuntColors.line),
          ),
          child: Text(label,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: on ? HuntColors.onHunter : HuntColors.text)),
        ),
      );
}

class _StatusPill extends StatelessWidget {
  final String text;
  final Color color;
  const _StatusPill(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
        child: Text(text.toUpperCase(),
            style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 0.8)),
      );
}

Widget _empty(IconData icon, String text) => Padding(
      padding: EdgeInsets.symmetric(vertical: 60),
      child: Column(children: [
        Icon(icon, size: 46, color: HuntColors.muted.withOpacity(0.6)),
        SizedBox(height: 10),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted)),
      ]),
    );

// ---------------------------------------------------------------- OVERVIEW

class _Overview extends StatelessWidget {
  final void Function(int) goTo;
  const _Overview({required this.goTo});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db.collection('users').limit(2000).snapshots(),
      builder: (context, us) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: paymentsRef.orderBy('createdMs', descending: true).limit(500).snapshots(),
        builder: (context, ps) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _db.collection('games').orderBy('createdAt', descending: true).limit(200).snapshots(),
          builder: (context, gs) {
            if (!us.hasData) return Center(child: CircularProgressIndicator());
            final users = us.data!.docs;
            final pays = ps.data?.docs.map((d) => d.data()).toList() ?? [];
            final games = gs.data?.docs.map((d) => d.data()).toList() ?? [];
            final now = nowMs();
            final dayStart = DateTime.now().copyWith(hour: 0, minute: 0, second: 0, millisecond: 0).millisecondsSinceEpoch;
            final monthStart = DateTime(DateTime.now().year, DateTime.now().month).millisecondsSinceEpoch;

            final total = users.length;
            final newWeek = users.where((d) => now - _ms(d.data()['createdAt']) < 7 * 86400000).length;
            final passUsers = users.where((d) => activePlan(d.data()) != Plan.free).length;
            final approved = pays.where((p) => p['status'] == 'approved').toList();
            final revenue = approved.fold<int>(0, (a, p) => a + _amount(p));
            final revMonth = approved.where((p) => _ms(p['decidedMs'] ?? p['createdMs']) >= monthStart).fold<int>(0, (a, p) => a + _amount(p));
            final pending = pays.where((p) => p['status'] == 'pending').length;
            final live = games.where((g) => g['status'] == 'running').length;
            final lobby = games.where((g) => g['status'] == 'lobby').length;
            final today = games.where((g) => _ms(g['createdAt']) >= dayStart).length;

            // Revenue for the last 7 days.
            final days = List.generate(7, (i) => DateTime.now().subtract(Duration(days: 6 - i)));
            final rev7 = [
              for (final d in days)
                approved.where((p) {
                  final t = DateTime.fromMillisecondsSinceEpoch(_ms(p['decidedMs'] ?? p['createdMs']));
                  return t.year == d.year && t.month == d.month && t.day == d.day;
                }).fold<int>(0, (a, p) => a + _amount(p))
            ];
            // New players for the last 7 days.
            final new7 = [
              for (final d in days)
                users.where((u) {
                  final t = DateTime.fromMillisecondsSinceEpoch(_ms(u.data()['createdAt']));
                  return t.year == d.year && t.month == d.month && t.day == d.day;
                }).length
            ];

            final top = [...users]..sort((a, b) => _xp(b.data()).compareTo(_xp(a.data())));
            final newest = [...users]..sort((a, b) => _ms(b.data()['createdAt']).compareTo(_ms(a.data()['createdAt'])));
            final hour = DateTime.now().hour;
            final hello = hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening');

            return ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              SeasonArt(
                season: currentSeason,
                height: 150,
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('$hello, boss 👋', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    SizedBox(height: 4),
                    Text('${currentSeason.name} season · ends in ${countdown(seasonEnd().difference(DateTime.now()))}',
                        style: TextStyle(color: Colors.white70, fontSize: 13)),
                    Spacer(),
                    Row(children: [
                      _heroNum(_rupees(revMonth), 'this month'),
                      SizedBox(width: 22),
                      _heroNum('$live', 'live now'),
                      SizedBox(width: 22),
                      _heroNum('+$newWeek', 'players this week'),
                    ]),
                  ]),
                ),
              ),
              if (pending > 0) ...[
                SizedBox(height: 12),
                GestureDetector(
                  onTap: () => goTo(2),
                  child: Container(
                    padding: EdgeInsets.all(14),
                    decoration: card(color: HuntColors.danger.withOpacity(0.1), border: HuntColors.danger.withOpacity(0.6)),
                    child: Row(children: [
                      Icon(Icons.notification_important_outlined, color: HuntColors.danger),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text('$pending payment${pending == 1 ? '' : 's'} waiting for you',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      Text('Review', style: TextStyle(color: HuntColors.danger, fontWeight: FontWeight.w900)),
                      Icon(Icons.chevron_right, color: HuntColors.danger),
                    ]),
                  ),
                ),
              ],
              _section('At a glance'),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.25,
                children: [
                  _Stat(Icons.people_alt_outlined, 'Players', '$total', sub: '+$newWeek in 7 days', onTap: () => goTo(3)),
                  _Stat(Icons.workspace_premium_outlined, 'Pass holders', '$passUsers',
                      sub: total == 0 ? '' : '${(passUsers * 100 / total).toStringAsFixed(0)}% of players',
                      color: Color(0xFFF0B429)),
                  _Stat(Icons.currency_rupee, 'Total revenue', _rupees(revenue),
                      sub: '${approved.length} approved payments', color: Color(0xFF3DD68C)),
                  _Stat(Icons.hourglass_top, 'Pending', '$pending',
                      sub: 'Payments to check', color: pending > 0 ? HuntColors.danger : HuntColors.muted, onTap: () => goTo(2)),
                  _Stat(Icons.sensors, 'Live games', '$live', sub: '$lobby waiting in lobby', color: Color(0xFFFF6A3D), onTap: () => goTo(4)),
                  _Stat(Icons.today_outlined, 'Games today', '$today', sub: '${games.length} recent games', color: Color(0xFF8E6CF0)),
                ],
              ),
              _section('Revenue · last 7 days', trailing: Text(_rupees(rev7.fold<int>(0, (a, b) => a + b)), style: TextStyle(fontWeight: FontWeight.w900))),
              _Bars(values: rev7, days: days, color: Color(0xFF3DD68C), money: true),
              _section('New players · last 7 days', trailing: Text('+${new7.fold<int>(0, (a, b) => a + b)}', style: TextStyle(fontWeight: FontWeight.w900))),
              _Bars(values: new7, days: days, color: HuntColors.hunter),
              _section('Pass vs Free'),
              _SplitBar(pass: passUsers, total: total),
              _section('Top players', trailing: TextButton(onPressed: () => goTo(3), child: Text('All players'))),
              Container(
                decoration: card(),
                child: Column(children: [
                  for (var i = 0; i < min(5, top.length); i++)
                    _UserRow(top[i].id, top[i].data(), rank: i + 1, showXp: true),
                ]),
              ),
              _section('Newest players'),
              Container(
                decoration: card(),
                child: Column(children: [
                  for (var i = 0; i < min(5, newest.length); i++) _UserRow(newest[i].id, newest[i].data()),
                ]),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _heroNum(String v, String l) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        Text(l, style: TextStyle(color: Colors.white70, fontSize: 11)),
      ]);
}

class _Bars extends StatelessWidget {
  final List<int> values;
  final List<DateTime> days;
  final Color color;
  final bool money;
  const _Bars({required this.values, required this.days, required this.color, this.money = false});

  @override
  Widget build(BuildContext context) {
    final top = values.fold<int>(1, max);
    const names = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Container(
      height: 170,
      padding: EdgeInsets.fromLTRB(12, 16, 12, 10),
      decoration: card(),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (values[i] > 0)
                FittedBox(
                  child: Text(money ? _rupees(values[i]) : '${values[i]}',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: HuntColors.muted)),
                ),
              SizedBox(height: 4),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: values[i] / top),
                duration: Duration(milliseconds: 500 + 60 * i),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => Container(
                  margin: EdgeInsets.symmetric(horizontal: 5),
                  height: max(4.0, 100 * v),
                  decoration: BoxDecoration(
                    color: i == values.length - 1 ? color : color.withOpacity(values[i] > 0 ? 0.55 : 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
              SizedBox(height: 6),
              Text(i == values.length - 1 ? 'Today' : names[days[i].weekday - 1],
                  style: TextStyle(fontSize: 11, color: HuntColors.muted, fontWeight: FontWeight.w700)),
            ]),
          ),
      ]),
    );
  }
}

class _SplitBar extends StatelessWidget {
  final int pass, total;
  const _SplitBar({required this.pass, required this.total});
  @override
  Widget build(BuildContext context) {
    final f = total == 0 ? 0.0 : pass / total;
    return Container(
      padding: EdgeInsets.all(14),
      decoration: card(),
      child: Column(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 14,
            child: Row(children: [
              Expanded(flex: max(1, (f * 1000).round()), child: Container(color: Color(0xFFF0B429))),
              Expanded(flex: max(1, ((1 - f) * 1000).round()), child: Container(color: HuntColors.raised)),
            ]),
          ),
        ),
        SizedBox(height: 10),
        Row(children: [
          _dot(Color(0xFFF0B429)),
          Text(' Pass $pass', style: TextStyle(fontWeight: FontWeight.w800)),
          Spacer(),
          _dot(HuntColors.raised),
          Text(' Free ${total - pass}', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
      ]),
    );
  }

  Widget _dot(Color c) => Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
}

class _UserRow extends StatelessWidget {
  final String uid;
  final Map<String, dynamic> u;
  final int? rank;
  final bool showXp;
  const _UserRow(this.uid, this.u, {this.rank, this.showXp = false});

  @override
  Widget build(BuildContext context) {
    final plan = activePlan(u);
    final banned = u['banned'] == true;
    final hx = ((u['hunterXp'] ?? 0) as num).toInt(), dx = ((u['hiderXp'] ?? 0) as num).toInt();
    return InkWell(
      onTap: () => openPlayer(context, uid, u),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          if (rank != null)
            SizedBox(
              width: 26,
              child: Text('$rank',
                  style: TextStyle(fontWeight: FontWeight.w900, color: rank! <= 3 ? Color(0xFFF0B429) : HuntColors.muted)),
            ),
          Avatar(_initials(u), color: HuntColors.text, bg: HuntColors.raised, photo: u['photo'] as String?, size: 40),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text('${u['name'] ?? 'Player'}',
                      overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800)),
                ),
                if (plan != Plan.free) ...[SizedBox(width: 6), PlanBadge(plan.name)],
                if (banned) ...[SizedBox(width: 6), _StatusPill('banned', HuntColors.danger)],
              ]),
              Text(
                  [
                    if (u['username'] != null) '@${u['username']}',
                    'Lv ${levelForXp(hx)}/${levelForXp(dx)}',
                    '${u['games'] ?? 0} games',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
          ),
          if (showXp)
            Text('${_xp(u)} XP', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13))
          else
            Text(_ago(_ms(u['createdAt'])), style: TextStyle(color: HuntColors.muted, fontSize: 12)),
        ]),
      ),
    );
  }
}

Future<void> openPlayer(BuildContext context, String uid, Map<String, dynamic> u) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('${u['name'] ?? 'Player'}')),
          body: _PlayerActions(uid: uid),
        ),
      ),
    );

// ---------------------------------------------------------------- PAYMENTS

class _Payments extends StatefulWidget {
  const _Payments();
  @override
  State<_Payments> createState() => _PaymentsState();
}

class _PaymentsState extends State<_Payments> {
  String filter = 'pending';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: paymentsRef.orderBy('createdMs', descending: true).limit(300).snapshots(),
      builder: (context, snap) {
        final all = snap.data?.docs ?? [];
        int count(String s) => all.where((d) => (d.data()['status'] ?? 'pending') == s).length;
        final shown = filter == 'all' ? all : all.where((d) => (d.data()['status'] ?? 'pending') == filter).toList();
        final earned = all.where((d) => d.data()['status'] == 'approved').fold<int>(0, (a, d) => a + _amount(d.data()));
        return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          Row(children: [
            Expanded(child: _Stat(Icons.currency_rupee, 'Earned', _rupees(earned), color: Color(0xFF3DD68C))),
            SizedBox(width: 10),
            Expanded(
                child: _Stat(Icons.hourglass_top, 'Waiting', '${count('pending')}',
                    color: count('pending') > 0 ? HuntColors.danger : HuntColors.muted)),
          ]),
          SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _Chip('Pending ${count('pending')}', filter == 'pending', () => setState(() => filter = 'pending')),
              _Chip('Approved ${count('approved')}', filter == 'approved', () => setState(() => filter = 'approved')),
              _Chip('Rejected ${count('rejected')}', filter == 'rejected', () => setState(() => filter = 'rejected')),
              _Chip('All ${all.length}', filter == 'all', () => setState(() => filter = 'all')),
            ]),
          ),
          SizedBox(height: 12),
          if (shown.isEmpty)
            _empty(filter == 'pending' ? Icons.task_alt : Icons.receipt_long_outlined,
                filter == 'pending' ? 'All caught up. No payments waiting.' : 'Nothing here yet'),
          for (final d in shown) _PaymentTile(d.reference, d.data()),
        ]);
      },
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final DocumentReference<Map<String, dynamic>> ref;
  final Map<String, dynamic> p;
  const _PaymentTile(this.ref, this.p);

  Future<void> approve(BuildContext context) async {
    final ok = await confirm(context, 'Approve ₹${p['amount']}?',
        'Only approve if ₹${p['amount']} with UTR ${p['utr']} reached your UPI app. ${p['name']} gets the Pass right away.');
    if (!ok) return;
    if (p['until'] != null) {
      await userRef(p['uid']).set({
        'plan': 'vip',
        'planUntil': p['until'],
        if (p['passId'] != null) 'pass_${p['passId']}': true,
      }, SetOptions(merge: true));
    } else {
      await grantPlan(p['uid'], p['plan'] ?? 'vip', (p['period'] ?? 'month') == 'year' ? 365 : 30);
    }
    await ref.update({'status': 'approved', 'decidedMs': nowMs()});
    HapticFeedback.heavyImpact();
    if (context.mounted) toast(context, 'Pass activated for ${p['name']}');
  }

  Future<void> reject(BuildContext context) async {
    final ok = await confirm(context, 'Reject this payment?', '${p['name']} will not get the Pass.');
    if (!ok) return;
    await ref.update({'status': 'rejected', 'decidedMs': nowMs()});
  }

  @override
  Widget build(BuildContext context) {
    final status = (p['status'] ?? 'pending') as String;
    final pending = status == 'pending';
    final color = status == 'approved' ? Color(0xFF3DD68C) : (status == 'rejected' ? HuntColors.danger : Color(0xFFF0B429));
    final name = '${p['name'] ?? 'Player'}';
    return Container(
      margin: EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.all(14),
      decoration: card(border: pending ? Color(0xFFF0B429).withOpacity(0.7) : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(name.isEmpty ? '?' : name[0].toUpperCase(), color: HuntColors.text, bg: HuntColors.raised, size: 42),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              Text('${p['email'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('₹${p['amount']}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
            _StatusPill(status, color),
          ]),
        ]),
        SizedBox(height: 10),
        Container(
          padding: EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Text('UTR ', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            Expanded(child: SelectableText('${p['utr']}', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1))),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.copy, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: '${p['utr']}'));
                toast(context, 'UTR copied');
              },
            ),
          ]),
        ),
        SizedBox(height: 6),
        Text(
            [
              if (p['passId'] != null) 'Pass ${p['passId']}' else '${(p['plan'] ?? '').toString().toUpperCase()} ${p['period'] ?? ''}',
              'sent ${_ago(_ms(p['createdMs']))}',
              if (!pending && p['decidedMs'] != null) '$status ${_ago(_ms(p['decidedMs']))}',
            ].join(' · '),
            style: TextStyle(color: HuntColors.muted, fontSize: 12)),
        if (pending) ...[
          SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => reject(context), child: Text('Reject'))),
            SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Color(0xFF3DD68C), foregroundColor: Color(0xFF062414)),
                onPressed: () => approve(context),
                icon: Icon(Icons.check),
                label: Text('Approve'),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}

// ---------------------------------------------------------------- PLAYERS

class _Players extends StatefulWidget {
  const _Players();
  @override
  State<_Players> createState() => _PlayersState();
}

class _PlayersState extends State<_Players> {
  final search = TextEditingController();
  String filter = 'all';
  String sort = 'new';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db.collection('users').limit(2000).snapshots(),
      builder: (context, snap) {
        final all = snap.data?.docs ?? [];
        final q = search.text.trim().toLowerCase();
        var list = all.where((d) {
          final u = d.data();
          if (filter == 'pass' && activePlan(u) == Plan.free) return false;
          if (filter == 'free' && activePlan(u) != Plan.free) return false;
          if (filter == 'banned' && u['banned'] != true) return false;
          if (q.isEmpty) return true;
          return '${u['name'] ?? ''} ${u['username'] ?? ''} ${u['email'] ?? ''} ${u['friendCode'] ?? ''}'
              .toLowerCase()
              .contains(q);
        }).toList();
        list.sort((a, b) {
          final x = a.data(), y = b.data();
          if (sort == 'xp') return _xp(y).compareTo(_xp(x));
          if (sort == 'games') return ((y['games'] ?? 0) as num).compareTo((x['games'] ?? 0) as num);
          return _ms(y['createdAt']).compareTo(_ms(x['createdAt']));
        });
        return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search name, @username or friend code',
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(icon: Icon(Icons.close), onPressed: () => setState(() => search.clear())),
            ),
          ),
          SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _Chip('All', filter == 'all', () => setState(() => filter = 'all')),
              _Chip('Pass', filter == 'pass', () => setState(() => filter = 'pass')),
              _Chip('Free', filter == 'free', () => setState(() => filter = 'free')),
              _Chip('Banned', filter == 'banned', () => setState(() => filter = 'banned')),
            ]),
          ),
          SizedBox(height: 10),
          Row(children: [
            Text('${list.length} player${list.length == 1 ? '' : 's'}', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
            Spacer(),
            PopupMenuButton<String>(
              initialValue: sort,
              onSelected: (v) => setState(() => sort = v),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'new', child: Text('Newest first')),
                PopupMenuItem(value: 'xp', child: Text('Most XP')),
                PopupMenuItem(value: 'games', child: Text('Most games')),
              ],
              child: Row(children: [
                Icon(Icons.sort, size: 18, color: HuntColors.muted),
                SizedBox(width: 4),
                Text({'new': 'Newest', 'xp': 'Most XP', 'games': 'Most games'}[sort]!,
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ]),
            ),
          ]),
          SizedBox(height: 8),
          if (list.isEmpty) _empty(Icons.person_search_outlined, 'No players found'),
          if (list.isNotEmpty)
            Container(
              decoration: card(),
              child: Column(children: [
                for (var i = 0; i < list.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: HuntColors.line, indent: 64),
                  _UserRow(list[i].id, list[i].data(), showXp: sort == 'xp'),
                ],
              ]),
            ),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------- GAMES

class _Games extends StatefulWidget {
  const _Games();
  @override
  State<_Games> createState() => _GamesState();
}

class _GamesState extends State<_Games> {
  String filter = 'running';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db.collection('games').orderBy('createdAt', descending: true).limit(150).snapshots(),
      builder: (context, snap) {
        final all = snap.data?.docs ?? [];
        int count(String s) => all.where((d) => (d.data()['status'] ?? 'lobby') == s).length;
        final shown = filter == 'all' ? all : all.where((d) => (d.data()['status'] ?? 'lobby') == filter).toList();
        return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _Chip('Live ${count('running')}', filter == 'running', () => setState(() => filter = 'running')),
              _Chip('Lobby ${count('lobby')}', filter == 'lobby', () => setState(() => filter = 'lobby')),
              _Chip('Finished ${count('finished')}', filter == 'finished', () => setState(() => filter = 'finished')),
              _Chip('All', filter == 'all', () => setState(() => filter = 'all')),
            ]),
          ),
          SizedBox(height: 12),
          if (shown.isEmpty) _empty(Icons.map_outlined, filter == 'running' ? 'No games running right now' : 'No games here'),
          for (final d in shown) _GameTile(d.id, d.data()),
        ]);
      },
    );
  }
}

Color _statusColor(String s) =>
    s == 'running' ? Color(0xFF3DD68C) : (s == 'lobby' ? Color(0xFFF0B429) : HuntColors.muted);
String _statusText(String s) => s == 'running' ? 'live' : s;

class _GameTile extends StatelessWidget {
  final String code;
  final Map<String, dynamic> g;
  const _GameTile(this.code, this.g);

  @override
  Widget build(BuildContext context) {
    final mode = modeById(g['mode'] as String?);
    final status = (g['status'] ?? 'lobby') as String;
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _GameDetail(code: code))),
      child: Container(
        margin: EdgeInsets.only(bottom: 10),
        decoration: card(),
        clipBehavior: Clip.antiAlias,
        child: Row(children: [
          SizedBox(width: 96, height: 84, child: Image.asset('assets/modes/${mode.id}.jpg', fit: BoxFit.cover)),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(code, style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
                SizedBox(width: 8),
                _StatusPill(_statusText(status), _statusColor(status)),
              ]),
              SizedBox(height: 2),
              Text(
                  [
                    if ((g['roomName'] ?? '').toString().isNotEmpty) g['roomName'],
                    mode.name,
                    '${g['durationMin'] ?? '?'} min',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              Text('Created ${_ago(_ms(g['createdAt']))}', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
          ),
          Icon(Icons.chevron_right, color: HuntColors.muted),
          SizedBox(width: 6),
        ]),
      ),
    );
  }
}

class _GameDetail extends StatelessWidget {
  final String code;
  const _GameDetail({required this.code});

  Future<void> end(BuildContext context) async {
    final ok = await confirm(context, 'End game $code?', 'The game stops for everyone and location sharing ends.');
    if (!ok) return;
    await gameRef(code).update({'status': 'finished', 'endedAt': nowMs(), 'endReason': 'Ended by the HUNT team'});
    if (context.mounted) toast(context, 'Game ended');
  }

  Future<void> delete(BuildContext context) async {
    final ok = await confirm(context, 'Delete game $code?', 'This removes the game for good. It cannot be undone.');
    if (!ok) return;
    final ps = await playersRef(code).get();
    for (final d in ps.docs) {
      await d.reference.delete().catchError((_) {});
    }
    await gameRef(code).delete();
    if (context.mounted) {
      Navigator.pop(context);
      toast(context, 'Game deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Game $code')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: gameRef(code).snapshots(),
        builder: (context, gs) {
          final g = gs.data?.data();
          if (g == null) return Center(child: gs.hasData ? Text('Game not found') : CircularProgressIndicator());
          final mode = modeById(g['mode'] as String?);
          final status = (g['status'] ?? 'lobby') as String;
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: playersRef(code).snapshots(),
            builder: (context, ps) {
              final players = (ps.data?.docs ?? []).map((d) => Player(d.data())).toList();
              final hunters = players.where((p) => p.isHunter).length;
              final caught = players.where((p) => !p.isHunter && p.caught).length;
              return ListView(padding: EdgeInsets.all(16), children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(children: [
                    Image.asset('assets/modes/${mode.id}.jpg', height: 150, width: double.infinity, fit: BoxFit.cover),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [Colors.black.withOpacity(0.85), Colors.transparent]),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      bottom: 14,
                      right: 16,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(code,
                                style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 4)),
                            Text('${mode.name} · ${g['durationMin'] ?? '?'} min',
                                style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                        _StatusPill(_statusText(status), _statusColor(status)),
                      ]),
                    ),
                  ]),
                ),
                SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _Stat(Icons.people_alt_outlined, 'Players', '${players.length}')),
                  SizedBox(width: 10),
                  Expanded(child: _Stat(Icons.gps_fixed, 'Hunters', '$hunters', color: HuntColors.danger)),
                  SizedBox(width: 10),
                  Expanded(child: _Stat(Icons.back_hand_outlined, 'Caught', '$caught', color: Color(0xFFF0B429))),
                ]),
                if (g['sos'] is Map) ...[
                  SizedBox(height: 12),
                  Container(
                    padding: EdgeInsets.all(14),
                    decoration: card(color: HuntColors.danger.withOpacity(0.1), border: HuntColors.danger),
                    child: Row(children: [
                      Icon(Icons.sos, color: HuntColors.danger),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text('SOS by ${(g['sos'] as Map)['name'] ?? 'a player'} · ${_ago(_ms((g['sos'] as Map)['ms']))}',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ]),
                  ),
                ],
                _section('Players'),
                Container(
                  decoration: card(),
                  child: Column(children: [
                    if (players.isEmpty) Padding(padding: EdgeInsets.all(16), child: Text('No players', style: TextStyle(color: HuntColors.muted))),
                    for (final p in players)
                      ListTile(
                        leading: Avatar(p.initials, color: HuntColors.text, bg: HuntColors.raised, photo: p.photo),
                        title: Row(children: [
                          Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis)),
                          if (p.uid == g['hostId']) ...[SizedBox(width: 6), _StatusPill('host', HuntColors.hunter)],
                        ]),
                        subtitle: Text(
                            [p.isHunter ? 'Hunter' : 'Hider', if (p.caught) (p.d['left'] == true ? 'left' : 'caught')].join(' · '),
                            style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                        trailing: Icon(Icons.chevron_right),
                        onTap: () async {
                          final u = (await userRef(p.uid).get()).data() ?? {};
                          if (context.mounted) openPlayer(context, p.uid, u);
                        },
                      ),
                  ]),
                ),
                SizedBox(height: 20),
                if (status != 'finished')
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: HuntColors.danger, foregroundColor: Colors.white),
                    onPressed: () => end(context),
                    icon: Icon(Icons.stop_circle_outlined),
                    label: Text('End this game now'),
                  ),
                SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: HuntColors.danger),
                  onPressed: () => delete(context),
                  icon: Icon(Icons.delete_outline),
                  label: Text('Delete game'),
                ),
              ]);
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- BROADCAST

class _Broadcast extends StatefulWidget {
  const _Broadcast();
  @override
  State<_Broadcast> createState() => _BroadcastState();
}

class _BroadcastState extends State<_Broadcast> {
  final text = TextEditingController();
  final maint = TextEditingController();
  String kind = 'info';
  bool loaded = false;

  static const kinds = [('info', 'Update', Icons.campaign_outlined), ('event', 'Event', Icons.celebration_outlined), ('warn', 'Warning', Icons.warning_amber_rounded)];

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: appConfigRef.snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data() ?? {};
        final ann = d['announce'] is Map ? Map<String, dynamic>.from(d['announce'] as Map) : null;
        final live = ann != null && (ann['text'] ?? '').toString().isNotEmpty;
        if (!loaded && snap.hasData) {
          loaded = true;
          maint.text = (d['maintenanceText'] ?? '') as String;
        }
        Widget toggle(IconData ic, String t, String sub, String key, {Color? color}) => Container(
              margin: EdgeInsets.only(bottom: 10),
              decoration: card(border: d[key] == true ? (color ?? HuntColors.hunter) : null),
              child: SwitchListTile(
                secondary: Icon(ic, color: d[key] == true ? (color ?? HuntColors.hunter) : HuntColors.muted),
                title: Text(t, style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(sub, style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                value: d[key] == true,
                onChanged: (v) => appConfigRef.set({key: v}, SetOptions(merge: true)),
              ),
            );
        return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          _section('Announcement on everyone\'s Home'),
          if (live) ...[
            AnnouncementCard(data: ann, preview: true),
            SizedBox(height: 8),
            Row(children: [
              Text('Live · sent ${_ago(_ms(ann['ms']))}', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
              Spacer(),
              TextButton.icon(
                onPressed: () => appConfigRef.set({'announce': FieldValue.delete()}, SetOptions(merge: true)),
                icon: Icon(Icons.close, size: 18, color: HuntColors.danger),
                label: Text('Take down', style: TextStyle(color: HuntColors.danger)),
              ),
            ]),
            SizedBox(height: 8),
          ],
          Row(children: [
            for (final k in kinds)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: k == kinds.last ? 0 : 8),
                  child: GestureDetector(
                    onTap: () => setState(() => kind = k.$1),
                    child: AnimatedContainer(
                      duration: Duration(milliseconds: 150),
                      padding: EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: kind == k.$1 ? annColor(k.$1).withOpacity(0.15) : HuntColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kind == k.$1 ? annColor(k.$1) : HuntColors.line),
                      ),
                      child: Column(children: [
                        Icon(k.$3, color: annColor(k.$1)),
                        SizedBox(height: 4),
                        Text(k.$2, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
          SizedBox(height: 10),
          TextField(
            controller: text,
            maxLength: 160,
            maxLines: 3,
            minLines: 2,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: 'e.g. Diwali Pass is live! New festival icons and emotes 🎆'),
          ),
          if (text.text.trim().isNotEmpty) ...[
            Text('Preview', style: TextStyle(color: HuntColors.muted, fontSize: 12, fontWeight: FontWeight.w700)),
            SizedBox(height: 6),
            AnnouncementCard(data: {'text': text.text.trim(), 'kind': kind}, preview: true),
            SizedBox(height: 10),
          ],
          ElevatedButton.icon(
            onPressed: text.text.trim().isEmpty
                ? null
                : () async {
                    final ok = await confirm(context, 'Send to everyone?', 'Every player sees this on their Home screen.');
                    if (!ok) return;
                    await appConfigRef.set({
                      'announce': {'text': text.text.trim(), 'kind': kind, 'ms': nowMs()}
                    }, SetOptions(merge: true));
                    text.clear();
                    if (context.mounted) {
                      setState(() {});
                      toast(context, 'Announcement is live');
                    }
                  },
            icon: Icon(Icons.send),
            label: Text('Send to everyone'),
          ),
          _section('Switches'),
          toggle(Icons.construction, 'Maintenance mode', 'Players see a "back soon" screen. You can still use the app.',
              'maintenance', color: HuntColors.danger),
          if (d['maintenance'] == true)
            Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: maint,
                decoration: InputDecoration(
                  labelText: 'Message for players',
                  hintText: 'We are adding new stuff. Back in 30 minutes!',
                  suffixIcon: IconButton(
                    icon: Icon(Icons.check),
                    onPressed: () {
                      appConfigRef.set({'maintenanceText': maint.text.trim()}, SetOptions(merge: true));
                      toast(context, 'Saved');
                    },
                  ),
                ),
              ),
            ),
          toggle(Icons.settings_voice_outlined, 'Turn off team radio', 'Stops the walkie-talkie for everyone (saves Agora minutes)',
              'radioOff', color: HuntColors.danger),
          toggle(Icons.shopping_bag_outlined, 'Pause Pass sales', 'The Pass screen shows "back soon" instead of Pay',
              'salesPaused', color: HuntColors.danger),
        ]);
      },
    );
  }
}

Color annColor(String? kind) =>
    kind == 'warn' ? HuntColors.danger : (kind == 'event' ? Color(0xFFF0B429) : HuntColors.hunter);

/// The announcement card players see on Home (also the admin preview).
class AnnouncementCard extends StatelessWidget {
  final Map<String, dynamic>? data;
  final bool preview;
  final VoidCallback? onClose;
  const AnnouncementCard({super.key, required this.data, this.preview = false, this.onClose});

  @override
  Widget build(BuildContext context) {
    final d = data ?? {};
    final kind = d['kind'] as String?;
    final c = annColor(kind);
    final icon = kind == 'warn' ? Icons.warning_amber_rounded : (kind == 'event' ? Icons.celebration_outlined : Icons.campaign_outlined);
    return Container(
      padding: EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.withOpacity(0.7)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: c),
        SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(kind == 'warn' ? 'HEADS UP' : (kind == 'event' ? 'EVENT' : 'FROM THE HUNT TEAM'),
                style: TextStyle(color: c, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w900)),
            SizedBox(height: 2),
            Text('${d['text'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w700, height: 1.3)),
          ]),
        ),
        if (onClose != null || preview)
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 18, color: HuntColors.muted),
            onPressed: onClose,
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- SETTINGS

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
  bool saving = false;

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
    setState(() => saving = true);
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
    if (!mounted) return;
    setState(() => saving = false);
    HapticFeedback.mediumImpact();
    toast(context, 'Saved for everyone');
  }

  Widget group(IconData icon, String title, String sub, List<Widget> children) => Container(
        margin: EdgeInsets.only(bottom: 14),
        padding: EdgeInsets.all(16),
        decoration: card(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: HuntColors.hunter.withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 20, color: HuntColors.hunter),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                Text(sub, style: TextStyle(color: HuntColors.muted, fontSize: 12)),
              ]),
            ),
          ]),
          SizedBox(height: 14),
          ...children,
        ]),
      );

  Widget field(String k, String label, {bool number = false, IconData? icon, String? prefix}) => Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c[k],
          onChanged: (_) => setState(() {}),
          keyboardType: number ? TextInputType.number : TextInputType.text,
          decoration: InputDecoration(labelText: label, prefixIcon: icon == null ? null : Icon(icon), prefixText: prefix),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!loaded) return Center(child: CircularProgressIndicator());
    final radioOk = c['agoraAppId']!.text.trim().length >= 20;
    return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
      group(Icons.account_balance_wallet_outlined, 'Payments', 'Pass payments go straight to this UPI ID', [
        field('upiId', 'UPI ID', icon: Icons.alternate_email),
        field('upiName', 'Name shown in UPI apps', icon: Icons.badge_outlined),
        field('supportPhone', 'WhatsApp support number', number: true, icon: Icons.support_agent),
      ]),
      group(Icons.sell_outlined, 'Pricing', 'Price of one festival season Pass', [
        field('pass', 'HUNT Pass price', number: true, prefix: '₹ '),
      ]),
      group(Icons.settings_voice_outlined, 'Team radio', 'Agora App ID (project in Testing mode, no certificate)', [
        field('agoraAppId', 'Agora App ID', icon: Icons.key_outlined),
        Row(children: [
          Icon(radioOk ? Icons.check_circle : Icons.error_outline, size: 18, color: radioOk ? Color(0xFF3DD68C) : HuntColors.danger),
          SizedBox(width: 6),
          Text(radioOk ? 'App ID added' : 'Not set up yet. The radio stays off.',
              style: TextStyle(color: radioOk ? Color(0xFF3DD68C) : HuntColors.danger, fontWeight: FontWeight.w700, fontSize: 12.5)),
        ]),
      ]),
      SizedBox(
        height: 54,
        child: ElevatedButton.icon(
          onPressed: saving ? null : save,
          icon: Icon(Icons.save_outlined),
          label: Text(saving ? 'Saving...' : 'Save settings'),
        ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- PLAYER ACTIONS / GOD MODE

/// Everything the admin can do to one player (or, for myUid, to himself).
class _PlayerActions extends StatelessWidget {
  final String uid;
  const _PlayerActions({required this.uid});

  bool get me => uid == myUid;

  Future<void> setLevel(BuildContext context, String field, String label) async {
    final v = await askText(context, 'Set $label level', '1 - 100', keyboard: TextInputType.number);
    final lv = int.tryParse(v ?? '');
    if (lv == null || lv < 1) return;
    await userRef(uid).set({field: xpForLevel(lv.clamp(1, 100))}, SetOptions(merge: true));
    if (context.mounted) toast(context, '$label level set to ${lv.clamp(1, 100)}');
  }

  Future<void> setNum(BuildContext context, String field, String label) async {
    final v = await askText(context, 'Set $label', 'any number', keyboard: TextInputType.number);
    final n = int.tryParse(v ?? '');
    if (n == null || n < 0) return;
    await userRef(uid).set({field: n}, SetOptions(merge: true));
    if (context.mounted) toast(context, '$label set to $n');
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: userRef(uid).snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) return Center(child: CircularProgressIndicator());
        final u = snap.data!.data() ?? {};
        final hx = ((u['hunterXp'] ?? 0) as num).toInt();
        final dx = ((u['hiderXp'] ?? 0) as num).toInt();
        final plan = activePlan(u);
        final until = ((u['planUntil'] ?? 0) as num).toInt();
        final banned = u['banned'] == true;
        final god = u['godMode'] == true;
        final name = '${u['name'] ?? 'Player'}';

        Widget act(IconData ic, String t, String sub, VoidCallback onTap, {Color? color}) {
          final c = color ?? HuntColors.text;
          return InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(11)),
                  child: Icon(ic, size: 20, color: c),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: color == HuntColors.danger ? HuntColors.danger : null)),
                    Text(sub, style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                  ]),
                ),
                Icon(Icons.chevron_right, color: HuntColors.muted, size: 20),
              ]),
            ),
          );
        }

        Widget group(List<Widget> items) => Container(
              decoration: card(),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: HuntColors.line, indent: 64),
                  items[i],
                ],
              ]),
            );

        return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          // Header
          Container(
            padding: EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: me ? [Color(0xFF3A0A14), Color(0xFF12060A)] : [Color(0xFF0E2A3C), Color(0xFF0B0F16)],
              ),
              border: Border.all(color: (me ? HuntColors.danger : HuntColors.hunter).withOpacity(0.6)),
            ),
            child: Row(children: [
              Avatar(_initials(u), color: Colors.white, bg: Colors.white12, photo: u['photo'] as String?, size: 64),
              SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (me) ...[Icon(Icons.bolt, color: Color(0xFFF0B429), size: 20), SizedBox(width: 2)],
                    Flexible(
                      child: Text(me ? 'GOD MODE' : name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: me ? 2 : 0)),
                    ),
                  ]),
                  if (u['username'] != null)
                    Text('@${u['username']}', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    _StatusPill(plan == Plan.free ? 'free' : 'pass', plan == Plan.free ? Colors.white70 : Color(0xFFF0B429)),
                    if (banned) _StatusPill('banned', HuntColors.danger),
                    if (god) _StatusPill('god mode', Color(0xFFF0B429)),
                  ]),
                ]),
              ),
            ]),
          ),
          SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.15,
            children: [
              _mini('Hunter', 'Lv ${levelForXp(hx)}'),
              _mini('Hider', 'Lv ${levelForXp(dx)}'),
              _mini('Games', '${u['games'] ?? 0}'),
              _mini('Wins', '${u['wins'] ?? 0}'),
              _mini('Tags', '${u['catches'] ?? 0}'),
              _mini('Drops', '${u['drops'] ?? 0}'),
            ],
          ),
          SizedBox(height: 8),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: card(),
            child: Row(children: [
              Expanded(
                child: Text(
                    [
                      'Joined ${_ago(_ms(u['createdAt']))}',
                      if (plan != Plan.free) 'Pass until ${until > nowMs() + 3650 * 86400000 ? 'forever' : _ago(until).replaceAll(' ago', '')}',
                    ].join(' · '),
                    style: TextStyle(color: HuntColors.muted, fontSize: 12)),
              ),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: uid));
                  toast(context, 'User ID copied');
                },
                child: Row(children: [
                  Icon(Icons.copy, size: 14, color: HuntColors.muted),
                  SizedBox(width: 4),
                  Text('ID', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w800, fontSize: 12)),
                ]),
              ),
            ]),
          ),
          _section('HUNT Pass'),
          group([
            act(Icons.celebration_outlined, 'Give ${currentSeason.name} Pass', 'Until this season ends', () async {
              await grantSeasonPass(uid);
              if (context.mounted) toast(context, '${me ? 'You have' : '$name has'} the ${currentSeason.name} Pass');
            }, color: Color(0xFFF0B429)),
            act(Icons.all_inclusive, 'Give Pass forever', 'Never expires', () async {
              await grantPlan(uid, 'vip', 36500);
              if (context.mounted) toast(context, '${me ? 'You have' : '$name has'} the Pass forever');
            }, color: Color(0xFFF0B429)),
            if (plan != Plan.free)
              act(Icons.money_off, 'Remove Pass', 'Back to Free', () async {
                if (!await confirm(context, 'Remove the Pass?', '$name goes back to Free.')) return;
                await grantPlan(uid, 'free', 0);
                if (context.mounted) toast(context, 'Pass removed');
              }, color: HuntColors.danger),
          ]),
          _section('Levels and stats'),
          group([
            act(Icons.gps_fixed, 'Hunter level', 'Now Lv ${levelForXp(hx)} · jump to 1 - 100', () => setLevel(context, 'hunterXp', 'Hunter')),
            act(Icons.visibility_off_outlined, 'Hider level', 'Now Lv ${levelForXp(dx)} · jump to 1 - 100', () => setLevel(context, 'hiderXp', 'Hider')),
            act(Icons.sports_esports_outlined, 'Games played', 'Now ${u['games'] ?? 0}', () => setNum(context, 'games', 'Games played')),
            act(Icons.emoji_events_outlined, 'Wins', 'Now ${u['wins'] ?? 0}', () => setNum(context, 'wins', 'Wins')),
            act(Icons.track_changes, 'Tags', 'Now ${u['catches'] ?? 0}', () => setNum(context, 'catches', 'Tags')),
            act(Icons.shield_outlined, 'Escapes', 'Now ${u['survived'] ?? 0}', () => setNum(context, 'survived', 'Escapes')),
            act(Icons.redeem_rounded, 'Daily Drop', 'Give a fresh crate today', () async {
              await userRef(uid).set({'lastDropDay': -1}, SetOptions(merge: true));
              if (context.mounted) toast(context, 'A new Daily Drop is ready');
            }),
          ]),
          _section('Achievements'),
          group([
            act(Icons.emoji_events_outlined, 'Unlock all achievements', 'Every achievement at its top level',
                () async {
              await userRef(uid).set({'forceAch': true}, SetOptions(merge: true));
              if (context.mounted) toast(context, 'All ${achievements.length} achievements unlocked');
            }, color: Color(0xFFF0B429)),
            act(Icons.lock_reset, 'Reset achievements', 'Back to only what was really earned', () async {
              await userRef(uid).set({'forceAch': false}, SetOptions(merge: true));
              if (context.mounted) toast(context, 'Achievements reset');
            }),
          ]),
          if (me) ...[
            _section('Super powers'),
            Container(
              decoration: card(border: god ? Color(0xFFF0B429) : null),
              child: SwitchListTile(
                secondary: Icon(Icons.all_inclusive, color: god ? Color(0xFFF0B429) : HuntColors.muted),
                title: Text('Unlimited power-ups', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('99 Radar, Ghost, Decoy and Freeze from your next game',
                    style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                value: god,
                onChanged: (v) => userRef(uid).set({'godMode': v}, SetOptions(merge: true)),
              ),
            ),
          ],
          if (!me) ...[
            _section('Moderation'),
            group([
              act(banned ? Icons.lock_open : Icons.block, banned ? 'Unban player' : 'Ban player',
                  banned ? 'Let $name play again' : '$name can no longer open HUNT', () async {
                if (!banned && !await confirm(context, 'Ban $name?', 'They see a "You are banned" screen and cannot play.')) return;
                await userRef(uid).set({'banned': !banned}, SetOptions(merge: true));
                if (context.mounted) toast(context, banned ? '$name can play again' : '$name is banned');
              }, color: HuntColors.danger),
              act(Icons.edit_outlined, 'Change name', 'Now "$name"', () async {
                final v = await askText(context, 'New name', name);
                if (v == null || v.trim().isEmpty) return;
                await userRef(uid).set({'name': v.trim()}, SetOptions(merge: true));
              }),
            ]),
          ],
        ]);
      },
    );
  }

  Widget _mini(String l, String v) => Container(
        padding: EdgeInsets.all(10),
        decoration: card(),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          FittedBox(child: Text(v, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20))),
          Text(l, style: TextStyle(color: HuntColors.muted, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}
