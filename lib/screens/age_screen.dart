import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../prefs.dart';
import '../theme.dart';

/// Very first screen on a new install: year of birth, then a quick check.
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
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                  position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a), child: c),
            ),
            child: KeyedSubtree(key: ValueKey(page), child: [_pick(), _confirm(), _young()][page]),
          ),
        ),
      ),
    );
  }

  Widget _pick() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('HUNT', style: TextStyle(letterSpacing: 8, fontWeight: FontWeight.w700)),
        const SizedBox(height: 40),
        const Text('First things first.', style: TextStyle(color: HuntColors.muted, fontSize: 17)),
        const SizedBox(height: 6),
        const Text('What year were you born?', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, height: 1.15)),
        const SizedBox(height: 8),
        const Text('Just the year. Nobody else sees it.', style: TextStyle(color: HuntColors.muted)),
        Expanded(
          child: CupertinoTheme(
            data: const CupertinoThemeData(
              brightness: Brightness.dark,
              textTheme: CupertinoTextThemeData(
                pickerTextStyle: TextStyle(color: HuntColors.text, fontSize: 30, fontWeight: FontWeight.w600),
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
          child: ElevatedButton(onPressed: () => setState(() => page = 1), child: const Text('Continue')),
        ),
      ]);

  Widget _confirm() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('HUNT', style: TextStyle(letterSpacing: 8, fontWeight: FontWeight.w700)),
        const Spacer(),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: turning.toDouble()),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => Text('${v.round()}',
              style: const TextStyle(fontSize: 120, fontWeight: FontWeight.w800, height: 1)),
        ),
        const SizedBox(height: 10),
        Text('So you\'re turning $turning this year?',
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.2)),
        const SizedBox(height: 8),
        Text('Born in $year. Just making sure.', style: const TextStyle(color: HuntColors.muted, fontSize: 15)),
        const Spacer(),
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
            child: const Text('Yes, that\'s me'),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => setState(() => page = 0),
          child: const Text('No, change it', style: TextStyle(color: HuntColors.muted)),
        ),
      ]);

  Widget _young() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Spacer(),
        const Icon(Icons.hourglass_bottom, size: 48),
        const SizedBox(height: 20),
        const Text('HUNT is for players 13 and up', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        const Text('Come back in a little while. The streets will still be here.',
            style: TextStyle(color: HuntColors.muted, fontSize: 15)),
        const Spacer(),
        TextButton(
          onPressed: () => setState(() => page = 0),
          child: const Text('I picked the wrong year', style: TextStyle(color: HuntColors.muted)),
        ),
      ]);
}
