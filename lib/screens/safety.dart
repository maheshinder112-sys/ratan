import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';

const helplines = [
  ('112', 'Emergency (police, fire, ambulance)'),
  ('100', 'Police'),
  ('108', 'Ambulance'),
  ('1091', 'Women helpline'),
  ('1098', 'Child helpline'),
];

const safetyRules = [
  ('Play in a safe area', 'Parks, campuses and lanes you know. Stay away from main roads, railway tracks, water and building sites.'),
  ('Never trespass', 'Do not hide inside other people\'s homes, shops or private property.'),
  ('Day is best', 'At night use Night Hunt, stay in lit areas and play only with people you know.'),
  ('Keep your phone charged', 'Start with 50% or more battery. Keep your phone, not your wallet, in your hand.'),
  ('Stay with someone', 'Younger players should team up and tell a parent where they are playing.'),
  ('Don\'t run blind', 'Look up when you move. No game is worth a fall or a road accident.'),
  ('If someone bothers you', 'Leave, go to a crowded place, press SOS and call 112. Don\'t confront a stranger or a thief.'),
  ('Stop anytime', 'Anyone can stop the game for everyone from the SOS button. No questions asked.'),
];

Future<void> callNumber(String n) => launchUrl(Uri.parse('tel:$n'));

String mapsLink(double lat, double lng) => 'https://maps.google.com/?q=$lat,$lng';

/// Opens WhatsApp to the user's emergency contact with a live map link.
Future<void> shareWithContact(BuildContext context, String myName) async {
  final u = (await userRef().get()).data() ?? {};
  final phone = ((u['sosPhone'] ?? '') as String).replaceAll(RegExp(r'[^0-9]'), '');
  if (!context.mounted) return;
  if (phone.isEmpty) {
    toast(context, 'Add an emergency contact in Profile > Safety first');
    return;
  }
  final p = LocationService.instance.last ?? await LocationService.instance.current();
  final where = p == null ? 'my location is not available' : mapsLink(p.latitude, p.longitude);
  final full = phone.length == 10 ? '91$phone' : phone;
  await launchUrl(
    Uri.parse('https://wa.me/$full?text=${Uri.encodeComponent('I need help. This is $myName from a HUNT game. I am here: $where')}'),
    mode: LaunchMode.externalApplication,
  );
}

/// In-game safety menu (red SOS button).
Future<void> openSafetySheet(BuildContext context, Game game, Player me) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: HuntColors.bg,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Safety', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
          const Text('Your safety comes before the game.', style: TextStyle(color: HuntColors.muted)),
          const SizedBox(height: 16),
          SizedBox(
            height: 56,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: HuntColors.danger, foregroundColor: Colors.white),
              onPressed: () => callNumber('112'),
              icon: const Icon(Icons.call),
              label: const Text('Call 112'),
            ),
          ),
          const SizedBox(height: 10),
          _SheetRow(Icons.share_location, 'Send my location to my contact', 'Opens WhatsApp with a map link',
              () => shareWithContact(ctx, me.name)),
          _SheetRow(Icons.campaign_outlined, 'Alert all players', 'Everyone in this game sees where you are',
              () async {
            final p = LocationService.instance.last;
            await GameService.raiseSos(game.code, me.name, p?.latitude, p?.longitude);
            if (ctx.mounted) {
              Navigator.pop(ctx);
              toast(context, 'All players have been alerted');
            }
          }),
          _SheetRow(Icons.stop_circle_outlined, 'Stop the game for everyone', 'Ends the game right now', () async {
            final ok = await confirm(ctx, 'Stop the game?', 'The game ends for every player right now.');
            if (!ok) return;
            await GameService.emergencyStop(game.code, me.name);
            if (ctx.mounted) Navigator.pop(ctx);
          }),
          _SheetRow(Icons.local_police_outlined, 'Other helplines', '100 police · 108 ambulance · 1091 women',
              () => showDialog<void>(
                    context: ctx,
                    builder: (d) => AlertDialog(
                      title: const Text('Helplines'),
                      content: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final h in helplines)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(h.$1),
                            subtitle: Text(h.$2),
                            trailing: const Icon(Icons.call),
                            onTap: () => callNumber(h.$1),
                          ),
                      ]),
                      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Close'))],
                    ),
                  )),
        ]),
      ),
    ),
  );
}

