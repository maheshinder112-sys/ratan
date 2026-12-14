import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_icon.dart';
import '../theme.dart';
import 'home_screen.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';
import 'splash_screen.dart';
import 'subscription_screen.dart';

/// Which bottom tab is open. Other screens can switch it (e.g. Home > Pass).
final shellTab = ValueNotifier<int>(0);

/// Floating bottom bar with four sections: Play, Ranks, Pass, You.
class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Swap the launcher icon only while the app is in the background.
    if (state == AppLifecycleState.paused) AppIcon.sync();
  }

  static const _items = [
    (Icons.explore_outlined, 'Play'),
    (Icons.leaderboard_outlined, 'Ranks'),
    (Icons.confirmation_number_outlined, 'Pass'),
    (Icons.person_outline, 'You'),
  ];

  final _pages = const [HomeScreen(), LeaderboardScreen(), SubscriptionScreen(), ProfileScreen()];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: shellTab,
      builder: (context, index, _) => PopScope(
        canPop: false,
        onPopInvoked: (didPop) async {
          if (didPop) return;
          if (index != 0) {
            shellTab.value = 0;
            return;
          }
          if (await confirmExit(context) && context.mounted) {
            await playExitAnimation(context);
            SystemNavigator.pop();
          }
        },
        child: Scaffold(
          extendBody: true,
          body: IndexedStack(index: index, children: _pages),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF1B1B1F),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: HuntColors.line),
              ),
              child: Row(children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        shellTab.value = i;
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 54,
                        decoration: BoxDecoration(
                          color: i == index ? HuntColors.text : Colors.transparent,
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(_items[i].$1,
                              size: 22, color: i == index ? HuntColors.bg : const Color(0xFF8A8D96)),
                          const SizedBox(height: 2),
                          Text(_items[i].$2,
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: i == index ? HuntColors.bg : const Color(0xFF8A8D96))),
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
