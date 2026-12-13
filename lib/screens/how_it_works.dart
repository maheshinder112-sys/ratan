import 'package:flutter/material.dart';

import '../theme.dart';

const _steps = [
  (Icons.groups_outlined, 'Split up', 'Hunters vs hiders. The host starts the round and hiders get a head start to hide.'),
  (Icons.radar, 'Pings', 'Every few minutes hunters see where each hider was, with how old that spot is. Between pings, they guess.'),
  (Icons.radio_button_unchecked, 'The zone', 'Stay inside the circle. Leave it for more than 30 seconds and hunters see you live until you come back. It can shrink.'),
  (Icons.back_hand_outlined, 'Tagging', 'Hunters tag in person. The hider taps "I got tagged", or the hunter scans their QR. Hiders still free at the end win.'),
  (Icons.shield_outlined, 'Play safe', 'Stay off roads and private property. The red SOS button is always there in a game.'),
];

/// Quick tap-through tutorial, opened from Home.
class HowItWorksScreen extends StatefulWidget {
  const HowItWorksScreen({super.key});
  @override
  State<HowItWorksScreen> createState() => _HowItWorksScreenState();
}

class _HowItWorksScreenState extends State<HowItWorksScreen> {
  int i = 0;

  @override
  Widget build(BuildContext context) {
    final s = _steps[i];
    final last = i == _steps.length - 1;
    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => last ? Navigator.pop(context) : setState(() => i++),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                for (var k = 0; k < _steps.length; k++)
                  Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      color: k <= i ? HuntColors.text : HuntColors.raised,
                    ),
                  ),
              ]),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
              ),
              const Spacer(),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Column(key: ValueKey(i), crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(s.$1, size: 56),
                  const SizedBox(height: 24),
                  Text(s.$2, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Text(s.$3, style: const TextStyle(fontSize: 17, height: 1.5, color: HuntColors.muted)),
                ]),
              ),
              const Spacer(flex: 2),
              Text(last ? 'Tap to start playing' : 'Tap to continue',
                  textAlign: TextAlign.center, style: const TextStyle(color: HuntColors.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}
