import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// Profile > Friends tab.
class FriendsPanel extends StatelessWidget {
  final Map<String, dynamic> user;
  const FriendsPanel({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final myCode = (user['friendCode'] ?? friendCodeFor(myUid)) as String;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: card(),
        child: Row(children: [
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Your friend code', style: TextStyle(color: HuntColors.muted, fontSize: 13)),
            ]),
          ),
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: myCode));
              toast(context, 'Code copied');
            },
            child: Text(myCode, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 3)),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () async {
          final code = await askText(context, 'Add a friend', 'Their 6-letter friend code');
          if (code == null || code.trim().isEmpty || !context.mounted) return;
          final err = await GameService.addFriend(code);
          if (context.mounted) toast(context, err ?? 'Friend added');
        },
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Add friend'),
      ),
      const SizedBox(height: 20),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: friendsRef().snapshots(),
        builder: (context, snap) {
          final docs = snap.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No friends yet. Share your code so friends can add you, and add theirs.',
                  textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted)),
            );
          }
          return Container(
            decoration: card(),
            child: Column(children: [
              for (final d in docs)
                ListTile(
                  leading: Avatar(Player({'name': d.data()['name'] ?? '?'}).initials,
                      photo: d.data()['photo'] as String?, color: HuntColors.text, bg: HuntColors.raised),
                  title: Text('${d.data()['name'] ?? 'Player'}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.close, color: HuntColors.muted),
                    onPressed: () async {
                      if (await confirm(context, 'Remove friend?', '${d.data()['name']} will be removed.')) {
                        await GameService.removeFriend(d.id);
                      }
                    },
                  ),
                ),
            ]),
          );
        },
      ),
    ]);
  }
}

/// Lobby: pick friends to invite into this game.
Future<void> inviteFriendsSheet(BuildContext context, String gameCode) async {
  final me = (await userRef().get()).data() ?? {};
  final friends = (await friendsRef().get()).docs;
  if (!context.mounted) return;
  if (friends.isEmpty) {
    toast(context, 'Add friends in Profile > Friends first');
    return;
  }
  final sent = <String>{};
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: HuntColors.bg,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
          const Text('Invite friends', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const Text('They see the invite on their home screen', style: TextStyle(color: HuntColors.muted, fontSize: 13)),
          const SizedBox(height: 8),
          for (final f in friends)
            ListTile(
              title: Text('${f.data()['name'] ?? 'Player'}'),
              trailing: sent.contains(f.id)
                  ? const Text('Sent', style: TextStyle(color: HuntColors.muted))
                  : TextButton(
                      onPressed: () async {
                        await GameService.sendInvite(f.id, gameCode, (me['name'] ?? 'A friend') as String);
                        setS(() => sent.add(f.id));
                      },
                      child: const Text('Invite'),
                    ),
            ),
        ]),
      ),
    ),
  );
}
