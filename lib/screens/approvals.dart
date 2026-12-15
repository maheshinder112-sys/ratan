import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../live_ops.dart';
import '../plans.dart';
import '../theme.dart';
import '../widgets.dart';

/// Command Center → Approvals. Every event, sale or price change waits here
/// until the admin approves it.
class ApprovalsTab extends StatefulWidget {
  const ApprovalsTab({super.key});
  @override
  State<ApprovalsTab> createState() => _ApprovalsTabState();
}

class _ApprovalsTabState extends State<ApprovalsTab> {
  bool thinking = false;

  @override
  void initState() {
    super.initState();
    think(silent: true);
  }

  Future<void> think({bool silent = false}) async {
    setState(() => thinking = true);
    try {
      final n = await runBrain();
      if (!silent && mounted) toast(context, n == 0 ? 'No new ideas right now' : '$n new idea${n == 1 ? '' : 's'} for you');
    } catch (e) {
      if (!silent && mounted) toast(context, 'Could not plan: $e');
    }
    if (mounted) setState(() => thinking = false);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: proposalsDoc.snapshots(),
      builder: (context, snap) {
        final docs = proposalsFrom(snap.data);
        final pending = docs.where((d) => d.data['status'] == 'pending').toList();
        final done = docs.where((d) => d.data['status'] != 'pending').take(15).toList();
        return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          _LiveNow(),
          Row(children: [
            Expanded(
              flex: 3,
              child: SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: HuntColors.surface,
                    builder: (_) => const _NewRequest(),
                  ),
                  icon: Icon(Icons.add),
                  label: Text('New request'),
                ),
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: thinking ? null : () => think(),
                icon: thinking
                    ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(Icons.auto_awesome),
                label: Text('Get ideas'),
              ),
            ),
          ]),
          SizedBox(height: 18),
          Row(children: [
            Text('WAITING FOR YOU', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.2)),
            SizedBox(width: 8),
            if (pending.isNotEmpty)
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: HuntColors.danger, borderRadius: BorderRadius.circular(99)),
                child: Text('${pending.length}', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
              ),
          ]),
          SizedBox(height: 10),
          if (snap.hasError)
            Container(
              padding: EdgeInsets.all(16),
              decoration: card(border: HuntColors.danger),
              child: Text('Could not load: ${snap.error}', style: TextStyle(color: HuntColors.danger)),
            )
          else if (!snap.hasData)
            Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator()))
          else if (pending.isEmpty)
            Container(
              padding: EdgeInsets.all(22),
              decoration: card(),
              child: Column(children: [
                Icon(Icons.task_alt, size: 36, color: Color(0xFF3DD68C)),
                SizedBox(height: 8),
                Text('All clear', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                SizedBox(height: 4),
                Text('New ideas show up here. Nothing goes live until you approve it.',
                    textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted, fontSize: 12.5)),
              ]),
            ),
          for (final d in pending) _ProposalCard(key: ValueKey(d.id), p: d),
          if (done.isNotEmpty) ...[
            SizedBox(height: 18),
            Text('HISTORY', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.2)),
            SizedBox(height: 8),
            for (final d in done)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(d.data['status'] == 'approved' ? Icons.check_circle : Icons.cancel,
                    color: d.data['status'] == 'approved' ? Color(0xFF3DD68C) : HuntColors.muted),
                title: Text('${d.data['title'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(d.data['status'] == 'approved' ? 'Approved' : 'Rejected',
                    style: TextStyle(color: HuntColors.muted, fontSize: 12)),
              ),
          ],
        ]);
      },
    );
  }
}

/// What is live right now, with an "End now" button.
class _LiveNow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: appConfigRef.snapshots(),
      builder: (context, snap) {
        final cfg = snap.data?.data() ?? {};
        final e = activeEvent(cfg), s = activeSale(cfg);
        if (e == null && s == null) return SizedBox.shrink();
        Widget row(String label, String key) => Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(0xFF3DD68C), shape: BoxShape.circle)),
              SizedBox(width: 8),
              Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w800))),
              TextButton(
                onPressed: () async {
                  if (!await confirm(context, 'End it now?', 'Players stop getting it right away.')) return;
                  await appConfigRef.set({key: FieldValue.delete()}, SetOptions(merge: true));
                },
                child: Text('End now', style: TextStyle(color: HuntColors.danger)),
              ),
            ]);
        return Container(
          margin: EdgeInsets.only(bottom: 14),
          padding: EdgeInsets.fromLTRB(14, 10, 6, 6),
          decoration: card(border: Color(0xFF3DD68C)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('LIVE NOW', style: TextStyle(color: Color(0xFF3DD68C), fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.2)),
            if (e != null) row('${e['emoji'] ?? '⚡'} ${e['title']} · ${e['mult']}x XP', 'event'),
            if (s != null) row('🏷️ Pass ₹${passPrice(cfg)} (was ₹${basePassPrice(cfg)})', 'sale'),
          ]),
        );
      },
    );
  }
}

