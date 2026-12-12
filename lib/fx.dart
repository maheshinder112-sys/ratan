import 'dart:math';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Big animated pop-up in the middle of the screen (caught, power-up, etc.).
void showFx(BuildContext context, String text,
    {IconData icon = Icons.bolt, Color color = HuntColors.text, String? sub}) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _FxPop(
      text: text,
      sub: sub,
      icon: icon,
      color: color,
      onDone: () => entry.remove(),
    ),
  );
  overlay.insert(entry);
}

class _FxPop extends StatefulWidget {
  final String text;
  final String? sub;
  final IconData icon;
  final Color color;
  final VoidCallback onDone;
  const _FxPop(
      {required this.text, this.sub, required this.icon, required this.color, required this.onDone});
  @override
  State<_FxPop> createState() => _FxPopState();
}

class _FxPopState extends State<_FxPop> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))
        ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: c,
        builder: (_, __) {
          final t = c.value;
          final appear = Curves.elasticOut.transform((t / 0.45).clamp(0.0, 1.0));
          final fade = t < 0.8 ? 1.0 : (1 - (t - 0.8) / 0.2);
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Container(
              color: Colors.black.withOpacity(0.45 * fade.clamp(0.0, 1.0)),
              alignment: Alignment.center,
              child: Transform.scale(
                scale: 0.4 + 0.6 * appear,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: HuntColors.surface,
                      border: Border.all(color: widget.color, width: 3),
                      boxShadow: [
                        BoxShadow(color: widget.color.withOpacity(0.55), blurRadius: 40, spreadRadius: 4)
                      ],
                    ),
                    child: Icon(widget.icon, size: 56, color: widget.color),
                  ),
                  const SizedBox(height: 18),
                  Material(
                    color: Colors.transparent,
                    child: Text(widget.text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          color: widget.color,
                          shadows: [Shadow(color: widget.color.withOpacity(0.7), blurRadius: 18)],
                        )),
                  ),
                  if (widget.sub != null)
                    Material(
                      color: Colors.transparent,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(widget.sub!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 15, color: HuntColors.text)),
                      ),
                    ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Emote banner that slides in from the top.
void showEmoteBanner(BuildContext context, String who, String text, Color color) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _EmoteBanner(who: who, text: text, color: color, onDone: () => entry.remove()),
  );
  overlay.insert(entry);
}

class _EmoteBanner extends StatefulWidget {
  final String who, text;
  final Color color;
  final VoidCallback onDone;
  const _EmoteBanner({required this.who, required this.text, required this.color, required this.onDone});
  @override
  State<_EmoteBanner> createState() => _EmoteBannerState();
}

class _EmoteBannerState extends State<_EmoteBanner> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))
        ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      right: 16,
      top: MediaQuery.of(context).padding.top + 140,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: c,
          builder: (_, child) {
            final t = c.value;
            final inT = Curves.easeOutBack.transform((t / 0.15).clamp(0.0, 1.0));
            final out = t < 0.85 ? 1.0 : 1 - (t - 0.85) / 0.15;
            return Opacity(
              opacity: out.clamp(0.0, 1.0),
              child: Transform.translate(offset: Offset(0, -60 * (1 - inT)), child: child),
            );
          },
          child: Material(
            color: HuntColors.surface,
            borderRadius: BorderRadius.circular(16),
            elevation: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: widget.color),
              ),
              child: Row(children: [
                Icon(Icons.chat_bubble, color: widget.color, size: 20),
                const SizedBox(width: 10),
                Text('${widget.who}: ',
                    style: TextStyle(fontWeight: FontWeight.w800, color: widget.color)),
                Expanded(
                  child: Text(widget.text,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Simple falling-sparks celebration painted behind the result screen.
class Sparks extends StatefulWidget {
  final Color color;
  const Sparks({super.key, required this.color});
  @override
  State<Sparks> createState() => _SparksState();
}

class _SparksState extends State<Sparks> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
  final rnd = Random(7);
  late final parts = List.generate(46, (_) => [rnd.nextDouble(), rnd.nextDouble(), 0.5 + rnd.nextDouble()]);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: c,
        builder: (_, __) => CustomPaint(
          size: Size.infinite,
          painter: _SparkPainter(parts, c.value, widget.color),
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  final List<List<double>> parts;
  final double t;
  final Color color;
  _SparkPainter(this.parts, this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in parts) {
      final y = ((p[1] + t * p[2]) % 1.0) * size.height;
      final x = p[0] * size.width + sin((t + p[1]) * 2 * pi) * 12;
      final paint = Paint()..color = color.withOpacity(0.25 + 0.5 * p[2] / 1.5);
      canvas.drawCircle(Offset(x, y), 1.5 + 2 * p[2], paint);
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.t != t;
}
