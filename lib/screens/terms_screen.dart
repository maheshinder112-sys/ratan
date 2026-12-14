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
• You can delete your account and all its data anytime from Settings > Delete account.'''],
    ['Fair play', '''
• Power-ups are the same for every player. The HUNT Pass gives extra modes, limits, cosmetics and convenience — never an unfair advantage in the game.
• Cheating, fake GPS apps or harassment of other players can lead to removal from HUNT without refund.'''],
    ['Plans, payments and refunds', '''
• The HUNT Pass is a one-time payment for one festival season. It never renews automatically and nothing is charged again without you paying again.
• Prices shown include all taxes.
• Your Pass starts when the admin confirms your UPI payment, usually within 24 hours.
• Full refund if your Pass was not activated within 7 days, or if you paid twice by mistake. Email us with your transaction ID (UTR).
• Once a Pass is active, it is not refundable for the time already given, unless a feature you paid for does not work and we cannot fix it.'''],
    ['Credits', 'Maps and walking routes: © OpenStreetMap contributors (ODbL). Avatars: Microsoft Fluent Emoji (MIT licence).'],
    ['Contact', 'Email: ${adminEmails.first}'],
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Terms, Refunds & Privacy')),
      body: ListView(padding: EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
        for (final s in _sections) ...[
          Text(s[0], style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          SizedBox(height: 8),
          Text(s[1].trim(), style: TextStyle(color: HuntColors.muted, height: 1.5)),
          SizedBox(height: 20),
        ],
      ]),
    );
  }
}
