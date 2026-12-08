// Carnet mère-enfant : consultation et mise à jour des vaccinations.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/pickers.dart';

const List<String> _vaccines = <String>[
  'BCG',
  'DTC-HepB-Hib (pentavalent)',
  'Polio oral (VPO)',
  'Polio injectable (VPI)',
  'Rougeole-Rubéole',
  'Fièvre jaune',
  'Vitamine A',
  'HPV',
  'Tétanos',
];

class _ChildRecord {
  const _ChildRecord({
    required this.child,
    required this.vaccinations,
    required this.reminders,
  });

  final Child? child;
  final List<Vaccination> vaccinations;
  final List<Reminder> reminders;
}

class HospitalVaccinationsScreen extends StatefulWidget {
  const HospitalVaccinationsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalVaccinationsScreen> createState() =>
      _HospitalVaccinationsScreenState();
}

class _HospitalVaccinationsScreenState
    extends State<HospitalVaccinationsScreen> {
  final TextEditingController _childId = TextEditingController();
  final TextEditingController _notes = TextEditingController();

  Future<_ChildRecord>? _future;
  String _loadedChildId = '';
  String? _searchError;

  String _vaccine = _vaccines.first;
  int _dose = 1;
  DateTime _administeredAt = DateTime.now();
  DateTime _nextDueAt = DateTime.now().add(const Duration(days: 30));
  bool _withNextDue = true;
  bool _busy = false;
  String? _formError;

  @override
  void dispose() {
    _childId.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<_ChildRecord> _load(String childId) async {
    final data = await widget.session.api('vaccination_list', <String, dynamic>{
      'child_id': childId,
    });
    final vaccinations =
        asMapList(data['vaccinations']).map(Vaccination.fromJson).toList()
          ..sort(
            (Vaccination a, Vaccination b) =>
                (b.administeredAt ?? DateTime(2000)).compareTo(
                  a.administeredAt ?? DateTime(2000),
                ),
          );
    final reminders = asMapList(data['reminders'])
        .map(Reminder.fromJson)
        .toList();
    return _ChildRecord(
      child: data['child'] == null
          ? null
          : Child.fromJson(asMap(data['child'])),
      vaccinations: vaccinations,
      reminders: reminders,
    );
  }

  void _search([String? preset]) {
    final childId = (preset ?? _childId.text).trim();
    if (childId.isEmpty) {
      setState(() => _searchError = 'Saisissez l’identifiant du carnet.');
      return;
    }
    if (preset != null) _childId.text = preset;
    setState(() {
      _searchError = null;
      _loadedChildId = childId;
      _future = _load(childId);
    });
  }

  Future<void> _refresh() async {
    if (_loadedChildId.isEmpty) return;
    final future = _load(_loadedChildId);
    setState(() => _future = future);
    await future;
  }

  Future<void> _addVaccination(Child child) async {
    setState(() {
      _busy = true;
      _formError = null;
    });
    try {
      await widget.session.api('vaccination_add', <String, dynamic>{
        'child_id': child.id,
        'vaccine': _vaccine,
        'dose_number': _dose,
        'administered_at': _administeredAt.toUtc().toIso8601String(),
        if (_withNextDue) 'next_due_at': _nextDueAt.toUtc().toIso8601String(),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _busy = false;
        _dose = 1;
        _administeredAt = DateTime.now();
        _nextDueAt = DateTime.now().add(const Duration(days: 30));
        _notes.clear();
      });
      showAppMessage(
        context,
        'Vaccination enregistrée pour ${child.fullName}. Le parent est notifié.',
      );
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _formError = errorText(error);
      });
    }
  }

  String _sexLabel(String sex) {
    switch (sex) {
      case 'male':
      case 'M':
      case 'masculin':
        return 'Garçon';
      case 'female':
      case 'F':
      case 'féminin':
        return 'Fille';
      default:
        return sex.isEmpty ? 'Sexe non précisé' : sex;
    }
  }

  Widget _hero() => HeroHeader(
    title: 'Carnet de vaccination',
    subtitle:
        widget.session.hospital?.name ??
        'Consultez un carnet puis enregistrez une nouvelle dose.',
    icon: Icons.vaccines_outlined,
  );

  /// Carte d'ouverture d'un carnet : toujours visible, en haut de la colonne
  /// de saisie comme au-dessus de l'aperçu sur téléphone.
  Widget _searchCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _childId,
            enabled: !_busy,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
            ],
            decoration: const InputDecoration(
              labelText: 'Identifiant du carnet',
              hintText: 'ex. chl_1042',
              prefixIcon: Icon(Icons.child_care_outlined),
            ),
          ),
          if (_searchError != null) ...<Widget>[
            const SizedBox(height: 8),
            InfoBanner(
              message: _searchError!,
              color: hemoraRed,
              icon: Icons.error_outline,
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                onPressed: _busy ? null : () => _search(),
                icon: const Icon(Icons.search),
                label: const Text('Ouvrir le carnet'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Aperçu du carnet ouvert : identité, vaccinations et rappels. Le
  /// formulaire de saisie n'en fait pas partie (il vit dans la colonne de
  /// gauche sur grand écran).
  Widget _recordView(
    AsyncSnapshot<_ChildRecord> snapshot,
    _ChildRecord? record,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Padding(
        padding: EdgeInsets.only(top: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (snapshot.hasError) {
      return ErrorRetry(error: snapshot.error!, onRetry: _refresh);
    }
    final Child? child = record?.child;
    if (record == null || child == null) {
      return const EmptyState(
        icon: Icons.search_off,
        title: 'Carnet introuvable',
        message: 'Vérifiez l’identifiant puis réessayez.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AppCard(
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF00695C).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.child_care_outlined,
                  color: Color(0xFF00695C),
                  size: 22,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      child.fullName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_sexLabel(child.sex)} · ${child.ageLabel} · '
                      'né(e) le ${frDate(child.birthDate)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF7A6C66),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Carnet ${child.id}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF8D7E77),
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(
                label: '${record.vaccinations.length} dose(s)',
                color: hemoraGreen,
                icon: Icons.vaccines_outlined,
              ),
            ],
          ),
        ),
        const SectionHeader(
          title: 'Vaccinations enregistrées',
          subtitle:
              'Les rappels programmés sont envoyés automatiquement au parent.',
        ),
        if (record.vaccinations.isEmpty)
          const InfoBanner(
            message: 'Aucune vaccination enregistrée pour cet enfant.',
            color: hemoraAmber,
            icon: Icons.vaccines_outlined,
          )
        else
          ...record.vaccinations.map(
            (Vaccination vaccination) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _VaccinationCard(vaccination: vaccination),
            ),
          ),
        if (record.reminders.isNotEmpty) ...<Widget>[
          const SectionHeader(
            title: 'Rappels du parent',
            subtitle: 'Échéances visibles dans l’espace famille.',
          ),
          ...record.reminders
              .take(3)
              .map(
                (Reminder reminder) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.notifications_active_outlined,
                        size: 16,
                        color: hemoraAmber,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          reminder.message,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      Text(
                        frShortDate(reminder.dueAt),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF7A6C66),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ],
    );
  }

  /// Formulaire d'ajout d'une dose, à côté de l'aperçu sur grand écran et
  /// sous le carnet sur téléphone.
  Widget _addForm(Child child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SectionHeader(
          title: 'Ajouter une vaccination',
          subtitle: 'La dose est horodatée et notifiée au parent ou tuteur.',
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DropdownButtonFormField<String>(
                initialValue: _vaccine,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Vaccin',
                  prefixIcon: Icon(Icons.vaccines_outlined),
                ),
                items: _vaccines
                    .map(
                      (String vaccine) => DropdownMenuItem<String>(
                        value: vaccine,
                        child: Text(vaccine, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: _busy
                    ? null
                    : (String? value) =>
                          setState(() => _vaccine = value ?? _vaccine),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Numéro de dose',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B5F5A),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Diminuer',
                    onPressed: _busy || _dose <= 1
                        ? null
                        : () => setState(() => _dose--),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    '$_dose',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Augmenter',
                    onPressed: _busy || _dose >= 5
                        ? null
                        : () => setState(() => _dose++),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              DateTimeField(
                label: 'Date d’administration',
                value: _administeredAt,
                onChanged: (DateTime value) {
                  if (_busy) return;
                  setState(() => _administeredAt = value);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _withNextDue,
                onChanged: _busy
                    ? null
                    : (bool value) => setState(() => _withNextDue = value),
                title: const Text(
                  'Programmer un rappel',
                  style: TextStyle(fontSize: 13),
                ),
                subtitle: const Text(
                  'Un rappel est envoyé au parent 48 h avant l’échéance.',
                  style: TextStyle(fontSize: 11),
                ),
              ),
              if (_withNextDue) ...<Widget>[
                const SizedBox(height: 4),
                DateTimeField(
                  label: 'Prochaine dose prévue',
                  value: _nextDueAt,
                  firstDate: _administeredAt,
                  onChanged: (DateTime value) {
                    if (_busy) return;
                    setState(() => _nextDueAt = value);
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                enabled: !_busy,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notes (facultatif)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              if (_formError != null) ...<Widget>[
                const SizedBox(height: 10),
                InfoBanner(
                  message: _formError!,
                  color: hemoraRed,
                  icon: Icons.error_outline,
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _addVaccination(child),
                  icon: _busy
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
                    _busy ? 'Enregistrement…' : 'Enregistrer la dose',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Carnets mère-enfant')),
      body: FutureBuilder<_ChildRecord>(
        future: _future,
        builder: (BuildContext context, AsyncSnapshot<_ChildRecord> snapshot) {
          final bool done = snapshot.connectionState == ConnectionState.done;
          final _ChildRecord? record = done ? snapshot.data : null;
          final Child? child = record?.child;
          final Widget preview = _recordView(snapshot, record);
          final Widget empty = const EmptyState(
            icon: Icons.vaccines_outlined,
            title: 'Aucun carnet ouvert',
            message:
                'Saisissez l’identifiant d’un carnet pour consulter les '
                'vaccinations et en ajouter une.',
          );

          if (!isTwoPane(context)) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: <Widget>[
                _hero(),
                const SizedBox(height: 12),
                _searchCard(),
                const SizedBox(height: 12),
                if (_future == null) empty else preview,
                if (child != null) ...<Widget>[
                  const SizedBox(height: 4),
                  _addForm(child),
                ],
              ],
            );
          }

          return TwoPaneLayout(
            side: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _searchCard(),
                  const SizedBox(height: 12),
                  if (child == null)
                    const InfoBanner(
                      message:
                          'Ouvrez un carnet pour enregistrer une nouvelle dose.',
                      color: hemoraBlue,
                      icon: Icons.vaccines_outlined,
                    )
                  else
                    _addForm(child),
                ],
              ),
            ),
            main: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _hero(),
                  const SizedBox(height: 12),
                  if (_future == null) empty else preview,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
class _VaccinationCard extends StatelessWidget {
  const _VaccinationCard({required this.vaccination});

  final Vaccination vaccination;

  @override
  Widget build(BuildContext context) {
    final overdue =
        vaccination.nextDueAt != null &&
        vaccination.nextDueAt!.isBefore(DateTime.now());
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      borderColor: overdue ? hemoraAmber.withValues(alpha: 0.35) : hemoraLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.vaccines_outlined,
                color: Color(0xFF00695C),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  vaccination.vaccine,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StatusChip(
                label: 'Dose ${vaccination.doseNumber}',
                color: const Color(0xFF00695C),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Administrée le ${frDateTime(vaccination.administeredAt)}'
            '${vaccination.hospital.isEmpty ? '' : ' · ${vaccination.hospital}'}',
            style: const TextStyle(fontSize: 10.5, color: Color(0xFF7A6C66)),
          ),
          if (vaccination.nextDueAt != null) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              'Prochaine dose : ${frDate(vaccination.nextDueAt)}'
              '${overdue ? ' (échéance dépassée)' : ''}',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: overdue ? hemoraAmber : hemoraGreen,
              ),
            ),
          ],
          if (vaccination.notes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              vaccination.notes,
              style: const TextStyle(
                fontSize: 10.5,
                fontStyle: FontStyle.italic,
                color: Color(0xFF8D7E77),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
