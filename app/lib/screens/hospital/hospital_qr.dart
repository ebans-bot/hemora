// QR code d'abonnement du centre.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';

class HospitalQRScreen extends StatefulWidget {
  const HospitalQRScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalQRScreen> createState() => _HospitalQRScreenState();
}

class _HospitalQRScreenState extends State<HospitalQRScreen> {
  String _token = '';
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.session.api('staff_qr_get');
      if (!mounted) return;
      setState(() {
        _token = str(data['token']);
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorText(error);
      });
    }
  }

  Future<void> _rotate() async {
    final ok = await confirmAction(
      context,
      title: 'Renouveler le QR',
      message:
          'L’ancien jeton ne fonctionnera plus. Les donneurs déjà abonnés ne '
          'sont pas désabonnés.',
      confirmLabel: 'Renouveler',
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final data = await widget.session.api('staff_qr_rotate');
      if (!mounted) return;
      setState(() {
        _token = str(data['token']);
        _busy = false;
      });
      showAppMessage(context, 'Nouveau jeton généré.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppMessage(context, errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR du centre')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: <Widget>[
          const HeroHeader(
            title: 'Rejoindre le centre',
            subtitle: 'Affichez ce code à l’accueil : les donneurs s’abonnent en le scannant.',
            icon: Icons.qr_code_2,
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            ErrorRetry(error: _error!, onRetry: _load)
          else
            AppCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: hemoraLine),
                    ),
                    child: QrImageView(
                      data: _token,
                      version: QrVersions.auto,
                      size: 220,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: hemoraInk,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: hemoraInk,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'JETON DU CENTRE',
                    style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF8D7E77),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    _token,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _token));
                            showAppMessage(context, 'Jeton copié.');
                          },
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Copier'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _rotate,
                          icon: const Icon(Icons.autorenew, size: 18),
                          label: const Text('Renouveler'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          const InfoBanner(
            message:
                'Le QR ne contient qu’un jeton technique : aucune donnée '
                'personnelle et aucun résultat médical.',
            color: hemoraBlue,
            icon: Icons.shield_outlined,
            title: 'Confidentialité',
          ),
        ],
      ),
    );
  }
}
