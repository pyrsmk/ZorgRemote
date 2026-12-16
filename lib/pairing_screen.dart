import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'protocol.dart';
import 'session.dart';

Future<void> scanPairing(BuildContext context) async {
  final session = ZorgScope.of(context);
  final pairing = await Navigator.of(context)
      .push<Pairing>(MaterialPageRoute(builder: (_) => const PairingScreen()));
  if (pairing != null) session.pair(pairing);
}

class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _scanner = MobileScannerController(formats: [BarcodeFormat.qrCode]);
  bool _done = false;

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  void _detect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final pairing = Pairing.fromQrCode(barcode.rawValue ?? '');
      if (pairing != null) {
        _done = true;
        Navigator.of(context).pop(pairing);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan the QR code of Zorg')),
      body: MobileScanner(controller: _scanner, onDetect: _detect),
    );
  }
}
