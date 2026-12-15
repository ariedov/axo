import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../strings.dart';

/// The camera half of the parent-link scanner. Kept apart from the scan screen
/// so widget tests can swap it for a fake and never touch the platform camera.
class LinkQrCamera extends StatelessWidget {
  const LinkQrCamera({super.key, required this.onDetect});

  /// Raw text of a detected code, forwarded once per capture.
  final ValueChanged<String> onDetect;

  @override
  Widget build(BuildContext context) {
    return MobileScanner(
      fit: BoxFit.cover,
      onDetect: (capture) {
        for (final barcode in capture.barcodes) {
          final raw = barcode.rawValue;
          if (raw != null && raw.trim().isNotEmpty) {
            onDetect(raw);
            return;
          }
        }
      },
      errorBuilder: (context, error) => ColoredBox(
        color: const Color(0xFF000000),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              S.linkScanCameraBlocked,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFFFFFFF)),
            ),
          ),
        ),
      ),
    );
  }
}
