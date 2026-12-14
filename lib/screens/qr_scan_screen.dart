import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme.dart';
import '../widgets.dart';

/// Opens the camera and returns the first HUNT QR it sees. The QR can also
/// be read from a photo in the gallery (a screenshot of the host's code).
/// Catch QR: HUNT|<game code>|<hider uid>|<catch code>. Join QR: HUNTJOIN|<code>.
class QrScanScreen extends StatefulWidget {
  final String prefix;
  final String hint;
  const QrScanScreen({super.key, this.prefix = 'HUNT|', this.hint = 'Point at the QR on the hider\'s phone'});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> with SingleTickerProviderStateMixin {
  final ctrl = MobileScannerController();
  late final AnimationController laser = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat(reverse: true);
  bool done = false;
  bool reading = false;
  bool torch = false;

  @override
  void dispose() {
    laser.dispose();
    ctrl.dispose();
    super.dispose();
  }

  /// Returns true when a HUNT code was found (and closes the screen).
  bool handle(BarcodeCapture cap) {
    if (done) return true;
    for (final b in cap.barcodes) {
      final v = b.rawValue ?? '';
      if (v.startsWith(widget.prefix)) {
        done = true;
        HapticFeedback.heavyImpact();
        Navigator.pop(context, v);
        return true;
      }
    }
    return false;
  }

  Future<void> fromGallery() async {
    if (reading) return;
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    setState(() => reading = true);
    var found = false;
    try {
      final dynamic res = await ctrl.analyzeImage(file.path);
      if (res is BarcodeCapture) found = handle(res);
      if (!found && res == true) {
        // Older scanner versions report the result through onDetect.
        await Future.delayed(const Duration(milliseconds: 600));
        found = done;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => reading = false);
    if (!found && !done) {
      toast(context, widget.prefix == 'HUNTJOIN|'
          ? 'No HUNT game QR in that photo. Try a clear screenshot of the host\'s QR.'
          : 'No HUNT catch QR in that photo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final join = widget.prefix == 'HUNTJOIN|';
    return Theme(
      data: darkHuntTheme(),
      child: Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          title: Text(join ? 'Scan to join' : 'Scan catch QR', style: const TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            IconButton(
              tooltip: 'Torch',
              icon: Icon(torch ? Icons.flashlight_on : Icons.flashlight_off),
              onPressed: () {
                setState(() => torch = !torch);
                ctrl.toggleTorch();
              },
            ),
          ],
        ),
        body: LayoutBuilder(builder: (context, box) {
          final win = (box.maxWidth * 0.7).clamp(200.0, 300.0);
          final rect = Rect.fromCenter(center: Offset(box.maxWidth / 2, box.maxHeight * 0.44), width: win, height: win);
          return Stack(children: [
            Positioned.fill(child: MobileScanner(controller: ctrl, onDetect: (cap) => handle(cap))),
            // dark frame with a clear window
            Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Frame(rect)))),
            // moving laser line
            AnimatedBuilder(
              animation: laser,
              builder: (_, __) => Positioned(
                left: rect.left + 14,
                width: rect.width - 28,
                top: rect.top + 14 + (rect.height - 28) * Curves.easeInOut.transform(laser.value),
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    color: DarkColors.hunter,
                    boxShadow: [BoxShadow(color: DarkColors.hunter.withOpacity(0.8), blurRadius: 14)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: rect.bottom + 24,
              child: Text(widget.hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: MediaQuery.of(context).padding.bottom + 28,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  height: 54,
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white.withOpacity(0.08),
                      side: BorderSide(color: Colors.white.withOpacity(0.35)),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(fontFamily: huntFont, fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                    onPressed: reading ? null : fromGallery,
                    icon: reading
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.photo_library_outlined),
                    label: Text(reading ? 'Reading photo...' : 'Upload from gallery'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(join ? 'Got the code as a screenshot? Upload it here.' : 'Got a photo of their QR? Upload it here.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withOpacity(0.6), fontWeight: FontWeight.w600)),
              ]),
            ),
          ]);
        }),
      ),
    );
  }
}

class _Frame extends CustomPainter {
  final Rect r;
  _Frame(this.r);

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(26));
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rr);
    canvas.drawPath(shade, Paint()..color = Colors.black.withOpacity(0.62));
    // corner brackets
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 34.0, c = 26.0;
    void corner(Offset o, double sx, double sy) {
      final path = Path()
        ..moveTo(o.dx, o.dy + sy * l)
        ..lineTo(o.dx, o.dy + sy * c)
        ..arcToPoint(Offset(o.dx + sx * c, o.dy), radius: const Radius.circular(c), clockwise: sx * sy > 0)
        ..lineTo(o.dx + sx * l, o.dy);
      canvas.drawPath(path, p);
    }

    corner(r.topLeft, 1, 1);
    corner(r.topRight, -1, 1);
    corner(r.bottomLeft, 1, -1);
    corner(r.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(_Frame o) => o.r != r;
}
