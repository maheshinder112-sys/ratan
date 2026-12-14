import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Short message in a standard Android-style dialog. Closes by itself.
int _toastId = 0;
bool _toastOpen = false;

void toast(BuildContext context, String msg) {
  final nav = Navigator.maybeOf(context, rootNavigator: true);
  if (nav == null) return;
  if (_toastOpen) nav.pop();
  final id = ++_toastId;
  _toastOpen = true;
  showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => AlertDialog(
      content: Text(msg, style: const TextStyle(fontSize: 16, height: 1.4)),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ),
  ).then((_) {
    if (id == _toastId) _toastOpen = false;
  });
  Future.delayed(const Duration(milliseconds: 2600), () {
    if (id == _toastId && _toastOpen && nav.mounted) {
      _toastOpen = false;
      nav.pop();
    }
  });
}

/// Standard Android-style dialog with custom content.
Future<T?> huntDialog<T>(BuildContext context, Widget Function(BuildContext ctx) body) {
  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      child: Padding(padding: const EdgeInsets.fromLTRB(24, 24, 24, 12), child: body(ctx)),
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
        color: vip ? HuntColors.text : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: HuntColors.text),
      ),
      child: Text(vip ? 'PASS' : 'PRO',
          style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: vip ? HuntColors.bg : HuntColors.text)),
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
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: keyboard,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
      ],
    ),
  );
  return r == true;
}

/// Map marker: the player's chosen avatar in a coloured ring, a small pointer,
/// and a name tag above. Use with Marker(alignment: Alignment.topCenter).
class MapPin extends StatelessWidget {
  final String name;
  final String? photo;
  final String? sub;
  final Color ring;
  final bool faded;
  final bool glow;
  final double size;
  const MapPin({
    super.key,
    required this.name,
    this.photo,
    this.sub,
    this.ring = HuntColors.text,
    this.faded = false,
    this.glow = false,
    this.size = 40,
  });

  static const width = 170.0;
  double get height => size + 34;

  @override
  Widget build(BuildContext context) {
    final initials = name.isEmpty ? '?' : name.trim().split(RegExp(r'\s+')).map((w) => w[0]).take(2).join().toUpperCase();
    return Opacity(
      opacity: faded ? 0.5 : 1,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          constraints: const BoxConstraints(maxWidth: width),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(color: Colors.black.withOpacity(0.82), borderRadius: BorderRadius.circular(8)),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: name, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (sub != null) TextSpan(text: '  $sub', style: TextStyle(color: ring == HuntColors.danger ? HuntColors.danger : const Color(0xFFB8B8BE))),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Colors.white),
          ),
        ),
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            color: ring,
            shape: BoxShape.circle,
            boxShadow: glow ? [BoxShadow(color: ring.withOpacity(0.7), blurRadius: 14, spreadRadius: 2)] : null,
          ),
          child: Avatar(initials, photo: photo, size: size - 5, color: HuntColors.text, bg: HuntColors.raised),
        ),
        CustomPaint(size: const Size(10, 6), painter: _PinTip(ring)),
      ]),
    );
  }
}

class _PinTip extends CustomPainter {
  final Color c;
  _PinTip(this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width / 2, s.height)
      ..close();
    canvas.drawPath(p, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_PinTip o) => o.c != c;
}
