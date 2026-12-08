// Enregistrement d'un don et saisie des analyses de dépistage.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/pickers.dart';

const List<String> _testValues = <String>['négatif', 'positif', 'indéterminé'];

class _DonationsData {
  const _DonationsData({required this.donors, required this.appointments});

  final List<DonorProfile> donors;
  final List<Appointment> appointments;
}

class _RecordedDonation {
  _RecordedDonation({
    required this.id,
    required this.donorId,
    required this.donorName,
    required this.group,
    required this.rh,
    required this.recordedAt,
  });

  final String id;
  final String donorId;
  final String donorName;
  final String group;
  final String rh;
  final DateTime recordedAt;
  bool hasResult = false;
}

class HospitalDonationsScreen extends StatefulWidget {
  const HospitalDonationsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalDonationsScreen> createState() =>
      _HospitalDonationsScreenState();
}

class _HospitalDonationsScreenState extends State<HospitalDonationsScreen> {
  final TextEditingController _hemoglobin = TextEditingController(text: '13.5');
  final TextEditingController _notes = TextEditingController();

  late Future<_DonationsData> _future;
  final List<_RecordedDonation> _recorded = <_RecordedDonation>[];

  String? _donorId;
  String? _appointmentId;
  String _group = 'O';
  String _rh = '+';
  bool _savingDonation = false;
  String? _donationError;

