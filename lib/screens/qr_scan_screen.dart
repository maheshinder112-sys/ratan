import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme.dart';

/// Opens the camera and returns the first HUNT catch QR it sees.
/// The QR text looks like HUNT|<game code>|<hider uid>|<catch code>.
class QrScanScreen extends StatefulWidget {
  final String prefix;
  final String hint;
  const QrScanScreen({super.key, this.prefix = 'HUNT|', this.hint = 'Point at the QR on the hider\'s phone'});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  bool done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan catch QR')),
      body: Stack(children: [
        MobileScanner(
          onDetect: (cap) {
            if (done) return;
            for (final b in cap.barcodes) {
              final v = b.rawValue ?? '';
              if (v.startsWith(widget.prefix)) {
                done = true;
                Navigator.pop(context, v);
                return;
              }
            }
          },
        ),
        Center(
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: HuntColors.text, width: 2),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 60,
          child: Text(widget.hint, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
        ),
      ]),
    );
  }
}
