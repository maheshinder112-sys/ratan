import 'prefs.dart';
import 'package:flutter/services.dart';
import 'dart:ui' show ImageFilter;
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
      content: Text(msg, style: TextStyle(fontSize: 16, height: 1.4)),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('OK'))],
    ),
  ).then((_) {
    if (id == _toastId) _toastOpen = false;
  });
  Future.delayed(Duration(milliseconds: 2600), () {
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
      child: Padding(padding: EdgeInsets.fromLTRB(24, 24, 24, 12), child: body(ctx)),
    ),
  );
}

class Segmented extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<Color>? activeColors;
  Segmented(
      {super.key, required this.labels, required this.index, required this.onChanged, this.activeColors});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(4),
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
                        fontWeight: FontWeight.w700,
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
    if (plan != 'pro' && plan != 'vip') return SizedBox.shrink();
    final vip = plan == 'vip';
    return Container(
      margin: EdgeInsets.only(left: 6),
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
            padding: EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: HuntColors.line),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 22),
                SizedBox(height: 4),
                Text('$label · $count',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: HuntColors.muted)),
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
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text('OK')),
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
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('OK')),
      ],
    ),
  );
  return r == true;
}

/// Red warning dialog (for things like leaving a running game).
Future<bool> confirmDanger(BuildContext context,
    {required String title, required String body, required String yes, String no = 'Stay'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: HuntColors.danger, size: 40),
      title: Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900)),
      content: Text(body, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600, height: 1.4)),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ElevatedButton(onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
          SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(yes, style: TextStyle(color: HuntColors.danger, fontWeight: FontWeight.w900)),
          ),
        ]),
      ],
    ),
  );
  return r == true;
}

/// Map marker shaped like a map location pin, with the player's avatar inside
/// and a name tag above. Use with Marker(alignment: Alignment.topCenter,
/// width: MapPin.width, height: MapPin.h(size)).
class MapPin extends StatelessWidget {
  final String name;
  final String? photo;
  final String? sub;
  final Color? ring0;
  Color get ring => ring0 ?? HuntColors.hunter;
  final bool faded;
  final bool glow;
  final double size;
  const MapPin({
    super.key,
    required this.name,
    this.photo,
    this.sub,
    Color? ring,
    this.faded = false,
    this.glow = false,
    this.size = 40,
  }) : ring0 = ring;

  static const width = 170.0;
  static double h(double size) => size * 1.3 + 24;

  /// Avatars that have a sticker version: the pin takes the animal's shape.
  static const shapes = {
    'fox', 'wolf', 'owl', 'cat', 'bear', 'panda', 'eagle', 'ninja', 'ghost', 'robot', 'frog', 'penguin',
    'monkey', 'koala', 'alien', 'rabbit', 'tiger', 'dragon', 'phantom', 'king', 'lion', 'unicorn', 'trex', 'shark',
  };

  /// The sticker id for [photo] ('asset:wolf' -> 'wolf'), or null.
  static String? shapeOf(String? photo) {
    if (photo == null || !photo.startsWith('asset:')) return null;
    final id = photo.substring(6);
    return shapes.contains(id) ? id : null;
  }

  Widget _label(Color r) => Container(
        constraints: const BoxConstraints(maxWidth: width),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: Colors.black.withOpacity(0.82), borderRadius: BorderRadius.circular(8)),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: name, style: const TextStyle(fontWeight: FontWeight.w800)),
            if (sub != null)
              TextSpan(
                  text: '  $sub',
                  style: TextStyle(color: r == HuntColors.danger ? const Color(0xFFFF8A93) : const Color(0xFFB8B8BE))),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: Colors.white),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final initials = name.isEmpty ? '?' : name.trim().split(RegExp(r'\s+')).map((w) => w[0]).take(2).join().toUpperCase();
    final r = ring;
    final shape = shapeOf(photo);
    final Widget pin;
    if (shape != null) {
      // Sticker in the avatar's own shape, outlined in the team colour,
      // with a small pointer underneath that marks the exact spot.
      final s = size * 1.12;
      pin = SizedBox(
        width: s,
        height: size * 1.3,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          Positioned(
            bottom: 0,
            child: CustomPaint(size: Size(size * 0.42, size * 0.42), painter: _Pointer(r)),
          ),
          if (glow)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
              child: Image.asset('assets/shapes/${shape}_m.png',
                  width: s, height: s, color: r.withOpacity(0.9), colorBlendMode: BlendMode.srcIn),
            ),
          Transform.translate(
            offset: const Offset(0, 2),
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
              child: Image.asset('assets/shapes/${shape}_m.png',
                  width: s, height: s, color: Colors.black.withOpacity(0.45), colorBlendMode: BlendMode.srcIn),
            ),
          ),
          Image.asset('assets/shapes/${shape}_m.png', width: s, height: s, color: r, colorBlendMode: BlendMode.srcIn),
          Image.asset('assets/shapes/$shape.png', width: s, height: s),
        ]),
      );
    } else {
      pin = SizedBox(
        width: size,
        height: size * 1.3,
        child: Stack(alignment: Alignment.topCenter, children: [
          CustomPaint(size: Size(size, size * 1.3), painter: _PinShape(r, glow)),
          Padding(
            padding: EdgeInsets.only(top: size * 0.09),
            child: Avatar(initials, photo: photo, size: size * 0.82, color: Colors.white, bg: const Color(0xFF2A2A30)),
          ),
        ]),
      );
    }
    return Opacity(
      opacity: faded ? 0.55 : 1,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _label(r),
        const SizedBox(height: 2),
        pin,
      ]),
    );
  }
}