class _ProposalCard extends StatefulWidget {
  final Proposal p;
  const _ProposalCard({super.key, required this.p});
  @override
  State<_ProposalCard> createState() => _ProposalCardState();
}

class _ProposalCardState extends State<_ProposalCard> {
  late List<Map<String, dynamic>> actions =
      ((widget.p.data['actions'] ?? []) as List).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
  bool busy = false;

  Future<void> approve() async {
    final d = widget.p.data;
    final ok = await confirm(context, 'Approve "${d['title']}"?',
        actions.map((a) => '• ${describeAction(a)}').join('\n'));
    if (!ok) return;
    setState(() => busy = true);
    try {
      await applyActions(actions);
      await updateProposal(widget.p.id, {'status': 'approved', 'actions': actions, 'decidedMs': DateTime.now().millisecondsSinceEpoch});
      HapticFeedback.heavyImpact();
      if (mounted) toast(context, 'Approved and live');
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, 'Failed: $e');
      }
    }
  }

  Future<void> reject() async {
    await updateProposal(widget.p.id, {'status': 'rejected', 'decidedMs': DateTime.now().millisecondsSinceEpoch});
  }

  Future<void> edit(int i) async {
    final a = actions[i];
    if (a['t'] == 'event') {
      final pick = await showModalBottomSheet<double>(
        context: context,
        backgroundColor: HuntColors.surface,
        builder: (_) => SafeArea(
          child: Wrap(children: [
            for (final m in [1.5, 2.0, 3.0])
              ListTile(title: Text('${m == m.roundToDouble() ? m.toInt() : m}x XP'), onTap: () => Navigator.pop(context, m)),
          ]),
        ),
      );
      if (pick != null) setState(() => a['mult'] = pick == pick.roundToDouble() ? pick.toInt() : pick);
    } else if (a['t'] == 'sale' || a['t'] == 'price') {
      final v = await askText(context, 'Pass price', 'Price in ₹');
      final p = int.tryParse((v ?? '').trim());
      if (p != null && p > 0) setState(() => a['price'] = p);
    } else if (a['t'] == 'announce') {
      final v = await askText(context, 'Announcement text', a['text']?.toString() ?? '');
      if (v != null && v.trim().isNotEmpty) setState(() => a['text'] = v.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.p.data;
    final brain = d['by'] == 'brain';
    return Container(
      margin: EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(14),
      decoration: card(border: Color(0xFFF0B429)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(brain ? Icons.auto_awesome : Icons.edit_note, size: 18, color: Color(0xFFF0B429)),
          SizedBox(width: 6),
          Text(brain ? 'HUNT BRAIN IDEA' : 'YOUR REQUEST',
              style: TextStyle(color: Color(0xFFF0B429), fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 1.1)),
        ]),
        SizedBox(height: 6),
        Text('${d['title'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        if ((d['why'] ?? '').toString().isNotEmpty) ...[
          SizedBox(height: 4),
          Text('${d['why']}', style: TextStyle(color: HuntColors.muted, fontSize: 12.5)),
        ],
        SizedBox(height: 10),
        for (var i = 0; i < actions.length; i++)
          InkWell(
            onTap: busy ? null : () => edit(i),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              margin: EdgeInsets.only(bottom: 6),
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Expanded(child: Text(describeAction(actions[i]), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                if (actions[i]['t'] != 'note' && actions[i]['t'] != 'set') Icon(Icons.edit, size: 15, color: HuntColors.muted),
              ]),
            ),
          ),
        SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: OutlinedButton(onPressed: busy ? null : reject, child: Text('Reject')),
          ),
          SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: busy ? null : approve,
              icon: Icon(Icons.check),
              label: Text(busy ? 'Working...' : 'Approve'),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Anything the admin wants: XP event, price drop, new price, announcement,
/// maintenance, or a free-text to-do. It lands in the queue for one last look.
class _NewRequest extends StatefulWidget {
  const _NewRequest();
  @override
  State<_NewRequest> createState() => _NewRequestState();
}

class _NewRequestState extends State<_NewRequest> {
  String kind = 'event';
  final title = TextEditingController();
  final text = TextEditingController();
  final price = TextEditingController();
  double mult = 2;
  int hours = 24;
  int startIn = 0; // hours from now

  static const kinds = [
    ('event', '⚡ XP event'),
    ('sale', '🏷️ Price drop'),
    ('price', '💰 New price'),
    ('announce', '📣 Announcement'),
    ('maint', '🛠️ Maintenance'),
    ('note', '📝 Anything else'),
  ];

  Future<void> submit() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final start = now + startIn * 3600000;
    final end = start + hours * 3600000;
    final t = title.text.trim();
    final actions = <Map<String, dynamic>>[];
    String name;
    switch (kind) {
      case 'event':
        name = t.isEmpty ? '${mult == 1.5 ? '1.5' : mult.toInt()}x XP event' : t;
        actions.add({'t': 'event', 'title': name, 'emoji': '⚡', 'mult': mult == 1.5 ? 1.5 : mult.toInt(), 'startMs': start, 'endMs': end});
        if (text.text.trim().isNotEmpty) actions.add({'t': 'announce', 'kind': 'event', 'text': text.text.trim()});
      case 'sale':
        final sp = int.tryParse(price.text.trim());
        if (sp == null || sp <= 0) return toast(context, 'Enter the sale price');
        name = t.isEmpty ? 'Pass at ₹$sp' : t;
        actions.add({'t': 'sale', 'title': name, 'price': sp, 'startMs': start, 'endMs': end});
        if (text.text.trim().isNotEmpty) actions.add({'t': 'announce', 'kind': 'event', 'text': text.text.trim()});
      case 'price':
        final np = int.tryParse(price.text.trim());
        if (np == null || np <= 0) return toast(context, 'Enter the new price');
        name = 'Pass price → ₹$np';
        actions.add({'t': 'price', 'price': np});
      case 'announce':
        if (text.text.trim().isEmpty) return toast(context, 'Write the announcement');
        name = t.isEmpty ? 'Announcement' : t;
        actions.add({'t': 'announce', 'kind': 'info', 'text': text.text.trim()});
      case 'maint':
        name = 'Maintenance mode on';
        actions.add({'t': 'set', 'key': 'maintenance', 'value': true});
        if (text.text.trim().isNotEmpty) actions.add({'t': 'set', 'key': 'maintenanceText', 'value': text.text.trim()});
      default:
        if (text.text.trim().isEmpty) return toast(context, 'Write what you want');
        name = t.isEmpty ? 'To-do' : t;
        actions.add({'t': 'note', 'text': text.text.trim()});
    }
    await saveProposal('req_$now', {
      'title': name,
      'why': '',
      'actions': actions,
      'status': 'pending',
      'by': 'admin',
      'createdMs': now,
    });
    if (mounted) Navigator.pop(context);
  }

  Widget chips<T>(List<(T, String)> items, T value, void Function(T) on) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final it in items)
          ChoiceChip(label: Text(it.$2), selected: value == it.$1, onSelected: (_) => setState(() => on(it.$1))),
      ]);

  @override
  Widget build(BuildContext context) {
    final timed = kind == 'event' || kind == 'sale';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('New request', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
            SizedBox(height: 4),
            Text('It goes to the Approvals list. Nothing changes until you approve.',
                style: TextStyle(color: HuntColors.muted, fontSize: 12.5)),
            SizedBox(height: 14),
            chips(kinds, kind, (v) => kind = v),
            SizedBox(height: 14),
            if (kind != 'price' && kind != 'maint')
              TextField(controller: title, decoration: InputDecoration(labelText: 'Name (optional)')),
            if (kind == 'event') ...[
              SizedBox(height: 12),
              Text('Boost', style: TextStyle(fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              chips<double>([(1.5, '1.5x'), (2, '2x'), (3, '3x')], mult, (v) => mult = v),
            ],
            if (kind == 'sale' || kind == 'price') ...[
              SizedBox(height: 12),
              TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: kind == 'sale' ? 'Sale price' : 'New normal price', prefixText: '₹ '),
              ),
            ],
            if (timed) ...[
              SizedBox(height: 12),
              Text('Starts', style: TextStyle(fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              chips<int>([(0, 'Now'), (1, 'In 1 hour'), (12, 'In 12 hours'), (24, 'Tomorrow')], startIn, (v) => startIn = v),
              SizedBox(height: 12),
              Text('Runs for', style: TextStyle(fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              chips<int>([(3, '3 hours'), (24, '1 day'), (48, '2 days'), (168, '1 week')], hours, (v) => hours = v),
            ],
            SizedBox(height: 12),
            TextField(
              controller: text,
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(
                labelText: switch (kind) {
                  'announce' => 'Announcement text',
                  'maint' => 'Message for players (optional)',
                  'note' => 'What do you want?',
                  _ => 'Announcement with it (optional)',
                },
              ),
            ),
            SizedBox(height: 16),
            SizedBox(height: 52, child: ElevatedButton(onPressed: submit, child: Text('Add to Approvals'))),
          ]),
        ),
      ),
    );
  }
}
