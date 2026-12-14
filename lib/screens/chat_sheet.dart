import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'subscription_screen.dart';

/// Quick messages, different for each side.
const hunterQuick = [
  '📍 Ping spotted', '🫂 Surround them', '⬅️ You go left', '➡️ I go right', '✂️ I\'ll cut them off',
  '🌳 Check the park', '⬆️ Going north', '👀 I see one!', '🤷 Lost them', '🎯 Got one!', '🆘 Need backup',
];
const hiderQuick = [
  '⚠️ Hunter near me', '🤫 I\'m hidden', '🏃 Run!', '🧊 Stay still', '🔀 Split up',
  '⏰ Ping soon, move!', '🚪 Meet at the gate', '👻 Using Ghost', '😭 I got tagged', '🆘 Need help',
];
const everyoneQuick = ['🔥 GG', '😎 Can\'t find me', '👀 Coming for you', '🍀 Good luck!', '😅 Close one!', '😂 LOL'];

const hiderGreen = Color(0xFF3DD68C);

/// Game chat: your team, or everyone (Pass players can send to everyone).
Future<void> openTeamChat(BuildContext context, String code, Player me) {
  return showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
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

  bool get hunter => widget.me.role == 'hunter';
  Color get side => all ? const Color(0xFFF0B429) : (hunter ? HuntColors.hunter : hiderGreen);
  Color get onSide => all || !hunter ? const Color(0xFF062414) : HuntColors.onHunter;

  Widget tab(String label, bool on, VoidCallback tap, {bool lock = false, Color? color}) => Expanded(
        child: GestureDetector(
          onTap: tap,
          child: AnimatedContainer(
            duration: Duration(milliseconds: 150),
            padding: EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: on ? side : HuntColors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (lock) ...[Icon(Icons.lock, size: 14, color: on ? onSide : HuntColors.muted), SizedBox(width: 4)],
              Text(label,
                  style: TextStyle(fontWeight: FontWeight.w900, color: on ? onSide : HuntColors.text)),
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
              tab(hunter ? '🎯 Hunters' : '🫥 Hiders', !all, () => setState(() => all = false)),
              SizedBox(width: 8),
              tab('Everyone', all, () => setState(() => all = true), lock: !pass),
            ]),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: side, shape: BoxShape.circle)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                    all
                        ? 'Everyone in the game sees this'
                        : (hunter ? 'Hunters only. Hiders can never see this chat' : 'Your hider team only. Hunters can never see this'),
                    style: TextStyle(color: HuntColors.muted, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: chatRef(widget.code).orderBy('ms', descending: true).limit(80).snapshots(),
              builder: (context, snap) {
                final msgs = (snap.data?.docs ?? []).map((d) => d.data()).where((m) => all
                        ? m['to'] == 'all'
                        : (m['role'] == role &&
                            m['to'] != 'all' &&
                            (role == 'hunter' || m['team'] == null || m['team'] == widget.me.team)))
                    .toList();
                if (msgs.isEmpty) {
                  return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(all ? '📣' : (hunter ? '🎯' : '🤫'), style: TextStyle(fontSize: 40)),
                    SizedBox(height: 8),
                    Text(all ? 'Say hi to everyone' : (hunter ? 'Plan the hunt with your team' : 'Whisper to your team'),
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    Text('Tap a quick message below', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                  ]));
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
                          color: mine ? side : HuntColors.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (!mine)
                            Text(all ? '${m['name']} · ${m['role'] == 'hunter' ? 'Hunter' : 'Hider'}' : '${m['name']}',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: all && m['role'] == 'hunter' ? HuntColors.hunter : HuntColors.muted)),
                          Text('${m['text']}',
                              style: TextStyle(color: mine ? onSide : HuntColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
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
                  for (final q in all ? everyoneQuick : (hunter ? hunterQuick : hiderQuick))
                    Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: ActionChip(
                        label: Text(q, style: TextStyle(fontWeight: FontWeight.w800)),
                        side: BorderSide(color: side.withOpacity(0.6)),
                        backgroundColor: side.withOpacity(0.12),
                        onPressed: () => send(q),
                      ),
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
                      decoration: InputDecoration(hintText: all ? 'Message everyone' : (hunter ? 'Message the hunters' : 'Message your hiders')),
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