class _SheetRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _SheetRow(this.icon, this.title, this.sub, this.onTap);

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon, color: HuntColors.text),
        title: Text(title),
        subtitle: Text(sub, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
        onTap: onTap,
      );
}

/// Shown to everyone when a player presses "Alert all players".
Future<void> showSosAlert(BuildContext context, Map sos) {
  final lat = (sos['lat'] as num?)?.toDouble();
  final lng = (sos['lng'] as num?)?.toDouble();
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded, color: HuntColors.danger, size: 36),
      title: Text('${sos['name']} needs help'),
      content: const Text('Stop playing and go to them, or call 112 if it looks serious.'),
      actions: [
        TextButton(onPressed: () => callNumber('112'), child: const Text('Call 112')),
        if (lat != null && lng != null)
          TextButton(
            onPressed: () => launchUrl(Uri.parse(mapsLink(lat, lng)), mode: LaunchMode.externalApplication),
            child: const Text('Open map'),
          ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
      ],
    ),
  );
}

/// Profile > Safety tab.
class SafetyPanel extends StatefulWidget {
  final Map<String, dynamic> user;
  const SafetyPanel({super.key, required this.user});
  @override
  State<SafetyPanel> createState() => _SafetyPanelState();
}

class _SafetyPanelState extends State<SafetyPanel> {
  Future<void> editContact() async {
    final name = TextEditingController(text: (widget.user['sosName'] ?? '') as String);
    final phone = TextEditingController(text: (widget.user['sosPhone'] ?? '') as String);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Emergency contact'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 10),
          TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'WhatsApp number')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    await userRef().set({'sosName': name.text.trim(), 'sosPhone': phone.text.trim()}, SetOptions(merge: true));
    if (mounted) toast(context, 'Emergency contact saved');
  }

  @override
  Widget build(BuildContext context) {
    final cName = (widget.user['sosName'] ?? '') as String;
    final cPhone = (widget.user['sosPhone'] ?? '') as String;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 56,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: HuntColors.danger, foregroundColor: Colors.white),
          onPressed: () => callNumber('112'),
          icon: const Icon(Icons.call),
          label: const Text('Call 112'),
        ),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: card(),
        child: Row(children: [
          const Icon(Icons.contact_emergency_outlined),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Emergency contact', style: TextStyle(fontWeight: FontWeight.w600)),
              Text(cPhone.isEmpty ? 'Not set. Add a parent or a friend.' : '$cName · $cPhone',
                  style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
            ]),
          ),
          TextButton(onPressed: editContact, child: Text(cPhone.isEmpty ? 'Add' : 'Edit')),
        ]),
      ),
      const SizedBox(height: 10),
      const Text('In a game, the red SOS button lets you call 112, send your location to this contact, alert every player, or stop the game.',
          style: TextStyle(color: HuntColors.muted, fontSize: 13)),
      const SizedBox(height: 22),
      const Text('Helplines', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Container(
        decoration: card(),
        child: Column(children: [
          for (final h in helplines)
            ListTile(
              title: Text(h.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(h.$2, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
              trailing: const Icon(Icons.call_outlined),
              onTap: () => callNumber(h.$1),
            ),
        ]),
      ),
      const SizedBox(height: 22),
      const Text('Play safe', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      for (final r in safetyRules)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 3), child: Icon(Icons.check, size: 16)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(r.$2, style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
              ]),
            ),
          ]),
        ),
    ]);
  }
}