/// Little pointer under a sticker pin: a small drop in the team colour
/// and a shadow dot exactly on the player's spot.
class _Pointer extends CustomPainter {
  final Color c;
  _Pointer(this.c);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    canvas.drawOval(Rect.fromCenter(center: Offset(w / 2, h - 2), width: w * 0.7, height: 5),
        Paint()..color = Colors.black.withOpacity(0.45)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    final path = Path()
      ..moveTo(w * 0.22, 0)
      ..lineTo(w * 0.78, 0)
      ..lineTo(w / 2, h - 2)
      ..close();
    canvas.drawPath(path, Paint()..color = c);
    canvas.drawCircle(Offset(w / 2, h - 2), 2.4, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_Pointer o) => o.c != c;
}

class _PinShape extends CustomPainter {
  final Color c;
  final bool glow;
  _PinShape(this.c, this.glow);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final r = w / 2;
    final path = Path()
      ..moveTo(w / 2, h)
      ..quadraticBezierTo(w * 0.18, h * 0.66, w * 0.06, r * 1.25)
      ..arcToPoint(Offset(w * 0.94, r * 1.25), radius: Radius.circular(r), largeArc: true)
      ..quadraticBezierTo(w * 0.82, h * 0.66, w / 2, h)
      ..close();
    if (glow) {
      canvas.drawPath(path, Paint()..color = c.withOpacity(0.55)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
    canvas.drawPath(path.shift(const Offset(0, 2)), Paint()..color = Colors.black.withOpacity(0.35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawPath(path, Paint()..color = c);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withOpacity(0.85));
  }

  @override
  bool shouldRepaint(_PinShape o) => o.c != c || o.glow != glow;
}

// ---------------------------------------------------------------- GLASS

/// Frosted glass panel. Used for things that float over the map, the tab
/// bar and bottom sheets. Falls back to a solid panel when the glass effect
/// is turned off in Settings (faster on older phones).
class Glass extends StatelessWidget {
  final Widget? child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius radius;
  final BoxBorder? border;
  final Color? tint;
  final double? width, height;
  final double blur;
  final double opacity;
  final AlignmentGeometry? alignment;
  final BoxShape shape;
  const Glass({
    super.key,
    this.child,
    this.padding,
    this.margin,
    this.radius = const BorderRadius.all(Radius.circular(18)),
    this.border,
    this.tint,
    this.width,
    this.height,
    this.blur = 16,
    this.opacity = 0.55,
    this.alignment,
    this.shape = BoxShape.rectangle,
  });

  @override
  Widget build(BuildContext context) {
    final on = Prefs.glass;
    final base = tint ?? HuntColors.surface;
    final circle = shape == BoxShape.circle;
    final edge = border ??
        Border.all(
            color: on
                ? (HuntColors.light ? Colors.black.withOpacity(0.10) : Colors.white.withOpacity(0.14))
                : HuntColors.line);
    final box = Container(
      width: width,
      height: height,
      padding: padding,
      alignment: alignment,
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: circle ? null : radius,
        border: edge,
        gradient: on
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(base, Colors.white, HuntColors.light ? 0.3 : 0.08)!
                      .withOpacity((HuntColors.light ? opacity + 0.25 : opacity + 0.12).clamp(0.0, 1.0)),
                  base.withOpacity((HuntColors.light ? opacity + 0.18 : opacity).clamp(0.0, 1.0)),
                ],
              )
            : null,
        color: on ? null : base,
      ),
      child: child,
    );
    final Widget out = on
        ? (circle
            ? ClipOval(child: BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: box))
            : ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: box)))
        : box;
    final shadowed = HuntColors.light
        ? DecoratedBox(
            decoration: BoxDecoration(
              shape: shape,
              borderRadius: circle ? null : radius,
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: out,
          )
        : out;
    return margin == null ? shadowed : Padding(padding: margin!, child: shadowed);
  }
}

/// Round glass button that floats over the map (same size as a small FAB).
class GlassFab extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final String? tooltip;
  final Object? heroTag;
  final Color? backgroundColor;
  const GlassFab({super.key, this.onPressed, required this.child, this.tooltip, this.heroTag, this.backgroundColor});

  @override
  Widget build(BuildContext context) {
    final b = GestureDetector(
      onTap: onPressed == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onPressed!();
            },
      child: Glass(
        width: 44,
        height: 44,
        shape: BoxShape.circle,
        alignment: Alignment.center,
        opacity: 0.5,
        child: IconTheme.merge(data: IconThemeData(size: 22), child: child),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}

/// A bottom sheet with a frosted glass background.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (ctx) => Glass(
      radius: BorderRadius.vertical(top: Radius.circular(26)),
      tint: HuntColors.bg,
      opacity: 0.78,
      blur: 22,
      child: Material(type: MaterialType.transparency, child: builder(ctx)),
    ),
  );
}
