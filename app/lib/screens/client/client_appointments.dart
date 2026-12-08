// Rendez-vous de don du donneur.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/pickers.dart';

class _AppointmentsData {
  const _AppointmentsData({
    required this.appointments,
    required this.hospitals,
  });

  final List<Appointment> appointments;
  final List<Hospital> hospitals;
}

class ClientAppointmentsScreen extends StatefulWidget {
  const ClientAppointmentsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<ClientAppointmentsScreen> createState() =>
      _ClientAppointmentsScreenState();
}

class _ClientAppointmentsScreenState extends State<ClientAppointmentsScreen> {
  late Future<_AppointmentsData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_AppointmentsData> _load() async {
    final results = await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        widget.session.api('appointment_list', <String, dynamic>{
          'scope': 'mine',
        }),
        widget.session.api('hospital_list', <String, dynamic>{
          'validated_only': true,
        }),
      ],
    );
    final appointments =
        asMapList(results[0]['appointments']).map(Appointment.fromJson).toList()
          ..sort((Appointment a, Appointment b) {
            final ad = a.scheduledAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final bd = b.scheduledAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            return bd.compareTo(ad);
          });
    return _AppointmentsData(
      appointments: appointments,
      hospitals: asMapList(results[1]['hospitals'])
          .map(Hospital.fromJson)
          .toList(),
    );
  }

  Future<void> _reload() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _book(List<Hospital> hospitals) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) =>
          _BookAppointmentDialog(session: widget.session, hospitals: hospitals),
    );
    if (result == true && mounted) await _reload();
  }

  Future<void> _cancel(Appointment appointment) async {
    final ok = await confirmAction(
      context,
      title: 'Annuler le rendez-vous',
      message:
          'Le ${frDateTime(appointment.scheduledAt)} à ${appointment.hospital}. '
          'L’hôpital sera prévenu de votre annulation.',
      confirmLabel: 'Annuler le rendez-vous',
      destructive: true,
    );
    if (!ok) return;
    try {
      await widget.session.api('appointment_status', <String, dynamic>{
        'id': appointment.id,
        'status': 'cancelled',
      });
      if (!mounted) return;
      showAppMessage(context, 'Rendez-vous annulé.');
      await _reload();
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = FutureBuilder<_AppointmentsData>(
      future: _future,
      builder:
          (BuildContext context, AsyncSnapshot<_AppointmentsData> snapshot) {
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
            final upcoming = data.appointments.where((Appointment a) {
              final at = a.scheduledAt;
              return at != null &&
                  at.isAfter(
                    DateTime.now().subtract(const Duration(hours: 2)),
                  ) &&
                  (a.status == 'booked' || a.status == 'checked_in');
            }).toList();
            final past = data.appointments
                .where((Appointment a) => !upcoming.contains(a))
                .toList();

            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: <Widget>[
                  const HeroHeader(
                    title: 'Donner près de chez vous',
                    subtitle: 'Choisissez un centre et un créneau. L’hôpital confirme le jour du don.',
                    icon: Icons.event_available_outlined,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: data.hospitals.isEmpty
                        ? null
                        : () => _book(data.hospitals),
                    icon: const Icon(Icons.add),
                    label: const Text('Prendre un nouveau rendez-vous'),
                  ),
                  const SectionHeader(
                    title: 'À venir',
                    subtitle: 'Votre éligibilité est vérifiée à la création.',
                  ),
                  if (upcoming.isEmpty)
                    const EmptyState(
                      icon: Icons.event_busy_outlined,
                      title: 'Aucun rendez-vous à venir',
                      message: 'Réservez un créneau pour éviter l’attente et aider le centre à organiser la collecte.',
                    )
                  else
                    ...upcoming.map(
                      (Appointment appointment) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _AppointmentTile(
                          appointment: appointment,
                          onCancel: appointment.status == 'booked'
                              ? () => _cancel(appointment)
                              : null,
                        ),
                      ),
                    ),
                  if (past.isNotEmpty) ...<Widget>[
                    const SectionHeader(
                      title: 'Historique',
                      subtitle: 'Vos rendez-vous passés ou annulés.',
                    ),
                    ...past.map(
                      (Appointment appointment) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _AppointmentTile(appointment: appointment),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes rendez-vous'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: content,
    );
  }
}

class _AppointmentTile extends StatelessWidget {
  const _AppointmentTile({required this.appointment, this.onCancel});

  final Appointment appointment;
  final VoidCallback? onCancel;

  Color get _color {
    switch (appointment.status) {
      case 'booked':
        return hemoraBlue;
      case 'checked_in':
        return hemoraGreen;
      case 'done':
        return const Color(0xFF1B5E20);
      case 'no_show':
        return hemoraAmber;
      default:
        return const Color(0xFF6B5F5A);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  appointment.status == 'done'
                      ? Icons.check_circle_outline
                      : Icons.event,
                  color: _color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      frDateTime(appointment.scheduledAt),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      appointment.hospital,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF7A6C66),
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(
                label: appointmentStatusLabel(appointment.status),
                color: _color,
              ),
            ],
          ),
          if (appointment.earlyWarning) ...<Widget>[
            const SizedBox(height: 8),
            const InfoBanner(
              message:
                  'Ce créneau est plus tôt que la date d’éligibilité conseillée. '
                  'L’hôpital décidera le jour du don.',
              color: hemoraAmber,
              icon: Icons.warning_amber_outlined,
            ),
          ],
          if (appointment.note.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            InfoBanner(
              message: appointment.note,
              color: hemoraBlue,
              icon: Icons.sticky_note_2_outlined,
            ),
          ],
          if (onCancel != null) ...<Widget>[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onCancel,
                child: const Text(
                  'Annuler',
                  style: TextStyle(color: hemoraRed, fontSize: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BookAppointmentDialog extends StatefulWidget {
  const _BookAppointmentDialog({
    required this.session,
    required this.hospitals,
  });

  final SessionController session;
  final List<Hospital> hospitals;

  @override
  State<_BookAppointmentDialog> createState() => _BookAppointmentDialogState();
}

class _BookAppointmentDialogState extends State<_BookAppointmentDialog> {
  final TextEditingController _note = TextEditingController();
  String? _hospitalId;
  DateTime? _scheduledAt;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.hospitals.isNotEmpty) {
      final preferred = widget.session.donor?.preferredCenter ?? '';
      final match = widget.hospitals.where((Hospital h) => h.name == preferred);
      _hospitalId = match.isNotEmpty
          ? match.first.id
          : widget.hospitals.first.id;
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_hospitalId == null) {
      setState(() => _error = 'Choisissez un centre.');
      return;
    }
    if (_scheduledAt == null) {
      setState(() => _error = 'Choisissez la date et l’heure.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.session.api(
        'appointment_create',
        <String, dynamic>{
          'hospital_id': _hospitalId,
          'scheduled_at': _scheduledAt!.toUtc().toIso8601String(),
          'note': _note.text.trim(),
        },
      );
      final early = boolean(data['early_warning']);
      if (!mounted) return;
      Navigator.pop(context, true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showAppMessage(
          context,
          early
              ? 'Rendez-vous enregistré. Attention : créneau avant la date d’éligibilité conseillée.'
              : 'Rendez-vous enregistré. L’hôpital vous attendra.',
        );
      });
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
          Icon(Icons.event_available_outlined, color: hemoraRed),
          SizedBox(width: 10),
          Expanded(child: Text('Nouveau rendez-vous')),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DropdownButtonFormField<String>(
                initialValue: _hospitalId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Centre de collecte',
                  prefixIcon: Icon(Icons.local_hospital_outlined),
                ),
                items: widget.hospitals
                    .map(
                      (Hospital h) => DropdownMenuItem<String>(
                        value: h.id,
                        child: Text(
                          '${h.name} · ${h.city}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _busy
                    ? null
                    : (String? value) => setState(() => _hospitalId = value),
              ),
              const SizedBox(height: 14),
              DateTimeField(
                label: 'Date et heure du don',
                value: _scheduledAt,
                onChanged: (DateTime value) =>
                    setState(() => _scheduledAt = value),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                enabled: !_busy,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Note pour le centre (facultatif)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Un intervalle de 90 jours entre deux dons est recommandé. '
                'Le centre vérifiera votre éligibilité le jour du don.',
                style: TextStyle(
                  fontSize: 11,
                  color: Color(0xFF8D7E77),
                  height: 1.4,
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
          icon: const Icon(Icons.check),
          label: Text(_busy ? 'Enregistrement…' : 'Réserver'),
        ),
      ],
    );
  }
}
