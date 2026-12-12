import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'home_screen.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';
import 'splash_screen.dart';
import 'subscription_screen.dart';

/// Bottom navigation with four sections: Play, Ranks, Premium, Profile.
class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int index = 0;

  static const _items = [
    (Icons.sports_esports_outlined, Icons.sports_esports, 'Play', Color(0xFF5CC8FF)),
    (Icons.emoji_events_outlined, Icons.emoji_events, 'Ranks', Color(0xFF5CC8FF)),
    (Icons.workspace_premium_outlined, Icons.workspace_premium, 'Premium', Color(0xFF5CC8FF)),
    (Icons.person_outline, Icons.person, 'Profile', Color(0xFF5CC8FF)),
  ];

  final _pages = const [HomeScreen(), LeaderboardScreen(), SubscriptionScreen(), ProfileScreen()];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        if (index != 0) {
          setState(() => index = 0);
          return;
        }
        if (await confirmExit(context) && context.mounted) {
          await playExitAnimation(context);
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: IndexedStack(index: index, children: _pages),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: HuntColors.surface,
            border: Border(top: BorderSide(color: HuntColors.line)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => index = i);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        height: 58,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: i == index ? _items[i].$4.withOpacity(0.14) : Colors.transparent,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                              color: i == index ? _items[i].$4.withOpacity(0.55) : Colors.transparent),
                          boxShadow: i == index
                              ? [BoxShadow(color: _items[i].$4.withOpacity(0.25), blurRadius: 16)]
                              : null,
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          AnimatedScale(
                            scale: i == index ? 1.15 : 1.0,
                            duration: const Duration(milliseconds: 260),
                            child: Icon(i == index ? _items[i].$2 : _items[i].$1,
                                color: i == index ? _items[i].$4 : HuntColors.muted, size: 24),
                          ),
                          const SizedBox(height: 3),
                          Text(_items[i].$3,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: i == index ? FontWeight.w800 : FontWeight.w500,
                                color: i == index ? HuntColors.text : HuntColors.muted,
                                letterSpacing: 0.5,
                              )),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
