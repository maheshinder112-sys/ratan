import 'package:flutter/material.dart';

import '../plans.dart';
import '../theme.dart';

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static final _sections = [
    ['Playing safely', '''
• Play only in public places where you are allowed to be. Never enter private property, roads, railway tracks, rooftops or other unsafe areas.
• Never drive or ride a vehicle while playing.
• Players under 18 must have a parent's or guardian's permission.
• You can leave a game at any time with the Exit / SOS button. In an emergency, call 112.'''],
    ['Your location and privacy', '''
• HUNT uses your location only while you are in a game, to show it to the players of that game at each ping. It stops when the game ends or when you exit.
• We store your name, email, profile picture, game stats and your last ping of each game on Google Firebase servers.
• We never sell your data and never show ads based on it.
• To delete your account and data, email us from your registered email.'''],
    ['Fair play', '''
• Power-ups are the same for every player. PRO and VIP give extra modes, limits, cosmetics and convenience — never an unfair advantage in the game.
• Cheating, fake GPS apps or harassment of other players can lead to removal from HUNT without refund.'''],
    ['Plans, payments and refunds', '''
• PRO and VIP are one-time payments for 1 month or 1 year. They never renew automatically and nothing is charged again without you paying again.
• Prices shown include all taxes.
• Your plan starts when the admin confirms your UPI payment, usually within 24 hours.
• Full refund if your plan was not activated within 7 days, or if you paid twice by mistake. Email us with your transaction ID (UTR).
• Once a plan is active, it is not refundable for the time already given, unless a feature you paid for does not work and we cannot fix it.'''],
    ['Contact', 'Email: ${adminEmails.first}'],
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Terms, Refunds & Privacy')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
        for (final s in _sections) ...[
          Text(s[0], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(s[1].trim(), style: const TextStyle(color: HuntColors.muted, height: 1.5)),
          const SizedBox(height: 20),
        ],
      ]),
    );
  }
}
