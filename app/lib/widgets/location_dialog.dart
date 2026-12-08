// Mise à jour de la position du donneur.

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui.dart';
import '../models/models.dart';
import '../models/protocol_helpers.dart';
import '../state/session.dart';
import 'pickers.dart';

Future<bool> showDonorLocationDialog(
  BuildContext context,
  SessionController session, {
  DonorProfile? donor,
}) async {
  final initial = donor ?? session.donor;
  final latController = TextEditingController(
    text: (initial?.lat ?? 3.8667).toStringAsFixed(4),
  );
  final lngController = TextEditingController(
    text: (initial?.lng ?? 11.5167).toStringAsFixed(4),
  );
  final cityController = TextEditingController(
    text: initial?.city ?? 'Yaoundé',
  );
  String? error;
  bool busy = false;

  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          Future<void> save() async {
            final lat = double.tryParse(
              latController.text.replaceAll(',', '.'),
            );
            final lng = double.tryParse(
              lngController.text.replaceAll(',', '.'),
            );
            if (lat == null || lng == null || (lat == 0 && lng == 0)) {
              setState(() => error = 'Coordonnées invalides.');
              return;
            }
            setState(() {
              busy = true;
              error = null;
            });
            try {
              await session.api('donor_set_location', <String, dynamic>{
                'lat': lat,
                'lng': lng,
                'city': cityController.text.trim(),
              });
              await session.refreshProfile();
              if (dialogContext.mounted) {
                showAppMessage(context, 'Position mise à jour.');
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
                Icon(Icons.my_location, color: hemoraRed),
                SizedBox(width: 10),
                Expanded(child: Text('Ma position')),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Le moteur d’alerte utilise votre position pour calculer la '
                    'distance aux hôpitaux. Choisissez votre ville ou saisissez '
                    'les coordonnées exactes.',
                    style: TextStyle(fontSize: 12.5, height: 1.45),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: cityPresets.map((CityPreset city) {
                      final selected = cityController.text == city.name;
                      return ChoiceChip(
                        label: Text(city.name),
                        selected: selected,
                        onSelected: busy
                            ? null
                            : (_) => setState(() {
                                cityController.text = city.name;
                                latController.text = city.lat.toStringAsFixed(
                                  4,
                                );
                                lngController.text = city.lng.toStringAsFixed(
                                  4,
                                );
                              }),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: cityController,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'Ville / quartier',
                      prefixIcon: Icon(Icons.location_city_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: latController,
                          enabled: !busy,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Latitude',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: lngController,
                          enabled: !busy,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Longitude',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (error != null) ...<Widget>[
                    const SizedBox(height: 10),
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
                child: const Text('Annuler'),
              ),
              FilledButton.icon(
                onPressed: busy ? null : save,
                icon: const Icon(Icons.check),
                label: Text(busy ? 'Enregistrement…' : 'Enregistrer'),
              ),
            ],
          );
        },
      );
    },
  );
  latController.dispose();
  lngController.dispose();
  cityController.dispose();
  return result ?? false;
}

/// Carte compacte affichant la position et un bouton de mise à jour.
class DonorLocationLine extends StatelessWidget {
  const DonorLocationLine({
    super.key,
    required this.donor,
    required this.onEdit,
  });

  final DonorProfile donor;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final lat = number(donor.lat);
    final lng = number(donor.lng);
    return Row(
      children: <Widget>[
        const Icon(Icons.place_outlined, size: 16, color: Color(0xFF7A6C66)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${donor.city.isEmpty ? 'Position' : donor.city} '
            '(${coordinates(lat, lng)})',
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF7A6C66)),
          ),
        ),
        TextButton(
          onPressed: onEdit,
          child: const Text('Modifier', style: TextStyle(fontSize: 11.5)),
        ),
      ],
    );
  }
}
