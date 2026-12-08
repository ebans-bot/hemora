// Sélecteurs et dialogues réutilisés par les formulaires.

import 'package:flutter/material.dart';

import '../core/theme.dart';

class CityPreset {
  const CityPreset(this.name, this.lat, this.lng);

  final String name;
  final double lat;
  final double lng;
}

/// Villes proposées comme point de départ (coordonnées approximatives).
const List<CityPreset> cityPresets = <CityPreset>[
  CityPreset('Yaoundé', 3.8667, 11.5167),
  CityPreset('Douala', 4.0511, 9.7679),
  CityPreset('Bafoussam', 5.4781, 10.4176),
  CityPreset('Garoua', 9.3017, 13.3921),
  CityPreset('Kousséri', 12.0769, 15.0306),
  CityPreset('Bertoua', 4.5771, 13.6846),
  CityPreset('Ngaoundéré', 7.3167, 13.5833),
];

class BloodGroupSelector extends StatelessWidget {
  const BloodGroupSelector({
    super.key,
    required this.group,
    required this.rh,
    required this.onGroupChanged,
    required this.onRhChanged,
    this.enabled = true,
  });

  final String group;
  final String rh;
  final ValueChanged<String> onGroupChanged;
  final ValueChanged<String> onRhChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <String>['O', 'A', 'B', 'AB'].map((String value) {
              final selected = value == group;
              return ChoiceChip(
                label: Text(value),
                selected: selected,
                onSelected: enabled ? (_) => onGroupChanged(value) : null,
                selectedColor: hemoraRed.withValues(alpha: 0.14),
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? hemoraRed : hemoraInk,
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(width: 8),
        SegmentedButton<String>(
          segments: const <ButtonSegment<String>>[
            ButtonSegment<String>(value: '+', label: Text('Rh +')),
            ButtonSegment<String>(value: '-', label: Text('Rh −')),
          ],
          selected: <String>{rh.isEmpty ? '+' : rh},
          onSelectionChanged: enabled
              ? (Set<String> values) => onRhChanged(values.first)
              : null,
          showSelectedIcon: false,
        ),
      ],
    );
  }
}

/// Ouvre un sélecteur de date puis d'heure. Retourne null si annulé.
Future<DateTime?> pickDateTime(
  BuildContext context, {
  DateTime? initial,
  DateTime? firstDate,
}) async {
  final now = DateTime.now();
  final start = initial ?? now.add(const Duration(days: 1));
  final date = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: firstDate ?? now,
    lastDate: now.add(const Duration(days: 365)),
    helpText: 'Choisir une date',
    cancelText: 'Annuler',
    confirmText: 'Valider',
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
    helpText: 'Choisir une heure',
    cancelText: 'Annuler',
    confirmText: 'Valider',
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Affiche un champ date/heure avec un bouton de sélection.
class DateTimeField extends StatelessWidget {
  const DateTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? firstDate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6B5F5A),
          ),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await pickDateTime(
              context,
              initial: value,
              firstDate: firstDate,
            );
            if (picked != null) onChanged(picked);
          },
          icon: const Icon(Icons.event_outlined),
          label: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              value == null
                  ? 'Choisir une date et une heure'
                  : '${value!.day.toString().padLeft(2, '0')}/'
                        '${value!.month.toString().padLeft(2, '0')}/'
                        '${value!.year} à '
                        '${value!.hour.toString().padLeft(2, '0')}:'
                        '${value!.minute.toString().padLeft(2, '0')}',
            ),
          ),
        ),
      ],
    );
  }
}
