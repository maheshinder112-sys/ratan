import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'theme.dart';

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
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
        color: vip ? const Color(0xFF3A2E0E) : HuntColors.raised,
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
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: HuntColors.surface,
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: keyboard,
        decoration: InputDecoration(hintText: hint),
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
      backgroundColor: HuntColors.surface,
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
      ],
    ),
  );
  return r == true;
}
