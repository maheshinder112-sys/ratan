import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/game_service.dart';
import '../theme.dart';
import 'onboard_flow.dart';

/// One-time setup after sign-in: year of birth, then the play-safe promise.
class SetupScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const SetupScreen({super.key, required this.user});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final year = TextEditingController();
  String? error;
  bool saving = false;
  late int page = widget.user['birthYear'] == null ? 0 : 1;

  int get nowYear => DateTime.now().year;

  Future<void> saveYear() async {
    final y = int.tryParse(year.text.trim());
    if (y == null || y < 1920 || y > nowYear) {
      setState(() => error = 'Enter a real year, like 2007');
      return;
    }
    setState(() {
      error = null;
      saving = true;
    });
    await userRef().set({'birthYear': y}, SetOptions(merge: true));
    if (!mounted) return;
    setState(() {
      saving = false;
      page = 1;
    });
  }

  Future<void> agree() async {
    setState(() => saving = true);
    await userRef().set({'safeAgreed': true, 'safeAt': nowMs()}, SetOptions(merge: true));
  }

  Widget dots() => Row(children: [
        for (var i = 0; i < 2; i++)
          Expanded(
            child: Container(
              height: 3,
              margin: EdgeInsets.symmetric(horizontal: 2),
              color: i <= page ? HuntColors.text : HuntColors.raised,
            ),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final by = widget.user['birthYear'] as int?;
    final tooYoung = by != null && nowYear - by < 13;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, 16, 24, 20),
          child: tooYoung
              ? _tooYoung()
              : (page == 0 ? _yearPage() : _safePage(by != null && nowYear - by < 18)),
        ),
      ),
    );
  }

  Widget _yearPage() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        dots(),
        SizedBox(height: 36),
        Text('When were you born?', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1.1)),
        SizedBox(height: 10),
        Text('Only the year. It keeps HUNT right for your age and no other player ever sees it.',
            style: TextStyle(color: HuntColors.muted, fontSize: 15)),
        SizedBox(height: 28),
        TextField(
          controller: year,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: 8),
          decoration: InputDecoration(hintText: 'YYYY', errorText: error),
          onChanged: (_) {
            if (error != null) setState(() => error = null);
          },
          onSubmitted: (_) => saveYear(),
        ),
        Spacer(),
        SizedBox(
          height: 56,
          child: ElevatedButton(onPressed: saving ? null : saveYear, child: Text('Continue')),
        ),
      ]);

  Widget _safePage(bool minor) {
    final rules = [
      (Icons.directions_car_outlined, 'Eyes up near roads', 'Never run across traffic. No round is worth it.'),
      (Icons.fence_outlined, 'Public places only', 'No hiding in homes, shops or anyone\'s private property.'),
      (Icons.people_outline, 'Play with people you know', 'Your crew, your rules. Leave if anyone makes you uneasy.'),
      (Icons.sos_outlined, 'SOS is always one tap away', 'Red button in every round: call 112, alert your crew, stop the game.'),
      if (minor) (Icons.family_restroom_outlined, 'Tell a parent', 'Let someone at home know where you are playing.'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      StepBar(4, 4),
      SizedBox(height: 36),
      Text('Play smart. Play safe.', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1.1)),
      SizedBox(height: 10),
      Text('HUNT happens on real streets. Promise us these four things and you are in.',
          style: TextStyle(color: HuntColors.muted, fontSize: 16, fontWeight: FontWeight.w600, height: 1.4)),
      SizedBox(height: 24),
      Expanded(
        child: ListView(children: [
          for (final r in rules)
            Padding(
              padding: EdgeInsets.only(bottom: 18),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(14)),
                  child: Icon(r.$1),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.$2, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                    SizedBox(height: 2),
                    Text(r.$3, style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w600, height: 1.35)),
                  ]),
                ),
              ]),
            ),
        ]),
      ),
      SizedBox(
        height: 56,
        child: ElevatedButton(onPressed: saving ? null : agree, child: Text('I\'ll play safe')),
      ),
    ]);
  }

  Widget _tooYoung() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Spacer(),
        Icon(Icons.hourglass_bottom, size: 48),
        SizedBox(height: 20),
        Text('HUNT is for players 13 and up', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
        SizedBox(height: 10),
        Text('Come back when you are a little older. We will keep your spot.',
            style: TextStyle(color: HuntColors.muted, fontSize: 15)),
        Spacer(),
        OutlinedButton(
          onPressed: () => FirebaseAuth.instance.signOut(),
          child: Text('Log out'),
        ),
      ]);
}
