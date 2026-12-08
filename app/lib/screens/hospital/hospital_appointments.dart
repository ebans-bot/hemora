// Rendez-vous de don : accueil, clôture et absences.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';

class HospitalAppointmentsScreen extends StatefulWidget {
  const HospitalAppointmentsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalAppointmentsScreen> createState() =>
      _HospitalAppointmentsScreenState();
}

class _HospitalAppointmentsScreenState
    extends State<HospitalAppointmentsScreen> {
  String _filter = 'active';

  /// Rendez-vous sélectionné dans la colonne de gauche (grand écran).
  String? _selectedId;

  Future<List<Appointment>> _load() async {
    final data = await widget.session.api('appointment_list', <String, dynamic>{
      'scope': 'hospital',
    });
    final items = asMapList(data['appointments'])
        .map(Appointment.fromJson)
        .toList();
    items.sort(
      (Appointment a, Appointment b) => (a.scheduledAt ?? DateTime(2000))
          .compareTo(b.scheduledAt ?? DateTime(2000)),
    );
    return items;
  }

  Future<void> _setStatus(
    Appointment appointment,
    String status,
    Future<void> Function() refresh,
  ) async {
    if (status == 'no_show') {
      final ok = await confirmAction(
        context,
        title: 'Signaler un absent',
        message:
            '${appointment.donorName} sera marqué comme absent pour ce créneau.',
        confirmLabel: 'Confirmer',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    try {
      await widget.session.api('appointment_status', <String, dynamic>{
        'id': appointment.id,
        'status': status,
      });
      if (!mounted) return;
      showAppMessage(
        context,
        'Rendez-vous : ${appointmentStatusLabel(status).toLowerCase()}.',
      );
      await refresh();
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rendez-vous')),
      body: AsyncSection<List<Appointment>>(
        session: widget.session,
        loader: _load,
        builder:
            (
              BuildContext context,
              List<Appointment> appointments,
              Future<void> Function() refresh,
            ) {
              final active = appointments
                  .where(
                    (Appointment a) =>
                        a.status == 'booked' || a.status == 'checked_in',
                  )
                  .toList();
              final filtered = appointments.where((Appointment a) {
                switch (_filter) {
                  case 'active':
                    return a.status == 'booked' || a.status == 'checked_in';
                  case 'done':
                    return a.status == 'done';
                  default:
                    return true;
                }
              }).toList();

              final Widget list = RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: <Widget>[
                    HeroHeader(
                      title: 'Rendez-vous du centre',
                      subtitle:
                          '${active.length} rendez-vous à accueillir ou à clôturer.',
                      icon: Icons.event_outlined,
                    ),
                    const SizedBox(height: 12),
                    _filters(),
                    const SizedBox(height: 8),
                    if (filtered.isEmpty)
                      const EmptyState(
                        icon: Icons.event_available_outlined,
                        title: 'Aucun rendez-vous',
                        message: 'Les donneurs peuvent réserver un créneau depuis leur application.',
                      )
                    else
                      ...filtered.map(
                        (Appointment appointment) => Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: _card(appointment, refresh),
                        ),
                      ),
                  ],
                ),
              );
              if (filtered.isEmpty || !isTwoPane(context)) return list;
              final Appointment selected = filtered.firstWhere(
                (Appointment a) => a.id == _selectedId,
                orElse: () => filtered.first,
              );
              return TwoPaneLayout(
                side: SideList(
                  title: '${filtered.length} rendez-vous',
                  toolbar: _filters(),
                  itemCount: filtered.length,
                  itemBuilder: (BuildContext context, int index) {
                    final Appointment appointment = filtered[index];
                    return SelectableTile(
                      selected: appointment.id == selected.id,
                      onTap: () =>
                          setState(() => _selectedId = appointment.id),
                      icon: Icons.event_outlined,
                      iconColor: _appointmentColor(appointment.status),
                      title: appointment.donorName.isEmpty
                          ? 'Donneur'
                          : appointment.donorName,
                      subtitle: frDateTime(appointment.scheduledAt),
                      trailing: StatusChip(
                        label: appointmentStatusLabel(appointment.status),
                        color: _appointmentColor(appointment.status),
                      ),
                    );
                  },
                ),
                main: DetailPane(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      PaneTitle(
                        title:
                            'Rendez-vous du ${frDate(selected.scheduledAt)}',
                        subtitle:
                            'Accueillez le donneur, clôturez le don ou signalez '
                            'une absence.',
                      ),
                      const SizedBox(height: 14),
                      _card(selected, refresh),
                    ],
                  ),
                ),
              );
            },
      ),
    );
  }

  /// Filtres de la file, utilisés en une comme en deux colonnes.
  Widget _filters() => Center(
    child: SegmentedButton<String>(
      segments: const <ButtonSegment<String>>[
        ButtonSegment<String>(value: 'active', label: Text('À venir')),
        ButtonSegment<String>(value: 'all', label: Text('Tous')),
        ButtonSegment<String>(value: 'done', label: Text('Effectués')),
      ],
      selected: <String>{_filter},
      showSelectedIcon: false,
      onSelectionChanged: (Set<String> values) =>
          setState(() => _filter = values.first),
    ),
  );

  /// Carte d'aperçu d'un rendez-vous, avec les actions permises par son
  /// statut.
  Widget _card(Appointment appointment, Future<void> Function() refresh) {
    final bool active =
        appointment.status == 'booked' || appointment.status == 'checked_in';
    return _AppointmentCard(
      appointment: appointment,
      onCheckedIn: appointment.status == 'booked'
          ? () => _setStatus(appointment, 'checked_in', refresh)
          : null,
      onDone: appointment.status == 'checked_in'
          ? () => _setStatus(appointment, 'done', refresh)
          : null,
      onNoShow: active
          ? () => _setStatus(appointment, 'no_show', refresh)
          : null,
    );
  }
}

