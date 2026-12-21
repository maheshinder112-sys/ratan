import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../plans.dart';
import '../main.dart';
import '../prefs.dart';
import '../seasons.dart';
import '../services/app_icon.dart';
import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_screen.dart';
import 'demo_screen.dart';
import 'how_it_works.dart';
import 'main_shell.dart';
import 'safety.dart';
import 'terms_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Widget head(String t) => Padding(
        padding: EdgeInsets.fromLTRB(4, 22, 4, 8),
        child: Text(t, style: TextStyle(color: HuntColors.muted, fontSize: 13)),
      );

  Widget group(List<Widget> rows) => Container(
        decoration: card(),
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i < rows.length - 1) Divider(height: 1, color: HuntColors.line, indent: 16),
          ],
        ]),
      );

  Widget row(String title, {String? value, VoidCallback? onTap, Widget? trailing, Color? color}) => ListTile(
        title: Text(title, style: TextStyle(color: color)),
        trailing: trailing ??
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (value != null)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 170),
                  child: Text(value,
                      overflow: TextOverflow.ellipsis, style: TextStyle(color: HuntColors.muted)),
                ),
              if (onTap != null) Icon(Icons.chevron_right, color: HuntColors.muted),
            ]),
        onTap: onTap,
      );

  Widget pills(List<String> opts, int sel, ValueChanged<int> pick) => Container(
        padding: EdgeInsets.all(3),
        decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < opts.length; i++)
            GestureDetector(
              onTap: () => pick(i),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: i == sel ? HuntColors.text : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(opts[i],
                    style: TextStyle(fontSize: 13, color: i == sel ? HuntColors.bg : HuntColors.muted)),
              ),
            ),
        ]),
      );

  Future<void> deleteAccount() async {
    if (!await confirm(context, 'Delete your account?',
        'Your profile, stats, badges, friends and history are removed for good. This cannot be undone.')) {
      return;
    }
    if (!mounted) return;
    if (!await confirm(context, 'Are you sure?', 'Last check. Your HUNT account will be deleted now.')) return;
    try {
      final ref = userRef();
      for (final sub in ['history', 'friends']) {
        final docs = await ref.collection(sub).get();
        for (final d in docs.docs) {
          await d.reference.delete();
        }
      }
      await ref.delete();
      await FirebaseAuth.instance.currentUser?.delete();
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'requires-recent-login') {
        toast(context, 'For safety, log out, log in again, then delete.');
      } else {
        toast(context, 'Could not delete: ${e.code}');
      }
    } catch (_) {
      if (mounted) toast(context, 'Could not delete the account. Try again.');
    }
  }

  Future<void> contact(String name) async {
    final cfg = (await appConfigRef.get()).data() ?? {};
    final phone = ((cfg['supportPhone'] ?? '') as String).replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.isNotEmpty) {
      await launchUrl(Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent('Hi HUNT team, this is $name.')}'),
          mode: LaunchMode.externalApplication);
    } else {
      await launchUrl(Uri.parse('mailto:${adminEmails.first}?subject=HUNT'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Settings'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('Done'))],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userRef().snapshots(),
        builder: (context, snap) {
          final u = snap.data?.data() ?? {};
          final name = (u['name'] ?? 'Player') as String;
          final code = (u['friendCode'] ?? friendCodeFor(myUid)) as String;
          final plan = activePlan(u);
          return ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
            head('Account'),
            group([
              row('Name', value: name, onTap: () async {
                final v = await askText(context, 'Your name', 'Shown to players in games');
                if (v != null && v.trim().isNotEmpty) await GameService.setName(v.trim());
              }),
              row('Email', value: FirebaseAuth.instance.currentUser?.email ?? '-'),
              row('Friend code', value: '#$code', onTap: () {
                Clipboard.setData(ClipboardData(text: code));
                toast(context, 'Code copied');
              }),
            ]),
            head('HUNT Pass'),
            group([
              row(plan == Plan.vip ? 'Your Pass' : 'Get the Pass', value: planLabel(plan), onTap: () {
                Navigator.pop(context);
                shellTab.value = 2;
              }),
            ]),
            head('Safety'),
            group([
              row('Emergency contact',
                  value: ((u['sosPhone'] ?? '') as String).isEmpty ? 'Not set' : '${u['sosName']}',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => Scaffold(
                                appBar: AppBar(title: Text('Safety')),
                                body: ListView(padding: EdgeInsets.all(20), children: [SafetyPanel(user: u)]),
                              )))),
              row('Call 112', onTap: () => callNumber('112'), color: HuntColors.danger),
            ]),
            head('App'),
            group([
              row('Look',
                  trailing: pills(['Dark', 'Light'], Prefs.light ? 1 : 0, (i) async {
                    if ((i == 1) == Prefs.light) return;
                    await Prefs.setFlag('light', i == 1);
                    HuntColors.light = i == 1;
                    shellTab.value = 0;
                    appearance.value++;
                  })),
              row('Units',
                  trailing: pills(['km', 'mi'], Prefs.useMiles ? 1 : 0, (i) async {
                    await Prefs.setMiles(i == 1);
                    setState(() {});
                  })),
              row('Map',
                  trailing: pills(['Standard', 'Night', 'Satellite'], ['standard', 'night', 'satellite'].indexOf(Prefs.mapStyle).clamp(0, 2), (i) async {
                    await Prefs.setMapStyle(['standard', 'night', 'satellite'][i]);
                    setState(() {});
                  })),
              SwitchListTile(
                title: Text('Glass effect'),
                subtitle: Text('Frosted glass over the map. Turn off if your phone feels slow',
                    style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                value: Prefs.glass,
                onChanged: (v) async {
                  await Prefs.setFlag('glass', v);
                  setState(() {});
                  appearance.value++;
                },
              ),
              FutureBuilder<bool>(
                future: AppIcon.enabled,
                builder: (context, f) => SwitchListTile(
                  title: Text('Festival app icon'),
                  subtitle: Text('Home screen icon changes with the season (now: ${currentSeason.name})',
                      style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                  value: f.data ?? true,
                  onChanged: (v) async {
                    await AppIcon.setEnabled(v);
                    setState(() {});
                    if (context.mounted) toast(context, 'Icon updates when you leave the app');
                  },
                ),
              ),
            ]),
            Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text('The night map is easier on the eyes and harder to spot from far away.',
                  style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            ),
            head('Help'),
            group([
              row('How it works',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HowItWorksScreen()))),
              row('Try a demo round',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DemoScreen()))),
              row('Contact us', onTap: () => contact(name)),
              row('Terms and privacy',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TermsScreen()))),
            ]),
            if (isAdmin) ...[
              head('Admin'),
              group([
                row('Admin panel',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AdminScreen()))),
              ]),
            ],
            head(''),
            group([
              row('Log out', onTap: () async {
                if (await confirm(context, 'Log out?', 'You can log back in anytime.')) {
                  await FirebaseAuth.instance.signOut();
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                }
              }),
              row('Delete account', color: HuntColors.danger, onTap: deleteAccount),
            ]),
          ]);
        },
      ),
    );
  }
}
