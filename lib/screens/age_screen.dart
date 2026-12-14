import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../prefs.dart';
import '../theme.dart';
import 'onboard_flow.dart';

/// After sign-in: year of birth, then a quick "turning X?" check.
class AgeScreen extends StatefulWidget {
  final VoidCallback onDone;
  const AgeScreen({super.key, required this.onDone});
  @override
  State<AgeScreen> createState() => _AgeScreenState();
}

class _AgeScreenState extends State<AgeScreen> {
  final now = DateTime.now().year;
  late int year = now - 18;
  int page = 0; // 0 pick, 1 confirm, 2 too young

  int get turning => now - year;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: 350),
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                  position: Tween(begin: Offset(0.08, 0), end: Offset.zero).animate(a), child: c),
            ),
            child: KeyedSubtree(key: ValueKey(page), child: [_pick(), _confirm(), _young()][page]),
          ),
        ),
      ),
    );
  }

  Widget _pick() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        StepBar(2, 4),
        SizedBox(height: 32),
        Text('ALMOST THERE',
            style: TextStyle(color: HuntColors.hunter, fontSize: 13, letterSpacing: 3, fontWeight: FontWeight.w900)),
        SizedBox(height: 8),
        Text('What year were you born?', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1.1)),
        SizedBox(height: 10),
        Text('Only the year. It keeps HUNT right for your age, and no other player ever sees it.',
            style: TextStyle(color: HuntColors.muted, fontSize: 16, fontWeight: FontWeight.w600, height: 1.4)),
        Expanded(
          child: CupertinoTheme(
            data: CupertinoThemeData(
              brightness: HuntColors.light ? Brightness.light : Brightness.dark,
              textTheme: CupertinoTextThemeData(
                pickerTextStyle: TextStyle(fontFamily: huntFont, color: HuntColors.text, fontSize: 30, fontWeight: FontWeight.w900),
              ),
            ),
            child: CupertinoPicker(
              itemExtent: 52,
              scrollController: FixedExtentScrollController(initialItem: 18),
              selectionOverlay: Container(
                decoration: BoxDecoration(
                  border: Border.symmetric(horizontal: BorderSide(color: HuntColors.text.withOpacity(0.25))),
                ),
              ),
              onSelectedItemChanged: (i) {
                HapticFeedback.selectionClick();
                setState(() => year = now - i);
              },
              children: [for (var i = 0; i <= 90; i++) Center(child: Text('${now - i}'))],
            ),
          ),
        ),
        SizedBox(
          height: 56,
          child: ElevatedButton(onPressed: () => setState(() => page = 1), child: Text('Continue')),
        ),
      ]);

  Widget _confirm() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        StepBar(2, 4, onBack: () => setState(() => page = 0)),
        Spacer(),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: turning.toDouble()),
          duration: Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => Text('${v.round()}',
              style: TextStyle(fontSize: 130, fontWeight: FontWeight.w900, height: 1, color: HuntColors.hunter)),
        ),
        SizedBox(height: 10),
        Text('So you\'re turning $turning this year?',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.15)),
        SizedBox(height: 10),
        Text('Born in $year. Just double-checking before we let you in.',
            style: TextStyle(color: HuntColors.muted, fontSize: 16, fontWeight: FontWeight.w600)),
        Spacer(),
        SizedBox(
          height: 56,
          child: ElevatedButton(
            onPressed: () async {
              HapticFeedback.mediumImpact();
              if (turning < 13) {
                setState(() => page = 2);
                return;
              }
              await Prefs.setBirthYear(year);
              widget.onDone();
            },
            child: Text('Yes, that\'s me'),
          ),
        ),
        SizedBox(height: 8),
        TextButton(
          onPressed: () => setState(() => page = 0),
          child: Text('No, change the year', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
        ),
      ]);

  Widget _young() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Spacer(),
        Icon(Icons.hourglass_bottom, size: 48),
        SizedBox(height: 20),
        Text('HUNT is for players 13 and up', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.15)),
        SizedBox(height: 10),
        Text('Come back when you are a little older. The streets will still be here, and so will your spot.',
            style: TextStyle(color: HuntColors.muted, fontSize: 16, fontWeight: FontWeight.w600, height: 1.4)),
        Spacer(),
        TextButton(
          onPressed: () => setState(() => page = 0),
          child: Text('I picked the wrong year', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
        ),
        TextButton(
          onPressed: () => FirebaseAuth.instance.signOut(),
          child: Text('Log out', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
        ),
      ]);
}
