// Abonnement à un hôpital par jeton QR.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/ui.dart';
import '../state/session.dart';
import 'qr_scanner_page.dart';

Future<bool> showSubscribeDialog(
  BuildContext context,
  SessionController session,
) async {
  final controller = TextEditingController();
  String? error;
  bool busy = false;
  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          Future<void> subscribe() async {
            final token = controller.text.trim();
            if (token.isEmpty) {
              setState(() => error = 'Saisissez le jeton affiché sur le QR.');
              return;
            }
            setState(() {
              busy = true;
              error = null;
            });
            try {
              final data = await session.api(
                'subscription_qr',
                <String, dynamic>{'token': token},
              );
              final hospital = data['hospital'] is Map
                  ? (data['hospital'] as Map)['name']?.toString() ?? 'le centre'
                  : 'le centre';
              if (context.mounted) {
                showAppMessage(context, 'Abonnement confirmé à $hospital.');
                Navigator.pop(dialogContext, true);
              }
            } catch (e) {
              if (context.mounted) {
                setState(() {
                  busy = false;
                  error = errorText(e);
                });
              }
            }
          }

          return AlertDialog(
            title: const Row(
              children: <Widget>[
                Icon(Icons.qr_code_2, color: hemoraRed),
                SizedBox(width: 10),
                Expanded(child: Text('Rejoindre un centre')),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Scannez le QR code affiché à l’accueil du centre de santé, '
                    'puis saisissez le jeton ci-dessous. Le QR ne contient aucune '
                    'donnée personnelle.',
                    style: TextStyle(fontSize: 12.5, height: 1.45),
                  ),
                  if (qrScanningSupported) ...<Widget>[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                final String? code = await Navigator.of(
                                  context,
                                ).push<String>(
                                  MaterialPageRoute<String>(
                                    builder: (_) => const QrScannerPage(),
                                  ),
                                );
                                if (code == null) return;
                                final String token = extractQrToken(code);
                                if (token.isEmpty) {
                                  setState(
                                    () => error =
                                        'QR illisible : saisissez le jeton du centre.',
                                  );
                                  return;
                                }
                                controller.text = token;
                                await subscribe();
                              },
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Scanner le QR du centre'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: controller,
                    enabled: !busy,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Jeton du centre',
                      hintText: 'HEM-…',
                      prefixIcon: Icon(Icons.qr_code_2),
                    ),
                    onSubmitted: (_) => subscribe(),
                  ),
                  if (error != null) ...<Widget>[
                    const SizedBox(height: 12),
                    InfoBanner(
                      message: error!,
                      color: hemoraRed,
                      icon: Icons.error_outline,
                    ),
                  ],
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: busy
                    ? null
                    : () => Navigator.pop(dialogContext, false),
                child: const Text('Fermer'),
              ),
              FilledButton.icon(
                onPressed: busy ? null : subscribe,
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.link),
                label: const Text('S’abonner'),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
  return result ?? false;
}

/// Petit retour haptique silencieux sur les plateformes qui le supportent.
class InstrumentHaptic {
  static void light() {
    try {
      HapticFeedback.selectionClick();
    } catch (_) {}
  }
}
