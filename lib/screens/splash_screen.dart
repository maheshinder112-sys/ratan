import 'package:flutter/material.dart';

import '../theme.dart';

/// Opening animation: the wolf glows in, HUNT spreads out, then the app starts.
class SplashScreen extends StatefulWidget {
  final Widget next;
  const SplashScreen({super.key, required this.next});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2300));

  @override
  void initState() {
    super.initState();
    c.forward().whenComplete(() {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => widget.next,
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  double seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HuntColors.bg,
      body: AnimatedBuilder(
        animation: c,
        builder: (_, __) {
          final t = c.value;
          final logoIn = Curves.easeOutBack.transform(seg(t, 0.0, 0.4));
          final glow = Curves.easeInOut.transform(seg(t, 0.25, 0.6)) * (1 - seg(t, 0.75, 1.0) * 0.6);
          final textIn = Curves.easeOut.transform(seg(t, 0.35, 0.7));
          final tagIn = seg(t, 0.6, 0.85);
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Opacity(
                opacity: seg(t, 0.0, 0.25),
                child: Transform.scale(
                  scale: 0.5 + 0.5 * logoIn,
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: const Color(0xFFBFD0FF).withOpacity(0.35 * glow),
                            blurRadius: 60,
                            spreadRadius: 10),
                      ],
                    ),
                    child: const Image(image: AssetImage('assets/logo.png'), height: 130),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Opacity(
                opacity: textIn,
                child: Text('HUNT',
                    style: TextStyle(
                      fontSize: 44,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4 + 14 * textIn,
                      color: HuntColors.text,
                      shadows: [Shadow(color: Colors.white.withOpacity(0.4 * glow), blurRadius: 20)],
                    )),
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: tagIn,
                child: const Text('HIDE · SEEK · WIN',
                    style: TextStyle(color: HuntColors.muted, letterSpacing: 4, fontSize: 13)),
              ),
            ]),
          );
        },
      ),
    );
  }
}

/// Exit animation shown when leaving the app from the home screen.
Future<bool> confirmExit(BuildContext context) async {
  final r = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Exit',
    barrierColor: Colors.black.withOpacity(0.6),
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        color: HuntColors.surface,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Image(image: AssetImage('assets/logo.png'), height: 70),
            const SizedBox(height: 16),
            const Text('Leaving the hunt?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('The pack will be waiting.', style: TextStyle(color: HuntColors.muted)),
            const SizedBox(height: 16),
            Row(mainAxisSize: MainAxisSize.min, children: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
              const SizedBox(width: 12),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Exit')),
            ]),
          ]),
        ),
      ),
    ),
    transitionBuilder: (_, a, __, child) => ScaleTransition(
      scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: a, child: child),
    ),
  );
  return r == true;
}

/// Fades the whole screen to the wolf and black before the app closes.
Future<void> playExitAnimation(BuildContext context) async {
  final overlay = Overlay.of(context);
  final entry = OverlayEntry(builder: (_) => const _ExitFade());
  overlay.insert(entry);
  await Future.delayed(const Duration(milliseconds: 900));
}

class _ExitFade extends StatefulWidget {
  const _ExitFade();
  @override
  State<_ExitFade> createState() => _ExitFadeState();
}

class _ExitFadeState extends State<_ExitFade> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 850))..forward();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) {
        final t = c.value;
        return Container(
          color: HuntColors.bg.withOpacity((t * 1.6).clamp(0.0, 1.0)),
          alignment: Alignment.center,
          child: Opacity(
            opacity: (t < 0.5 ? t * 2 : 1 - (t - 0.5) * 2).clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 1 - 0.4 * t,
              child: const Image(image: AssetImage('assets/logo.png'), height: 110),
            ),
          ),
        );
      },
    );
  }
}
