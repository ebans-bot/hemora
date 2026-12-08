// Création d'une demande de sang : acte hospitalier, réservé au centre de santé
// (docs/modifications-v2.md, D2). Le client propose, il ne demande pas.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/pickers.dart';

Future<BloodRequest?> showRequestCreateDialog(
  BuildContext context,
  SessionController session,
) async {
  final result = await showDialog<BloodRequest>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) => _RequestCreateDialog(session: session),
  );
  return result;
}

class _RequestCreateDialog extends StatefulWidget {
  const _RequestCreateDialog({required this.session});

  final SessionController session;

  @override
  State<_RequestCreateDialog> createState() => _RequestCreateDialogState();
}

class _RequestCreateDialogState extends State<_RequestCreateDialog> {
  final TextEditingController _note = TextEditingController();
  final TextEditingController _patientName = TextEditingController();
  List<DonorProfile> _subscribers = <DonorProfile>[];
  String? _patientId;
  String _group = 'O';
  String _rh = '-';
  String _urgency = 'urgent';
  int _units = 2;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSubscribers();
  }

  // Les abonnés du centre servent de patients rattachables : la demande leur
  // reste accessible depuis leur espace.
  Future<void> _loadSubscribers() async {
    try {
      final data = await widget.session.api('staff_subscribers');
      final donors = asMapList(data['donors'])
          .map(DonorProfile.fromJson)
          .toList();
      if (!mounted) return;
      setState(() => _subscribers = donors);
    } catch (_) {
      // La saisie libre du nom reste disponible si la liste échoue.
    }
  }

  @override
  void dispose() {
    _note.dispose();
    _patientName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.session.api('request_create', <String, dynamic>{
        'blood_group': _group,
        'rh': _rh,
        'units': _units,
        'urgency': _urgency,
        'note': _note.text.trim(),
        'patient_name': _patientName.text.trim(),
        if (_patientId != null && _patientId!.isNotEmpty)
          'patient_id': _patientId,
      });
      final request = BloodRequest.fromJson(asMap(data['request']));
      if (!mounted) return;
      Navigator.pop(context, request);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: <Widget>[
          Icon(Icons.bloodtype_outlined, color: hemoraRed),
          SizedBox(width: 10),
          Expanded(child: Text('Nouvelle demande de sang')),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Le moteur alertera d’abord les donneurs compatibles les plus '
                'proches, puis élargira progressivement le rayon.',
                style: TextStyle(fontSize: 12, height: 1.45),
              ),
              if (_subscribers.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _patientId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Patient abonné (facultatif)',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  items: _subscribers
                      .map(
                        (DonorProfile donor) => DropdownMenuItem<String>(
                          value: donor.userId,
                          child: Text(
                            donor.fullName.isEmpty
                                ? donor.userId
                                : donor.fullName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _busy
                      ? null
                      : (String? value) => setState(() {
                          _patientId = value;
                          if (value != null && _patientName.text.trim().isEmpty) {
                            final match = _subscribers.where(
                              (DonorProfile donor) => donor.userId == value,
                            );
                            if (match.isNotEmpty) {
                              _patientName.text = match.first.fullName;
                            }
                          }
                        }),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _patientName,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Patient (facultatif)',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Groupe sanguin recherché',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B5F5A),
                ),
              ),
              const SizedBox(height: 6),
              BloodGroupSelector(
                group: _group,
                rh: _rh,
                enabled: !_busy,
                onGroupChanged: (String value) =>
                    setState(() => _group = value),
                onRhChanged: (String value) => setState(() => _rh = value),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Nombre de poches',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B5F5A),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _busy || _units <= 1
                        ? null
                        : () => setState(() => _units--),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    '$_units',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  IconButton(
                    onPressed: _busy || _units >= 20
                        ? null
                        : () => setState(() => _units++),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Degré d’urgence',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B5F5A),
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'critical',
                    label: Text('Critique'),
                    icon: Icon(Icons.priority_high, size: 16),
                  ),
                  ButtonSegment<String>(value: 'urgent', label: Text('Urgent')),
                  ButtonSegment<String>(
                    value: 'planned',
                    label: Text('Planifié'),
                  ),
                ],
                selected: <String>{_urgency},
                showSelectedIcon: false,
                onSelectionChanged: _busy
                    ? null
                    : (Set<String> values) =>
                          setState(() => _urgency = values.first),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _note,
                enabled: !_busy,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Précisions (facultatif)',
                  hintText: 'Service, groupe déjà connu, contexte…',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                InfoBanner(
                  message: _error!,
                  color: hemoraRed,
                  icon: Icons.error_outline,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _submit,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.campaign_outlined),
          label: Text(_busy ? 'Envoi…' : 'Lancer l’alerte'),
        ),
      ],
    );
  }
}
