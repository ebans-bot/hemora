// Scanner de QR code des centres de santé (Android et iOS).
//
// Le QR d'un centre ne contient qu'un jeton technique (`HEM-0001-…`) : le
// scanner se contente de le lire, l'abonnement reste une requête au serveur.
// Sur Windows/Linux et sur le web la caméra n'est pas exposée par le plugin :
// l'écran d'abonnement garde alors la saisie manuelle du jeton.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/theme.dart';

/// Vrai sur les plateformes où le scanner caméra est disponible.
bool get qrScanningSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Extrait le jeton d'un contenu de QR : jeton brut ou lien contenant
/// `token=…`.
///
/// La casse est conservée : le serveur compare le jeton tel qu'il a été
/// généré (`HEM-0001-a3f9…`, hexadécimal en minuscules).
String extractQrToken(String raw) {
  String text = raw.trim();
  if (text.isEmpty) return '';
  final int marker = text.toLowerCase().indexOf('token=');
  if (marker >= 0) {
    text = text.substring(marker + 'token='.length);
    final int cut = text.indexOf(RegExp(r'[&#?\s]'));
    if (cut >= 0) text = text.substring(0, cut);
    try {
      text = Uri.decodeComponent(text).trim();
    } catch (_) {
      // Contenu mal encodé : on garde la valeur brute.
    }
  }
  if (text.isEmpty) return '';
  final Match? match = RegExp(r'HEM-[0-9A-Za-z_-]+').firstMatch(text);
  return match?.group(0) ?? text;
}

/// Écran plein de lecture du QR : renvoie le contenu brut par `Navigator.pop`.
class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
  );

  bool _handled = false;
  bool _torch = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final Barcode barcode in capture.barcodes) {
      final String? value = barcode.rawValue;
      if (value == null || value.trim().isEmpty) continue;
      _handled = true;
      Navigator.of(context).pop(value);
      return;
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (mounted) setState(() => _torch = !_torch);
    } catch (_) {
      // Torche indisponible sur cet appareil : on ignore.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Scanner le QR du centre'),
        actions: <Widget>[
          IconButton(
            tooltip: _torch ? 'Éteindre la torche' : 'Allumer la torche',
            onPressed: _toggleTorch,
            icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder:
                (BuildContext context, MobileScannerException exception) {
                  return _ScannerMessage(
                    icon: Icons.no_photography_outlined,
                    title: 'Caméra indisponible',
                    message:
                        'Autorisez l’accès à la caméra dans les réglages du '
                        'téléphone, ou saisissez le jeton du centre à la main.',
                  );
                },
          ),
          // Cadre de visée : le QR du centre tient dans ce carré.
          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: hemoraRed, width: 3),
                ),
              ),
            ),
          ),
          const Align(
            alignment: Alignment(0, 0.72),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'Visez le QR code affiché à l’accueil du centre de santé.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScannerMessage extends StatelessWidget {
  const _ScannerMessage({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, color: Colors.white70, size: 42),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Saisir le jeton'),
          ),
        ],
      ),
    );
  }
}
