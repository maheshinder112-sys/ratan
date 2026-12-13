import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../theme.dart';

const quickMessages = ['On my way', 'Hunter near me', 'Split up', 'Go left', 'Go right', 'Hide now', 'Need help'];

/// Team-only chat during a game.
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

  Future<void> send(String t) async {
    if (t.trim().isEmpty) return;
    ctrl.clear();
    try {
      await GameService.sendChat(widget.code, widget.me, t);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.me.role;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Row(children: [
              Text(role == 'hunter' ? 'Hunter chat' : 'Hider chat',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const Spacer(),
              const Text('Only your side sees this', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: chatRef(widget.code).orderBy('ms', descending: true).limit(80).snapshots(),
              builder: (context, snap) {
                final msgs = (snap.data?.docs ?? []).map((d) => d.data()).where((m) => m['role'] == role).toList();
                if (msgs.isEmpty) {
                  return const Center(
                      child: Text('No messages yet', style: TextStyle(color: HuntColors.muted)));
                }
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: msgs.length,
                  itemBuilder: (_, i) {
                    final m = msgs[i];
                    final mine = m['uid'] == myUid;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        constraints: const BoxConstraints(maxWidth: 260),
                        decoration: BoxDecoration(
                          color: mine ? HuntColors.text : HuntColors.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (!mine)
                            Text('${m['name']}', style: const TextStyle(fontSize: 11, color: HuntColors.muted)),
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
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final q in quickMessages)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(label: Text(q), onPressed: () => send(q)),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    textInputAction: TextInputAction.send,
                    onSubmitted: send,
                    decoration: const InputDecoration(hintText: 'Message your team'),
                  ),
                ),
                IconButton(onPressed: () => send(ctrl.text), icon: const Icon(Icons.send)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