/// Couleur d'un statut de rendez-vous.
Color _appointmentColor(String status) {
  switch (status) {
    case 'booked':
      return hemoraBlue;
    case 'checked_in':
      return hemoraAmber;
    case 'done':
      return hemoraGreen;
    case 'no_show':
      return const Color(0xFF8E1616);
    default:
      return const Color(0xFF6B5F5A);
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({
    required this.appointment,
    this.onCheckedIn,
    this.onDone,
    this.onNoShow,
  });

  final Appointment appointment;
  final VoidCallback? onCheckedIn;
  final VoidCallback? onDone;
  final VoidCallback? onNoShow;

  Color get _statusColor => _appointmentColor(appointment.status);

  @override
  Widget build(BuildContext context) {
    return AppCard(
      borderColor: appointment.earlyWarning
          ? hemoraAmber.withValues(alpha: 0.35)
          : hemoraLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _statusColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.event_outlined,
                  color: _statusColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      appointment.donorName.isEmpty
                          ? 'Donneur'
                          : appointment.donorName,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      frDateTime(appointment.scheduledAt),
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
                color: _statusColor,
              ),
            ],
          ),
          if (appointment.earlyWarning) ...<Widget>[
            const SizedBox(height: 8),
            const InfoBanner(
              message:
                  'Ce créneau est plus tôt que la date d’éligibilité conseillée. '
                  'Vérifiez le délai avant le prélèvement.',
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
          if (appointment.proposalId.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            const StatusChip(
              label: 'Issu d’une proposition',
              color: hemoraBlue,
              icon: Icons.handshake_outlined,
            ),
          ],
          if (onCheckedIn != null ||
              onDone != null ||
              onNoShow != null) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                if (onCheckedIn != null)
                  FilledButton.icon(
                    onPressed: onCheckedIn,
                    icon: const Icon(Icons.login, size: 18),
                    label: const Text('Accueillir'),
                  ),
                if (onDone != null)
                  FilledButton.icon(
                    onPressed: onDone,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Don effectué'),
                  ),
                if (onNoShow != null)
                  OutlinedButton.icon(
                    onPressed: onNoShow,
                    icon: const Icon(Icons.person_off_outlined, size: 18),
                    label: const Text('Absent'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
