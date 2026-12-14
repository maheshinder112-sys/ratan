import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../prefs.dart';
import '../seasons.dart';
import '../theme.dart';
import '../widgets.dart';

class RoundShare {
  final String name;
  final String role; // Hunter / Hider / Crew / Imposter
  final String headline; // e.g. "Survived 25:00"
  final double distM;
  final int timeMs;
  final double topKmh;
  final List<Offset> trail; // lat/lng as (lng, lat)
  const RoundShare(this.name, this.role, this.headline, this.distM, this.timeMs, this.topKmh, this.trail);
}

String clockText(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Bottom sheet with a shareable round card (image) and share buttons.
Future<void> openShareRound(BuildContext context, RoundShare r) {
  final key = GlobalKey();
  Future<Uint8List?> grab() async {
    try {
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 3);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  final text = '${r.name} · ${r.role} · ${r.headline}. ${distText(r.distM)} moved, top speed '
      '${r.topKmh.toStringAsFixed(1)} km/h. Play HUNT with me!';

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: HuntColors.bg,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(
                child: Text('Share this round', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 8),
          RepaintBoundary(key: key, child: _RoundCard(r)),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _round(Icons.copy, 'Copy text', () {
              Clipboard.setData(ClipboardData(text: text));
              toast(ctx, 'Copied');
            }),
            _round(Icons.download_outlined, 'Save image', () async {
              final bytes = await grab();
              if (bytes == null) return;
              await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'image/png', name: 'hunt-round.png')],
                  text: 'Save to your gallery');
            }),
            _round(Icons.share_outlined, 'More', () => Share.share(text)),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: () async {
                final bytes = await grab();
                if (bytes == null) {
                  await Share.share(text);
                  return;
                }
                await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'image/png', name: 'hunt-round.png')],
                    text: text);
              },
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Share to Stories'),
            ),
          ),
        ]),
      ),
    ),
  );
}

Widget _round(IconData i, String label, VoidCallback onTap) => GestureDetector(
      onTap: onTap,
      child: Column(children: [
        Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(color: HuntColors.surface, shape: BoxShape.circle),
          child: Icon(i),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
      ]),
    );

class _RoundCard extends StatelessWidget {
  final RoundShare r;
  const _RoundCard(this.r);

  @override
  Widget build(BuildContext context) {
    final s = currentSeason;
    final now = DateTime.now();
    Widget stat(String v, String unit, String l) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: v, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
              TextSpan(text: unit, style: TextStyle(fontSize: 12, color: s.a, fontWeight: FontWeight.w700)),
            ])),
            Text(l, style: const TextStyle(color: Colors.white60, fontSize: 11)),
          ]),
        );
    final d = Prefs.useMiles ? r.distM / 1609.34 : r.distM / 1000;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(const Color(0xFF111114), s.a, 0.35)!, const Color(0xFF0B0B0D), Color.lerp(const Color(0xFF111114), s.b, 0.25)!],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
          aspectRatio: 1.15,
          child: Container(
            decoration: BoxDecoration(color: Colors.black.withOpacity(0.25), borderRadius: BorderRadius.circular(18)),
            child: CustomPaint(painter: _TrailPainter(r.trail, s.a)),
          ),
        ),
        const SizedBox(height: 14),
        Text('${r.name} · ${r.role} · ${now.day}/${now.month}',
            style: TextStyle(color: s.a, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(r.headline, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, height: 1.1)),
        const SizedBox(height: 14),
        Row(children: [
          stat(d.toStringAsFixed(1), Prefs.useMiles ? ' mi' : ' km', 'moved'),
          stat(clockText(r.timeMs), '', 'in the round'),
          stat(r.topKmh.toStringAsFixed(1), ' km/h', 'top speed'),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Text(s.name, style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w600)),
          const Spacer(),
          const Text('HUNT', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 5)),
        ]),
      ]),
    );
  }
}

class _TrailPainter extends CustomPainter {
  final List<Offset> pts;
  final Color c;
  _TrailPainter(this.pts, this.c);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.shortestSide * 0.42;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white24;
    canvas.drawCircle(centre, r, ring);
    // dashed inner ring
    const dashes = 48;
    for (var i = 0; i < dashes; i += 2) {
      canvas.drawArc(Rect.fromCircle(center: centre, radius: r * 0.66), i * 2 * pi / dashes, pi / dashes, false, ring);
    }
    if (pts.length < 2) {
      final tp = TextPainter(
        text: const TextSpan(text: 'Route shows after a few pings', style: TextStyle(color: Colors.white54, fontSize: 12)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, centre - Offset(tp.width / 2, tp.height / 2));
      return;
    }
    var minX = pts.first.dx, maxX = minX, minY = pts.first.dy, maxY = minY;
    for (final p in pts) {
      minX = min(minX, p.dx);
      maxX = max(maxX, p.dx);
      minY = min(minY, p.dy);
      maxY = max(maxY, p.dy);
    }
    final midLat = (minY + maxY) / 2;
    final kx = cos(midLat * pi / 180);
    final w = max((maxX - minX) * kx, 1e-6), h = max(maxY - minY, 1e-6);
    final scale = (r * 1.6) / max(w, h);
    Offset map(Offset p) => Offset(
          centre.dx + ((p.dx - (minX + maxX) / 2) * kx) * scale,
          centre.dy - (p.dy - (minY + maxY) / 2) * scale,
        );
    final path = Path()..moveTo(map(pts.first).dx, map(pts.first).dy);
    for (final p in pts.skip(1)) {
      final q = map(p);
      path.lineTo(q.dx, q.dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white);
    final end = map(pts.last);
    canvas.drawCircle(end, 7, Paint()..color = c);
    canvas.drawCircle(
        end,
        7,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Colors.white);
    canvas.drawCircle(map(pts.first), 4, Paint()..color = Colors.white70);
  }

  @override
  bool shouldRepaint(_TrailPainter o) => o.pts != pts;
}
