import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_icon.dart';
import '../theme.dart';
import '../widgets.dart';
import '../ui/fx.dart';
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
    (Icons.explore_outlined, Icons.explore_rounded, 'Play'),
    (Icons.leaderboard_outlined, Icons.leaderboard_rounded, 'Ranks'),
    (Icons.confirmation_number_outlined, Icons.confirmation_number_rounded, 'Pass'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'You'),
  ];

  final _pages = [HomeScreen(), LeaderboardScreen(), SubscriptionScreen(), ProfileScreen()];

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
            child: Glass(
              margin: EdgeInsets.fromLTRB(16, 0, 16, 10),
              padding: EdgeInsets.all(6),
              radius: BorderRadius.circular(24),
              opacity: 0.6,
              blur: 20,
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
                        duration: Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        height: 54,
                        decoration: BoxDecoration(
                          gradient: i == index
                              ? LinearGradient(
                                  colors: accentGradient(), begin: Alignment.topLeft, end: Alignment.bottomRight)
                              : null,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: i == index
                              ? [BoxShadow(color: accentGradient().first.withOpacity(0.35), blurRadius: 14, offset: Offset(0, 4))]
                              : null,
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          AnimatedScale(
                            duration: Duration(milliseconds: 260),
                            curve: Curves.easeOutBack,
                            scale: i == index ? 1.12 : 1,
                            child: Icon(i == index ? _items[i].$2 : _items[i].$1,
                                size: 22, color: i == index ? HuntColors.onHunter : HuntColors.muted),
                          ),
                          SizedBox(height: 2),
                          Text(_items[i].$3,
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: i == index ? HuntColors.onHunter : HuntColors.muted)),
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