  String? _selectedDonationId;
  String _hiv = 'négatif';
  String _hepatitisB = 'négatif';
  String _hepatitisC = 'négatif';
  String _syphilis = 'négatif';
  String _malaria = 'négatif';
  bool _savingResult = false;
  String? _resultError;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _hemoglobin.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<_DonationsData> _load() async {
    final results = await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        widget.session.api('staff_subscribers'),
        widget.session.api('appointment_list', <String, dynamic>{
          'scope': 'hospital',
        }),
      ],
    );
    final donors = asMapList(results[0]['donors'])
        .map(DonorProfile.fromJson)
        .toList();
    final appointments =
        asMapList(results[1]['appointments'])
            .map(Appointment.fromJson)
            .where(
              (Appointment a) =>
                  a.status == 'booked' || a.status == 'checked_in',
            )
            .toList()
          ..sort(
            (Appointment a, Appointment b) => (a.scheduledAt ?? DateTime(2000))
                .compareTo(b.scheduledAt ?? DateTime(2000)),
          );
    if (donors.isNotEmpty) {
      var stillPresent = false;
      for (final DonorProfile donor in donors) {
        if (donor.userId == _donorId) stillPresent = true;
      }
      if (!stillPresent) {
        _donorId = donors.first.userId;
        _group = donors.first.bloodGroup.isEmpty
            ? _group
            : donors.first.bloodGroup;
        _rh = donors.first.rh.isEmpty ? _rh : donors.first.rh;
      }
    }
    return _DonationsData(donors: donors, appointments: appointments);
  }

  DonorProfile? _donorById(_DonationsData data, String? id) {
    if (id == null) return null;
    for (final DonorProfile donor in data.donors) {
      if (donor.userId == id) return donor;
    }
    return null;
  }

  String _donorName(_DonationsData data, String id) {
    final donor = _donorById(data, id);
    if (donor == null || donor.fullName.isEmpty) return id;
    return donor.fullName;
  }

  void _selectAppointment(_DonationsData data, String? id) {
    if (id == null || id.isEmpty) {
      setState(() => _appointmentId = null);
      return;
    }
    Appointment? chosen;
    for (final Appointment appointment in data.appointments) {
      if (appointment.id == id) chosen = appointment;
    }
    final donor = _donorById(data, chosen?.donorId);
    setState(() {
      _appointmentId = id;
      if (chosen != null) _donorId = chosen.donorId;
      if (donor != null) {
        if (donor.bloodGroup.isNotEmpty) _group = donor.bloodGroup;
        if (donor.rh.isNotEmpty) _rh = donor.rh;
      }
    });
  }

  void _selectDonor(_DonationsData data, String? id) {
    final donor = _donorById(data, id);
    setState(() {
      _donorId = id;
      if (donor != null) {
        if (donor.bloodGroup.isNotEmpty) _group = donor.bloodGroup;
        if (donor.rh.isNotEmpty) _rh = donor.rh;
      }
      final appointmentId = _appointmentId;
      if (appointmentId != null) {
        for (final Appointment appointment in data.appointments) {
          if (appointment.id == appointmentId && appointment.donorId != id) {
            _appointmentId = null;
          }
        }
      }
    });
  }

  Future<void> _recordDonation(_DonationsData data) async {
    final donorId = _donorId;
    if (donorId == null || donorId.isEmpty) {
      setState(() => _donationError = 'Choisissez le donneur.');
      return;
    }
    setState(() {
      _savingDonation = true;
      _donationError = null;
    });
    try {
      final payload = <String, dynamic>{
        'donor_id': donorId,
        'blood_group': _group,
        'rh': _rh,
      };
      if (_appointmentId != null) {
        payload['appointment_id'] = _appointmentId;
      }
      final response = await widget.session.api('donation_record', payload);
      final donation = Donation.fromJson(asMap(response['donation']));
      if (!mounted) return;
      setState(() {
        _recorded.insert(
          0,
          _RecordedDonation(
            id: donation.id,
            donorId: donation.donorId,
            donorName: _donorName(data, donation.donorId),
            group: donation.bloodGroup.isEmpty ? _group : donation.bloodGroup,
            rh: donation.rh.isEmpty ? _rh : donation.rh,
            recordedAt: donation.donatedAt ?? DateTime.now(),
          ),
        );
        _selectedDonationId = donation.id;
        _savingDonation = false;
        _appointmentId = null;
      });
      showAppMessage(
        context,
        'Don enregistré. Vous pouvez maintenant saisir les analyses.',
      );
      setState(() => _future = _load());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingDonation = false;
        _donationError = errorText(error);
      });
    }
  }

  Future<void> _submitResults() async {
    _RecordedDonation? selected;
    for (final _RecordedDonation donation in _recorded) {
      if (donation.id == _selectedDonationId) selected = donation;
    }
    if (selected == null) {
      setState(() => _resultError = 'Sélectionnez un don enregistré.');
      return;
    }
    final hemoglobin = double.tryParse(
      _hemoglobin.text.trim().replaceAll(',', '.'),
    );
    if (hemoglobin == null || hemoglobin <= 0) {
      setState(() => _resultError = 'Taux d’hémoglobine invalide.');
      return;
    }
    setState(() {
      _savingResult = true;
      _resultError = null;
    });
    try {
      await widget.session.api('result_submit', <String, dynamic>{
        'donation_id': selected.id,
        'donor_id': selected.donorId,
        'hiv': _hiv,
        'hepatitis_b': _hepatitisB,
        'hepatitis_c': _hepatitisC,
        'syphilis': _syphilis,
        'malaria': _malaria,
        'hemoglobin': hemoglobin,
        'notes': _notes.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        selected!.hasResult = true;
        _savingResult = false;
        _notes.clear();
      });
      showAppMessage(
        context,
        'Analyses enregistrées. Le donneur est notifié en toute confidentialité.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savingResult = false;
        _resultError = errorText(error);
      });
    }
  }

  List<Widget> _header() => <Widget>[
    HeroHeader(
      title: 'Banque de sang',
      subtitle:
          widget.session.hospital?.name ??
          'Enregistrez un prélèvement puis ses analyses.',
      icon: Icons.science_outlined,
    ),
    const SizedBox(height: 12),
    const InfoBanner(
      message:
          'Les résultats sont confidentiels : seul le donneur peut les consulter, '
          'avec son mot de passe personnel.',
      color: hemoraBlue,
      icon: Icons.lock_outline,
    ),
  ];

  /// Les deux étapes de saisie : à gauche sur grand écran, au-dessus de la
  /// liste sur téléphone.
  List<Widget> _steps(_DonationsData data) => <Widget>[
    const SectionHeader(
      title: '1. Enregistrer un don',
      subtitle:
          'Associez le prélèvement à un rendez-vous ou à un donneur abonné.',
    ),
    AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DropdownButtonFormField<String>(
            initialValue: _appointmentId ?? '',
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Rendez-vous associé (facultatif)',
              prefixIcon: Icon(Icons.event_outlined),
            ),
            items: <DropdownMenuItem<String>>[
              const DropdownMenuItem<String>(
                value: '',
                child: Text('Aucun rendez-vous'),
              ),
              ...data.appointments.map(
                (Appointment appointment) => DropdownMenuItem<String>(
                  value: appointment.id,
                  child: Text(
                    '${frDateTime(appointment.scheduledAt)} · '
                    '${appointment.donorName}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: _savingDonation
                ? null
                : (String? value) => _selectAppointment(data, value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _donorId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Donneur',
              prefixIcon: Icon(Icons.person_outline),
            ),
            items: data.donors
                .map(
                  (DonorProfile donor) => DropdownMenuItem<String>(
                    value: donor.userId,
                    child: Text(
                      '${donor.fullName.isEmpty ? donor.userId : donor.fullName}'
                      ' · ${donor.group}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: _savingDonation
                ? null
                : (String? value) => _selectDonor(data, value),
          ),
          const SizedBox(height: 14),
          const Text(
            'Groupe prélevé',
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
            enabled: !_savingDonation,
            onGroupChanged: (String value) => setState(() => _group = value),
            onRhChanged: (String value) => setState(() => _rh = value),
          ),
          if (_donationError != null) ...<Widget>[
            const SizedBox(height: 10),
            InfoBanner(
              message: _donationError!,
              color: hemoraRed,
              icon: Icons.error_outline,
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _savingDonation
                  ? null
                  : () => _recordDonation(data),
              icon: _savingDonation
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.bloodtype_outlined),
              label: Text(
                _savingDonation ? 'Enregistrement…' : 'Enregistrer le don',
              ),
            ),
          ),
        ],
      ),
    ),
    const SectionHeader(
      title: '2. Saisir les analyses',
      subtitle: 'Sélectionnez un don enregistré pendant cette session.',
    ),
    if (_recorded.isEmpty)
      const InfoBanner(
        message:
            'Aucun don enregistré dans cette session. Enregistrez d’abord un prélèvement.',
        color: hemoraAmber,
        icon: Icons.science_outlined,
      )
    else
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            DropdownButtonFormField<String>(
              initialValue: _selectedDonationId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Don à analyser',
                prefixIcon: Icon(Icons.bloodtype_outlined),
              ),
              items: _recorded
                  .map(
                    (_RecordedDonation donation) => DropdownMenuItem<String>(
                      value: donation.id,
                      child: Text(
                        '${donation.donorName} · ${donation.group}${donation.rh}'
                        ' · ${frShortDate(donation.recordedAt)}'
                        '${donation.hasResult ? ' · analysé' : ''}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _savingResult
                  ? null
                  : (String? value) =>
                        setState(() => _selectedDonationId = value),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _testDropdown(
                  label: 'VIH',
                  value: _hiv,
                  onChanged: (String value) => setState(() => _hiv = value),
                ),
                _testDropdown(
                  label: 'Hépatite B',
                  value: _hepatitisB,
                  onChanged: (String value) =>
                      setState(() => _hepatitisB = value),
                ),
                _testDropdown(
                  label: 'Hépatite C',
                  value: _hepatitisC,
                  onChanged: (String value) =>
                      setState(() => _hepatitisC = value),
                ),
                _testDropdown(
                  label: 'Syphilis',
                  value: _syphilis,
                  onChanged: (String value) =>
                      setState(() => _syphilis = value),
                ),
                _testDropdown(
                  label: 'Paludisme',
                  value: _malaria,
                  onChanged: (String value) => setState(() => _malaria = value),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _hemoglobin,
              enabled: !_savingResult,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Hémoglobine (g/dL)',
                prefixIcon: Icon(Icons.monitor_heart_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              enabled: !_savingResult,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes internes (facultatif)',
                prefixIcon: Icon(Icons.notes_outlined),
              ),
            ),
            if (_resultError != null) ...<Widget>[
              const SizedBox(height: 10),
              InfoBanner(
                message: _resultError!,
                color: hemoraRed,
                icon: Icons.error_outline,
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _savingResult ? null : _submitResults,
                icon: _savingResult
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  _savingResult
                      ? 'Enregistrement…'
                      : 'Enregistrer les analyses',
                ),
              ),
            ),
          ],
        ),
      ),
  ];

  /// Aperçu de la session : les dons enregistrés et leur état d'analyse.
  List<Widget> _session() => <Widget>[
    if (_recorded.isNotEmpty) ...<Widget>[
      const SectionHeader(
        title: 'Dons de cette session',
        subtitle: 'Conservez les identifiants pour le suivi.',
      ),
      ..._recorded.map(
        (_RecordedDonation donation) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: <Widget>[
                BloodBadge(group: donation.group, rh: donation.rh, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        donation.donorName,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${donation.id} · ${frDateTime(donation.recordedAt)}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF7A6C66),
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(
                  label: donation.hasResult ? 'Analysé' : 'En attente',
                  color: donation.hasResult ? hemoraGreen : hemoraAmber,
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dons et analyses')),
      body: FutureBuilder<_DonationsData>(
        future: _future,
        builder: (BuildContext context, AsyncSnapshot<_DonationsData> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorRetry(
              error: snapshot.error!,
              onRetry: () async => setState(() => _future = _load()),
            );
          }
          final data = snapshot.data!;
          Future<void> reload() async {
            setState(() => _future = _load());
            await _future;
          }

          if (!isTwoPane(context)) {
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: <Widget>[
                  ..._header(),
                  ..._steps(data),
                  ..._session(),
                ],
              ),
            );
          }
          return TwoPaneLayout(
            side: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: _steps(data),
            ),
            main: RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: <Widget>[
                  ..._header(),
                  ..._session(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
  Widget _testDropdown({
    required String label,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    return SizedBox(
      width: 154,
      child: DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: _testValues
            .map(
              (String item) =>
                  DropdownMenuItem<String>(value: item, child: Text(item)),
            )
            .toList(),
        onChanged: _savingResult
            ? null
            : (String? item) {
                if (item != null) onChanged(item);
              },
      ),
    );
  }
}
