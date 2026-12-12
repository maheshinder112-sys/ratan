import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Centered animated pop-up message (replaces the bottom snack bar).
OverlayEntry? _toastEntry;

void toast(BuildContext context, String msg) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _toastEntry?.remove();
  _toastEntry = null;
  late OverlayEntry entry;
  void close() {
    if (_toastEntry == entry) _toastEntry = null;
    if (entry.mounted) entry.remove();
  }

  entry = OverlayEntry(builder: (_) => _ToastCard(msg: msg, onClose: close));
  _toastEntry = entry;
  overlay.insert(entry);
}

bool _looksBad(String m) {
  final l = m.toLowerCase();
  return l.contains('wrong') || l.contains('not ') || l.contains('could not') || l.contains('enter') ||
      l.contains('need') || l.contains('used up') || l.contains('no ') || l.contains('full') ||
      l.contains('already') || l.contains('required') || l.contains('turn on') || l.contains('allow');
}

class _ToastCard extends StatefulWidget {
  final String msg;
  final VoidCallback onClose;
  const _ToastCard({required this.msg, required this.onClose});
  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 320))..forward();
  bool closing = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2600), dismiss);
  }

  Future<void> dismiss() async {
    if (closing || !mounted) return;
    closing = true;
    await c.reverse();
    widget.onClose();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bad = _looksBad(widget.msg);
    final col = bad ? HuntColors.danger : const Color(0xFFF2F2F2);
    return AnimatedBuilder(
      animation: c,
      builder: (_, child) => Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: dismiss,
            child: Container(color: Colors.black.withOpacity(0.55 * c.value)),
          ),
        ),
        Center(
          child: FadeTransition(
            opacity: c,
            child: ScaleTransition(scale: CurvedAnimation(parent: c, curve: Curves.easeOutBack), child: child),
          ),
        ),
      ]),
      child: Material(
        color: HuntColors.surface,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          width: 300,
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: col.withOpacity(0.5)),
            boxShadow: [BoxShadow(color: col.withOpacity(0.2), blurRadius: 30)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(shape: BoxShape.circle, color: col.withOpacity(0.15)),
              child: Icon(bad ? Icons.error_outline : Icons.check_circle_outline, color: col, size: 34),
            ),
            const SizedBox(height: 14),
            Text(widget.msg,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.35)),
            const SizedBox(height: 10),
            TextButton(onPressed: dismiss, child: const Text('OK')),
          ]),
        ),
      ),
    );
  }
}

/// Shared look for centered pop-ups: logo on top, scale-in animation.
Future<T?> huntDialog<T>(BuildContext context, Widget Function(BuildContext ctx) body) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withOpacity(0.6),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (ctx, _, __) => Center(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom * 0.5),
        child: Material(
          color: HuntColors.surface,
          borderRadius: BorderRadius.circular(24),
          child: Container(
            width: 320,
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: HuntColors.line),
            ),
            child: body(ctx),
          ),
        ),
      ),
    ),
    transitionBuilder: (_, a, __, child) => ScaleTransition(
      scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: a, child: child),
    ),
  );
}

class Segmented extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<Color>? activeColors;
  const Segmented(
      {super.key, required this.labels, required this.index, required this.onChanged, this.activeColors});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => onChanged(i),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index
                        ? (activeColors != null ? activeColors![i] : HuntColors.raised)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(labels[i],
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: i == index ? HuntColors.text : HuntColors.muted,
                      )),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  final String text;
  final Color color;
  final Color bg;
  final double size;

  /// 'asset:<name>' for a suggested avatar, 'b64:<data>' for an uploaded photo.
  final String? photo;
  const Avatar(this.text,
      {super.key, required this.color, required this.bg, this.size = 34, this.photo});

  static final _cache = <String, MemoryImage>{};

  ImageProvider? get _image {
    final p = photo;
    if (p == null || p.isEmpty) return null;
    if (p.startsWith('asset:')) return AssetImage('assets/avatars/${p.substring(6)}.png');
    if (p.startsWith('b64:')) {
      return _cache.putIfAbsent(p, () {
        try {
          return MemoryImage(base64Decode(p.substring(4)));
        } catch (_) {
          return MemoryImage(Uint8List(0));
        }
      });
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        image: img == null ? null : DecorationImage(image: img, fit: BoxFit.cover),
      ),
      child: img != null
          ? null
          : Text(text,
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: size * 0.38)),
    );
  }
}

/// Small PRO / VIP tag shown next to names.
class PlanBadge extends StatelessWidget {
  final String? plan;
  const PlanBadge(this.plan, {super.key});

  @override
  Widget build(BuildContext context) {
    if (plan != 'pro' && plan != 'vip') return const SizedBox.shrink();
    final vip = plan == 'vip';
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: vip ? const Color(0xFF1A1014) : HuntColors.raised,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: vip ? HuntColors.gold : HuntColors.line),
      ),
      child: Text(vip ? 'VIP' : 'PRO',
          style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: vip ? HuntColors.gold : HuntColors.text)),
    );
  }
}

class PowerButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sub;
  final int count;
  final Color color;
  final VoidCallback? onTap;
  const PowerButton({
    super.key,
    required this.icon,
    required this.label,
    required this.sub,
    required this.count,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = count > 0 && onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: HuntColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: enabled ? onTap : null,
          child: Container(
            height: 84,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: HuntColors.line),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(height: 4),
                Text('$label · $count',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: HuntColors.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> askText(BuildContext context, String title, String hint,
    {TextInputType? keyboard}) {
  final c = TextEditingController();
  return huntDialog<String>(
    context,
    (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
      const Image(image: AssetImage('assets/logo.png'), height: 54),
      const SizedBox(height: 14),
      Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 14),
      TextField(
        controller: c,
        autofocus: true,
        keyboardType: keyboard,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 4),
        decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(fontSize: 13, letterSpacing: 0)),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        const SizedBox(width: 12),
        TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
      ]),
    ]),
  );
}

Future<bool> confirm(BuildContext context, String title, String body) async {
  final r = await huntDialog<bool>(
    context,
    (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
      const Image(image: AssetImage('assets/logo.png'), height: 60),
      const SizedBox(height: 14),
      Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(body, textAlign: TextAlign.center, style: const TextStyle(color: HuntColors.muted)),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
        const SizedBox(width: 12),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
      ]),
    ]),
  );
  return r == true;
}
