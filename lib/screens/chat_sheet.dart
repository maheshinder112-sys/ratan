import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../theme.dart';
import 'subscription_screen.dart';

const quickMessages = ['On my way', 'Hunter near me', 'Split up', 'Go left', 'Go right', 'Hide now', 'Need help'];

/// Game chat: your team, or everyone (Pass players can send to everyone).
Future<void> openTeamChat(BuildContext context, String code, Player me) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: HuntColors.bg,
    builder: (_) => _ChatSheet(code: code, me: me),
  );
}

class _ChatSheet extends StatefulWidget {
  final String code;
  final Player me;
  const _ChatSheet({required this.code, required this.me});
  @override
  State<_ChatSheet> createState() => _ChatSheetState();
}

class _ChatSheetState extends State<_ChatSheet> {
  final ctrl = TextEditingController();
  bool all = false;
  bool get pass => widget.me.plan == 'vip';
  bool get canSend => !all || pass;

  Future<void> send(String t) async {
    if (t.trim().isEmpty || !canSend) return;
    ctrl.clear();
    try {
      await GameService.sendChat(widget.code, widget.me, t, all: all);
    } catch (_) {}
  }

  Widget tab(String label, bool on, VoidCallback tap, {bool lock = false}) => Expanded(
        child: GestureDetector(
          onTap: tap,
          child: AnimatedContainer(
            duration: Duration(milliseconds: 150),
            padding: EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: on ? HuntColors.hunter : HuntColors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (lock) ...[Icon(Icons.lock, size: 14, color: on ? Colors.black : HuntColors.muted), SizedBox(width: 4)],
              Text(label,
                  style: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.black : HuntColors.text)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final role = widget.me.role;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Row(children: [
              tab(role == 'hunter' ? 'Hunters' : 'My team', !all, () => setState(() => all = false)),
              SizedBox(width: 8),
              tab('Everyone', all, () => setState(() => all = true), lock: !pass),
            ]),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Text(all ? 'Everyone in the game sees this' : 'Only your side sees this',
                style: TextStyle(color: HuntColors.muted, fontSize: 12)),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: chatRef(widget.code).orderBy('ms', descending: true).limit(80).snapshots(),
              builder: (context, snap) {
                final msgs = (snap.data?.docs ?? []).map((d) => d.data()).where((m) => all ? m['to'] == 'all' : (m['role'] == role && m['to'] != 'all')).toList();
                if (msgs.isEmpty) {
                  return Center(
                      child: Text('No messages yet', style: TextStyle(color: HuntColors.muted)));
                }
                return ListView.builder(
                  reverse: true,
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  itemCount: msgs.length,
                  itemBuilder: (_, i) {
                    final m = msgs[i];
                    final mine = m['uid'] == myUid;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: EdgeInsets.symmetric(vertical: 4),
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        constraints: BoxConstraints(maxWidth: 260),
                        decoration: BoxDecoration(
                          color: mine ? HuntColors.text : HuntColors.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (!mine)
                            Text(all ? '${m['name']} · ${m['role'] == 'hunter' ? 'Hunter' : 'Hider'}' : '${m['name']}',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: all && m['role'] == 'hunter' ? HuntColors.hunter : HuntColors.muted)),
                          Text('${m['text']}',
                              style: TextStyle(color: mine ? HuntColors.bg : HuntColors.text, fontSize: 15)),
                        ]),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (!canSend)
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: Icon(Icons.lock_open),
                    label: Text('Get the Pass to chat with everyone'),
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => SubscriptionScreen()));
                    },
                  ),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final q in quickMessages)
                    Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: ActionChip(label: Text(q), onPressed: () => send(q)),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: send,
                      decoration: InputDecoration(hintText: all ? 'Message everyone' : 'Message your team'),
                    ),
                  ),
                  IconButton(onPressed: () => send(ctrl.text), icon: Icon(Icons.send)),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
