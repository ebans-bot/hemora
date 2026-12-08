// Accueil du client : éligibilité, alertes, propositions et famille.
//
// L'espace client regroupe ce que la v1 séparait entre donneur et patient :
// le client est un donneur potentiel qui peut aussi suivre un carnet
// mère-enfant et proposer un don ou une collecte à un hôpital (D2).

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/location_dialog.dart';
import '../../widgets/subscribe_dialog.dart';
import '../shared/learn_screen.dart';
import 'client_alerts.dart';
import 'client_appointments.dart';
import 'client_children.dart';
import 'client_propose.dart';

class ClientHomeData {
  const ClientHomeData({
    required this.donor,
    required this.alerts,
    required this.stock,
    required this.subscriptions,
    required this.appointments,
    required this.proposals,
    required this.children,
    required this.reminders,
  });

  final DonorProfile? donor;
  final List<OfferView> alerts;
  final List<StockItem> stock;
  final List<Subscription> subscriptions;
  final List<Appointment> appointments;
  final List<Proposal> proposals;
  final List<Child> children;
  final List<Reminder> reminders;
}

class ClientHomeScreen extends StatelessWidget {
  const ClientHomeScreen({super.key, required this.session});

  final SessionController session;

  Future<ClientHomeData> _load() async {
    final results = await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        session.api('profile_get'),
        session.api('alert_list', <String, dynamic>{'only_pending': false}),
        session.api('stock_list'),
        session.api('subscription_list'),
        session.api('appointment_list', <String, dynamic>{'scope': 'mine'}),
        session.api('proposal_list'),
        session.api('child_list'),
        session.api('reminder_list'),
      ],
    );
    final profile = results[0];
    final donorJson = profile['donor'];
    if (donorJson is Map) {
      session.donor = DonorProfile.fromJson(asMap(donorJson));
    }
    return ClientHomeData(
      donor: donorJson is Map ? DonorProfile.fromJson(asMap(donorJson)) : null,
      alerts: asMapList(results[1]['alerts']).map(OfferView.fromJson).toList(),
      stock: asMapList(results[2]['items']).map(StockItem.fromJson).toList(),
      subscriptions: asMapList(results[3]['subscriptions'])
          .map(Subscription.fromJson)
          .toList(),
      appointments: asMapList(results[4]['appointments'])
          .map(Appointment.fromJson)
          .toList(),
      proposals: asMapList(results[5]['proposals'])
          .map(Proposal.fromJson)
          .toList(),
      children: asMapList(results[6]['children']).map(Child.fromJson).toList(),
      reminders: asMapList(results[7]['reminders'])
          .map(Reminder.fromJson)
          .toList(),
    );
  }

  Future<void> _toggleAvailability(
    BuildContext context,
    DonorProfile donor,
    Future<void> Function() refresh,
    bool value,
  ) async {
    try {
      await session.api('donor_set_availability', <String, dynamic>{
        'available': value,
      });
      await session.refreshProfile();
      await refresh();
      if (context.mounted) {
        showAppMessage(
          context,
          value
              ? 'Vous êtes disponible : les centres proches peuvent vous alerter.'
              : 'Vous ne recevrez plus d’alertes de don pour le moment.',
        );
      }
    } catch (error) {
      if (context.mounted) {
        showAppMessage(context, errorText(error), error: true);
      }
    }
  }

  /// Ouvre un écran qui fournit déjà sa propre barre (Enfants, Rendez-vous).
  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  /// Ouvre un contenu sans Scaffold (Proposer, Apprendre) sous un titre.
  void _pushTitled(BuildContext context, String title, Widget screen) {
    _push(
      context,
      Scaffold(appBar: AppBar(title: Text(title)), body: screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<ClientHomeData>(
      session: session,
      loader: _load,
      builder:
          (
            BuildContext context,
            ClientHomeData data,
            Future<void> Function() refresh,
          ) {
            final donor = data.donor ?? session.donor;
            final pending = data.alerts
                .where((OfferView view) => view.isAwaitingReply)
                .toList();
            final pendingProposals = data.proposals
                .where((Proposal proposal) => proposal.isPending)
                .toList();
            final nextAppointment =
                data.appointments
                    .where(
                      (Appointment a) =>
                          (a.status == 'booked' || a.status == 'checked_in') &&
                          (a.scheduledAt?.isAfter(DateTime.now()) ?? false),
                    )
                    .toList()
                  ..sort(
                    (Appointment a, Appointment b) =>
                        a.scheduledAt!.compareTo(b.scheduledAt!),
                  );
            final followedHospitals = data.subscriptions
                .map((Subscription s) => s.hospitalId)
                .toSet();
            final followedStock = data.stock
                .where(
                  (StockItem item) =>
                      followedHospitals.isEmpty ||
                      followedHospitals.contains(item.hospitalId),
                )
                .toList();
            final lowStock = followedStock
                .where((StockItem item) => item.lowLevel)
                .toList();
            final reminders = data.reminders
                .where((Reminder reminder) => reminder.status == 'pending')
                .toList();

            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: <Widget>[
                  HeroHeader(
                    title: donor == null
                        ? 'Bonjour'
                        : 'Bonjour ${_firstName(donor.fullName)}',
                    subtitle: donor == null
                        ? 'Votre espace client Hémora.'
                        : '${donor.group} · ${donor.totalDonations} don(s) enregistré(s) · '
                              '${donor.available ? 'disponible' : 'en pause'}',
                    icon: Icons.volunteer_activism_outlined,
                    trailing: donor == null
                        ? null
                        : BloodBadge(
                            group: donor.bloodGroup,
                            rh: donor.rh,
                            size: 46,
                          ),
                  ),
                  const SizedBox(height: 12),
                  if (donor != null)
                    _buildAvailability(context, donor, refresh),
                  if (donor != null) ...<Widget>[
                    const SizedBox(height: 4),
                    DonorLocationLine(
                      donor: donor,
                      onEdit: () async {
                        final changed = await showDonorLocationDialog(
                          context,
                          session,
                          donor: donor,
                        );
                        if (changed) await refresh();
                      },
                    ),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      ActionChip(
                        avatar: const Icon(Icons.send_outlined, size: 17),
                        label: const Text('Proposer'),
                        onPressed: () => _pushTitled(
                          context,
                          'Proposer à un hôpital',
                          ClientProposeScreen(session: session),
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(
                          Icons.event_available_outlined,
                          size: 17,
                        ),
                        label: const Text('Rendez-vous'),
                        onPressed: () => _push(
                          context,
                          ClientAppointmentsScreen(session: session),
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(
                          Icons.child_care_outlined,
                          size: 17,
                        ),
                        label: const Text('Enfants'),
                        onPressed: () => _push(
                          context,
                          ClientChildrenScreen(session: session),
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.school_outlined, size: 17),
                        label: const Text('Apprendre'),
                        onPressed: () => _pushTitled(
                          context,
                          'Apprendre',
                          LearnScreen(session: session),
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.qr_code_2, size: 17),
                        label: const Text('Suivre un centre'),
                        onPressed: () async {
                          final changed = await showSubscribeDialog(
                            context,
                            session,
                          );
                          if (changed) await refresh();
                        },
                      ),
                    ],
                  ),
                  SectionHeader(
                    title: 'Mes propositions',
                    subtitle: pendingProposals.isEmpty
                        ? 'Aucune proposition en attente de l’hôpital.'
                        : '${pendingProposals.length} proposition(s) en attente de décision.',
                  ),
                  if (pendingProposals.isEmpty)
                    const EmptyState(
                      icon: Icons.mark_email_unread_outlined,
                      title: 'Aucune proposition en attente',
                      message:
                          'Proposez un don ou une collecte : l’hôpital fixe le '
                          'créneau après acceptation.',
                    )
                  else
                    ...pendingProposals.take(3).map((Proposal proposal) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          borderColor: hemoraAmber.withValues(alpha: 0.35),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                proposal.isDonation
                                    ? Icons.water_drop_outlined
                                    : Icons.campaign_outlined,
                                size: 20,
                                color: hemoraRed,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      '${proposalKindLabel(proposal.kind)} · '
                                      '${proposal.isDonation ? proposal.group : proposal.zone}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${proposal.hospital} · ${timeAgo(proposal.createdAt)}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF7A6C66),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              StatusChip(
                                label: proposalStatusLabel(proposal.status),
                                color: proposalStatusColor(proposal.status),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  SectionHeader(
                    title: 'Alertes de don',
                    subtitle: pending.isEmpty
                        ? 'Aucune alerte en attente de réponse.'
                        : '${pending.length} alerte(s) attendent votre réponse.',
                    trailing: TextButton(
                      onPressed: () => _push(
                        context,
                        ClientAlertsScreen(session: session),
                      ),
                      child: const Text('Tout voir'),
                    ),
                  ),
                  if (data.alerts.isEmpty)
                    const EmptyState(
                      icon: Icons.notifications_none,
                      title: 'Pas d’alerte pour le moment',
                      message:
                          'Restez disponible : le moteur vous contactera lorsqu’un centre '
                          'proche aura besoin de votre groupe sanguin.',
                    )
                  else
                    ...data.alerts.take(6).map((OfferView view) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AlertCard(
                          view: view,
                          onRespond: view.isAwaitingReply
                              ? (bool accept) => respondToOffer(
                                  context,
                                  session,
                                  view,
                                  accept,
                                  refresh,
                                )
                              : null,
                        ),
                      );
                    }),
                  if (nextAppointment.isNotEmpty) ...<Widget>[
                    const SectionHeader(
                      title: 'Prochain rendez-vous',
                      subtitle: 'Présentez-vous avec une pièce d’identité.',
                    ),
                    _AppointmentCard(appointment: nextAppointment.first),
                  ],
                  SectionHeader(
                    title: data.subscriptions.isEmpty
                        ? 'Stock des centres'
                        : 'Stock des centres suivis',
                    subtitle: lowStock.isEmpty
                        ? '${followedStock.length} ligne(s) de stock disponible(s).'
                        : '${lowStock.length} groupe(s) en niveau bas.',
                    trailing: TextButton(
                      onPressed: () async {
                        final changed = await showSubscribeDialog(
                          context,
                          session,
                        );
                        if (changed) await refresh();
                      },
                      child: const Text('Gérer'),
                    ),
                  ),
                  if (followedStock.isEmpty)
                    const EmptyState(
                      icon: Icons.qr_code_2,
                      title: 'Aucun centre suivi',
                      message:
                          'Scannez le QR code d’un centre ou saisissez son jeton pour '
                          'suivre son stock et ses campagnes.',
                    )
                  else
                    _StockGrid(items: _prioritise(followedStock)),
                  SectionHeader(
                    title: 'Enfants & vaccins',
                    subtitle: data.children.isEmpty
                        ? 'Ajoutez un enfant pour suivre ses vaccinations.'
                        : '${data.children.length} carnet(s) suivi(s)'
                              '${reminders.isEmpty ? '' : ' · ${reminders.length} rappel(s)'}.',
                    trailing: TextButton(
                      onPressed: () => _push(
                        context,
                        ClientChildrenScreen(session: session),
                      ),
                      child: const Text('Gérer'),
                    ),
                  ),
                  if (reminders.isNotEmpty)
                    ...reminders.take(2).map(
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
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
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
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (data.children.isEmpty)
                    const EmptyState(
                      icon: Icons.child_care_outlined,
                      title: 'Aucun enfant suivi',
                      message:
                          'Ajoutez un enfant pour conserver son carnet et recevoir '
                          'les rappels de vaccination.',
                    )
                  else
                    ...data.children.take(3).map(
                      (Child child) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          onTap: () => _push(
                            context,
                            ClientChildrenScreen(session: session),
                          ),
                          child: Row(
                            children: <Widget>[
                              CircleAvatar(
                                radius: 19,
                                backgroundColor: hemoraBlue.withValues(
                                  alpha: 0.10,
                                ),
                                child: const Icon(
                                  Icons.child_care_outlined,
                                  color: hemoraBlue,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      child.fullName,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${child.ageLabel} · carnet ${child.id}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF7A6C66),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: Color(0xFFB3A7A0),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SectionHeader(
                    title: 'Mon parcours de donneur',
                    subtitle: 'Éligibilité et prochain don.',
                  ),
                  if (donor != null)
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          InfoRow(
                            label: 'Dernier don',
                            value: frDate(donor.lastDonationAt),
                            icon: Icons.water_drop_outlined,
                          ),
                          InfoRow(
                            label: 'Éligibilité',
                            value: donor.isEligible
                                ? 'Vous pouvez donner dès maintenant'
                                : 'À partir du ${frDate(donor.eligibleAt)}',
                            icon: Icons.event_available_outlined,
                          ),
                          InfoRow(
                            label: 'Centre préféré',
                            value: donor.preferredCenter,
                            icon: Icons.favorite_outline,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
    );
  }

  static String _firstName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty ? fullName : parts.first;
  }

  static List<StockItem> _prioritise(List<StockItem> items) {
    final low = items.where((StockItem item) => item.lowLevel).toList();
    final rest = items.where((StockItem item) => !item.lowLevel).toList();
    return <StockItem>[...low, ...rest].take(8).toList();
  }

  Widget _buildAvailability(
    BuildContext context,
    DonorProfile donor,
    Future<void> Function() refresh,
  ) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: (donor.available ? hemoraGreen : hemoraAmber).withValues(
                alpha: 0.1,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              donor.available
                  ? Icons.check_circle_outline
                  : Icons.pause_circle_outline,
              color: donor.available ? hemoraGreen : hemoraAmber,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  donor.available ? 'Disponible pour donner' : 'En pause',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  donor.available
                      ? 'Vous pouvez recevoir des alertes des centres proches.'
                      : 'Aucune alerte ne vous sera envoyée.',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF7A6C66),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: donor.available,
            onChanged: (bool value) =>
                _toggleAvailability(context, donor, refresh, value),
          ),
        ],
      ),
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({required this.appointment});

  final Appointment appointment;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: hemoraBlue.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.event, color: hemoraBlue, size: 20),
          ),
          const SizedBox(width: 12),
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
            color: appointment.status == 'booked' ? hemoraBlue : hemoraGreen,
          ),
        ],
      ),
    );
  }
}

class _StockGrid extends StatelessWidget {
  const _StockGrid({required this.items});

  final List<StockItem> items;

  @override
  Widget build(BuildContext context) {
    final hospitals = <String, List<StockItem>>{};
    for (final StockItem item in items) {
      hospitals.putIfAbsent(item.hospital, () => <StockItem>[]).add(item);
    }
    return Column(
      children: hospitals.entries.map((
        MapEntry<String, List<StockItem>> entry,
      ) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.key,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: entry.value.map((StockItem item) {
                    final color = item.lowLevel ? hemoraAmber : hemoraGreen;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: color.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            item.group,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            unitsLabel(item.units),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF5F5550),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
