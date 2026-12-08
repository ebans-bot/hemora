// Espace famille : enfants suivis, carnets de vaccination et rappels.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/pickers.dart';

class _ChildrenData {
  const _ChildrenData({
    required this.children,
    required this.vaccinations,
    required this.reminders,
  });

  final List<Child> children;
  final Map<String, List<Vaccination>> vaccinations;
  final List<Reminder> reminders;
}

class ClientChildrenScreen extends StatefulWidget {
  const ClientChildrenScreen({
    super.key,
    required this.session,
    this.embedded = false,
  });

  final SessionController session;
  final bool embedded;

  @override
  State<ClientChildrenScreen> createState() => _ClientChildrenScreenState();
}

class _ClientChildrenScreenState extends State<ClientChildrenScreen> {
  int _reloadToken = 0;

  Future<_ChildrenData> _load() async {
    final results = await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        widget.session.api('profile_get'),
        widget.session.api('reminder_list'),
      ],
    );
    final children = asMapList(results[0]['children'])
        .map(Child.fromJson)
        .toList();
    final reminders = asMapList(results[1]['reminders'])
        .map(Reminder.fromJson)
        .toList();

    final vaccinationLists = await Future.wait<List<Vaccination>>(
      children.map((Child child) async {
        final data = await widget.session.api(
          'vaccination_list',
          <String, dynamic>{'child_id': child.id},
        );
        final items =
            asMapList(data['vaccinations']).map(Vaccination.fromJson).toList()
              ..sort(
                (Vaccination a, Vaccination b) =>
                    (b.administeredAt ?? DateTime(2000)).compareTo(
                      a.administeredAt ?? DateTime(2000),
                    ),
              );
        return items;
      }),
    );

    return _ChildrenData(
      children: children,
      vaccinations: <String, List<Vaccination>>{
        for (int i = 0; i < children.length; i++)
          children[i].id: vaccinationLists[i],
      },
      reminders: reminders,
    );
  }

  Future<void> _addChild() async {
    final child = await showDialog<Child>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) =>
          _ChildCreateDialog(session: widget.session),
    );
    if (!mounted || child == null) return;
    showAppMessage(
      context,
      '${child.fullName} a été ajouté au carnet familial.',
    );
    setState(() => _reloadToken++);
  }

  Future<void> _completeReminder(
    Reminder reminder,
    Future<void> Function() refresh,
  ) async {
    try {
      await widget.session.api('reminder_done', <String, dynamic>{
        'id': reminder.id,
      });
      if (!mounted) return;
      showAppMessage(context, 'Rappel marqué comme traité.');
      await refresh();
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    }
  }

  String _sexLabel(String sex) {
    switch (sex) {
      case 'M':
      case 'male':
        return 'Garçon';
      case 'F':
      case 'female':
        return 'Fille';
      default:
        return sex.isEmpty ? 'Sexe non précisé' : sex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = AsyncSection<_ChildrenData>(
      key: ValueKey<int>(_reloadToken),
      session: widget.session,
      loader: _load,
      builder:
          (
            BuildContext context,
            _ChildrenData data,
            Future<void> Function() refresh,
          ) {
            final pending = data.reminders
                .where((Reminder r) => r.status == 'pending')
                .toList();
            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: <Widget>[
                  HeroHeader(
                    title: 'Carnet famille',
                    subtitle: data.children.isEmpty
                        ? 'Ajoutez un enfant pour suivre ses vaccinations.'
                        : '${data.children.length} enfant(s) suivi(s) · '
                              '${pending.length} rappel(s) à venir.',
                    icon: Icons.family_restroom_outlined,
                  ),
                  const SizedBox(height: 12),
                  if (pending.isNotEmpty) ...<Widget>[
                    const SectionHeader(
                      title: 'Rappels',
                      subtitle:
                          'Les rappels arrivent 48 h avant la date prévue.',
                    ),
                    ...pending.map(
                      (Reminder reminder) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          borderColor: hemoraAmber.withValues(alpha: 0.35),
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                Icons.notifications_active_outlined,
                                color: hemoraAmber,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      reminder.message,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Échéance : ${frDate(reminder.dueAt)}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF7A6C66),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    _completeReminder(reminder, refresh),
                                child: const Text('Traité'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SectionHeader(
                    title: 'Enfants suivis',
                    subtitle: 'Le carnet est partagé avec le personnel du centre lors des soins.',
                  ),
                  if (data.children.isEmpty)
                    const EmptyState(
                      icon: Icons.child_care_outlined,
                      title: 'Aucun enfant',
                      message: 'Ajoutez un enfant pour suivre ses vaccinations et recevoir des rappels.',
                    )
                  else
                    ...data.children.map(
                      (Child child) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ChildCard(
                          child: child,
                          sexLabel: _sexLabel(child.sex),
                          vaccinations:
                              data.vaccinations[child.id] ??
                              const <Vaccination>[],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
    );
    final fab = FloatingActionButton.extended(
      onPressed: _addChild,
      icon: const Icon(Icons.person_add_alt_1_outlined),
      label: const Text('Enfant'),
    );
    if (widget.embedded) {
      return Stack(
        children: <Widget>[
          Positioned.fill(child: content),
          Positioned(right: 16, bottom: 16, child: fab),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes enfants'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Ajouter un enfant',
            onPressed: _addChild,
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
        ],
      ),
      body: content,
      floatingActionButton: fab,
    );
  }
}

class _ChildCard extends StatelessWidget {
  const _ChildCard({
    required this.child,
    required this.sexLabel,
    required this.vaccinations,
  });

  final Child child;
  final String sexLabel;
  final List<Vaccination> vaccinations;

  @override
  Widget build(BuildContext context) {
    final next =
        vaccinations.where((Vaccination v) => v.nextDueAt != null).toList()
          ..sort(
            (Vaccination a, Vaccination b) =>
                a.nextDueAt!.compareTo(b.nextDueAt!),
          );
    final last = vaccinations.isEmpty ? null : vaccinations.first;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: hemoraBlue.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.child_care_outlined,
                  color: hemoraBlue,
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
                      '$sexLabel · ${child.ageLabel} · '
                      'né(e) le ${frDate(child.birthDate)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF7A6C66),
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(
                label: '${vaccinations.length} dose(s)',
                color: hemoraGreen,
                icon: Icons.vaccines_outlined,
              ),
            ],
          ),
          const SizedBox(height: 8),
          InfoRow(
            label: 'Dernière vaccination',
            value: last == null
                ? 'Aucune'
                : '${last.vaccine} · dose ${last.doseNumber} · '
                      '${frShortDate(last.administeredAt)}',
            icon: Icons.history,
          ),
          if (next.isNotEmpty)
            InfoRow(
              label: 'Prochaine dose',
              value: '${next.first.vaccine} · ${frDate(next.first.nextDueAt)}',
              icon: Icons.event_available_outlined,
            ),
          const SizedBox(height: 4),
          Text(
            'Identifiant carnet : ${child.id}',
            style: const TextStyle(fontSize: 10, color: Color(0xFF8D7E77)),
          ),
          if (next.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Communiquez cet identifiant au centre pour compléter le carnet.',
                style: TextStyle(fontSize: 10, color: Color(0xFF8D7E77)),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChildCreateDialog extends StatefulWidget {
  const _ChildCreateDialog({required this.session});

  final SessionController session;

  @override
  State<_ChildCreateDialog> createState() => _ChildCreateDialogState();
}

class _ChildCreateDialogState extends State<_ChildCreateDialog> {
  final TextEditingController _name = TextEditingController();
  DateTime _birthDate = DateTime.now().subtract(const Duration(days: 365));
  String _sex = 'M';
  bool _consent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Le nom de l’enfant est obligatoire.');
      return;
    }
    if (!_consent) {
      setState(
        () => _error = 'Le consentement du parent ou tuteur est requis.',
      );
      return;
    }
    if (_birthDate.isAfter(DateTime.now())) {
      setState(() => _error = 'La date de naissance ne peut pas être future.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.session.api('child_create', <String, dynamic>{
        'full_name': _name.text.trim(),
        'birth_date': _birthDate.toUtc().toIso8601String(),
        'sex': _sex,
        'consent': true,
      });
      if (!mounted) return;
      Navigator.pop(context, Child.fromJson(asMap(data['child'])));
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
          Icon(Icons.child_care_outlined, color: hemoraBlue),
          SizedBox(width: 10),
          Expanded(child: Text('Ajouter un enfant')),
        ],
      ),
      content: SizedBox(
        width: 430,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: _name,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nom complet',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              DateTimeField(
                label: 'Date de naissance',
                value: _birthDate,
                onChanged: (DateTime value) {
                  if (_busy) return;
                  setState(() => _birthDate = value);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _sex,
                decoration: const InputDecoration(
                  labelText: 'Sexe',
                  prefixIcon: Icon(Icons.wc_outlined),
                ),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem<String>(value: 'M', child: Text('Garçon')),
                  DropdownMenuItem<String>(value: 'F', child: Text('Fille')),
                ],
                onChanged: _busy
                    ? null
                    : (String? value) => setState(() => _sex = value ?? _sex),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _consent,
                onChanged: _busy
                    ? null
                    : (bool? value) =>
                          setState(() => _consent = value ?? false),
                title: const Text(
                  'Je confirme être le parent ou le tuteur légal.',
                  style: TextStyle(fontSize: 12.5),
                ),
                subtitle: const Text(
                  'Les données de l’enfant restent confidentielles et sont partagées '
                  'uniquement avec les centres de soins.',
                  style: TextStyle(fontSize: 10.5),
                ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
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
              : const Icon(Icons.save_outlined),
          label: Text(_busy ? 'Enregistrement…' : 'Ajouter'),
        ),
      ],
    );
  }
}
