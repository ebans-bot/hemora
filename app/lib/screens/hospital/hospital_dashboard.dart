// Tableau de bord du personnel hospitalier.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../shared/request_create_dialog.dart';
import '../shared/request_detail.dart';
import 'hospital_proposals.dart';

class HospitalDashboardData {
  const HospitalDashboardData({
    required this.hospital,
    required this.requests,
    required this.stock,
    required this.appointments,
    required this.proposals,
    required this.epidemics,
    required this.subscribers,
  });

  final Hospital? hospital;
  final List<BloodRequest> requests;
  final List<StockItem> stock;
  final List<Appointment> appointments;
  final List<Proposal> proposals;
  final List<EpidemicAlert> epidemics;
  final int subscribers;
}

class HospitalDashboardScreen extends StatelessWidget {
  const HospitalDashboardScreen({super.key, required this.session});

  final SessionController session;

  Future<HospitalDashboardData> _load() async {
    final results = await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        session.api('profile_get'),
        session.api('request_list', <String, dynamic>{'scope': 'hospital'}),
        session.api('stock_list'),
        session.api('appointment_list', <String, dynamic>{'scope': 'hospital'}),
        session.api('proposal_list', <String, dynamic>{'status': 'pending'}),
        session.api('epidemic_list', <String, dynamic>{'status': 'pending'}),
        session.api('staff_subscribers'),
      ],
    );
    final profile = results[0];
    Hospital? hospital;
    if (profile['hospital'] is Map) {
      hospital = Hospital.fromJson(asMap(profile['hospital']));
      session.hospital = hospital;
    }
    final requests = asMapList(results[1]['requests'])
        .map(BloodRequest.fromJson)
        .toList();
    return HospitalDashboardData(
      hospital: hospital,
      requests: requests,
      stock: asMapList(results[2]['items']).map(StockItem.fromJson).toList(),
      appointments: asMapList(results[3]['appointments'])
          .map(Appointment.fromJson)
          .toList(),
      proposals: asMapList(results[4]['proposals'])
          .map(Proposal.fromJson)
          .toList(),
      epidemics: asMapList(results[5]['alerts'])
          .map(EpidemicAlert.fromJson)
          .toList(),
      subscribers: asMapList(results[6]['donors']).length,
    );
  }

  /// Ouvre la file des propositions avec sa propre barre : l'écran est un
  /// onglet de la coquille et n'a donc pas de Scaffold.
  void _openProposals(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Propositions reçues')),
          body: HospitalProposalsScreen(session: session),
        ),
      ),
    );
  }

  Future<void> _createRequest(
    BuildContext context,
    Future<void> Function() refresh,
  ) async {
    final request = await showRequestCreateDialog(context, session);
    if (request == null || !context.mounted) return;
    showAppMessage(
      context,
      'Demande créée : alerte lancée auprès des donneurs compatibles.',
    );
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<HospitalDashboardData>(
      session: session,
      loader: _load,
      builder:
          (
            BuildContext context,
            HospitalDashboardData data,
            Future<void> Function() refresh,
          ) {
            final activeRequests =
                data.requests.where((BloodRequest r) => r.isActive).toList()
                  ..sort(
                    (BloodRequest a, BloodRequest b) =>
                        (b.createdAt ?? DateTime(2000)).compareTo(
                          a.createdAt ?? DateTime(2000),
                        ),
                  );
            final lowStock = data.stock
                .where((StockItem item) => item.lowLevel)
                .toList();
            final totalUnits = data.stock.fold<int>(
              0,
              (int sum, StockItem item) => sum + item.units,
            );
            final upcoming =
                data.appointments.where((Appointment a) {
                  final at = a.scheduledAt;
                  return at != null &&
                      at.isAfter(
                        DateTime.now().subtract(const Duration(hours: 1)),
                      ) &&
                      (a.status == 'booked' || a.status == 'checked_in');
                }).toList()..sort(
                  (Appointment a, Appointment b) =>
                      a.scheduledAt!.compareTo(b.scheduledAt!),
                );
            final pendingProposals =
                data.proposals.where((Proposal p) => p.isPending).toList()
                  ..sort(
                    (Proposal a, Proposal b) => (b.createdAt ?? DateTime(2000))
                        .compareTo(a.createdAt ?? DateTime(2000)),
                  );
            final pendingEpidemics = data.epidemics
                .where((EpidemicAlert a) => a.status == 'pending')
                .toList();

            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: <Widget>[
                  HeroHeader(
                    title: data.hospital?.name ?? 'Hôpital',
                    subtitle: data.hospital == null
                        ? 'Compte non rattaché à un centre.'
                        : '${data.hospital!.city} · ${data.hospital!.openHours}',
                    icon: Icons.local_hospital_outlined,
                    trailing: FilledButton.icon(
                      onPressed: () => _createRequest(context, refresh),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Nouvelle demande'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _StatGrid(
                    children: <Widget>[
                      StatCard(
                        value: '${activeRequests.length}',
                        label: 'Demandes actives',
                        color: hemoraRed,
                        icon: Icons.bloodtype_outlined,
                      ),
                      StatCard(
                        value: '$totalUnits',
                        label: 'Poches en stock',
                        color: hemoraGreen,
                        icon: Icons.inventory_2_outlined,
                      ),
                      StatCard(
                        value: '${lowStock.length}',
                        label: 'Groupes bas',
                        color: hemoraAmber,
                        icon: Icons.warning_amber_outlined,
                      ),
                      StatCard(
                        value: '${upcoming.length}',
                        label: 'Rendez-vous à venir',
                        color: hemoraBlue,
                        icon: Icons.event_outlined,
                      ),
                      StatCard(
                        value: '${pendingProposals.length}',
                        label: 'Propositions',
                        color: const Color(0xFF4527A0),
                        icon: Icons.mark_email_unread_outlined,
                      ),
                      StatCard(
                        value: '${pendingEpidemics.length}',
                        label: 'Alertes à valider',
                        color: hemoraAmber,
                        icon: Icons.coronavirus_outlined,
                      ),
                    ],
                  ),
                  if (pendingProposals.isNotEmpty) ...<Widget>[
                    SectionHeader(
                      title: 'Propositions à valider',
                      subtitle:
                          '${pendingProposals.length} client(s) proposent un don ou une collecte.',
                      trailing: TextButton(
                        onPressed: () => _openProposals(context),
                        child: const Text('Traiter'),
                      ),
                    ),
                    ...pendingProposals.take(3).map((Proposal proposal) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          onTap: () => _openProposals(context),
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
                                      '${proposal.clientName.isEmpty ? 'Client' : proposal.clientName}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      proposal.isDonation
                                          ? '${proposal.group} · ${frDate(proposal.preferredAt)}'
                                          : '${proposal.zone} · ${proposal.participants} participant(s)',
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
                  ],
                  SectionHeader(
                    title: 'Demandes de sang actives',
                    subtitle:
                        'Le rayon s’élargit automatiquement sans réponse.',
                    trailing: TextButton(
                      onPressed: () => _createRequest(context, refresh),
                      child: const Text('Créer'),
                    ),
                  ),
                  if (activeRequests.isEmpty)
                    EmptyState(
                      icon: Icons.bloodtype_outlined,
                      title: 'Aucune demande active',
                      message:
                          'Créez une demande pour alerter les donneurs compatibles autour du centre.',
                      action: FilledButton.icon(
                        onPressed: () => _createRequest(context, refresh),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Créer une demande'),
                      ),
                    )
                  else
                    ...activeRequests
                        .take(5)
                        .map(
                          (BloodRequest request) => Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: _RequestTile(
                              request: request,
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RequestDetailScreen(
                                      session: session,
                                      requestId: request.id,
                                    ),
                                  ),
                                );
                                await refresh();
                              },
                            ),
                          ),
                        ),
                  const SectionHeader(
                    title: 'Stock à surveiller',
                    subtitle: 'Groupes sous le seuil de sécurité.',
                  ),
                  if (lowStock.isEmpty)
                    const InfoBanner(
                      message: 'Tous les groupes sont au-dessus du seuil.',
                      color: hemoraGreen,
                      icon: Icons.verified_outlined,
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: lowStock.take(8).map((StockItem item) {
                        return StatusChip(
                          label: '${item.group} · ${unitsLabel(item.units)}',
                          color: hemoraAmber,
                          icon: Icons.warning_amber_outlined,
                        );
                      }).toList(),
                    ),
                  SectionHeader(
                    title: 'Prochains rendez-vous',
                    subtitle:
                        '${data.subscribers} donneur(s) abonné(s) au centre.',
                  ),
                  if (upcoming.isEmpty)
                    const InfoBanner(
                      message: 'Aucun rendez-vous planifié pour le moment.',
                      color: hemoraBlue,
                      icon: Icons.event_available_outlined,
                    )
                  else
                    ...upcoming
                        .take(3)
                        .map(
                          (Appointment appointment) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: AppCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              child: Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.event,
                                    size: 18,
                                    color: hemoraBlue,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      '${frDateTime(appointment.scheduledAt)} · ${appointment.donorName}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  StatusChip(
                                    label: appointmentStatusLabel(
                                      appointment.status,
                                    ),
                                    color: appointment.status == 'booked'
                                        ? hemoraBlue
                                        : hemoraGreen,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                  if (pendingEpidemics.isNotEmpty) ...<Widget>[
                    const SectionHeader(
                      title: 'Alertes sanitaires à valider',
                      subtitle:
                          'Une alerte doit être vérifiée avant publication.',
                    ),
                    ...pendingEpidemics
                        .take(3)
                        .map(
                          (EpidemicAlert alert) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: AppCard(
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    Icons.coronavirus_outlined,
                                    color: epidemicLevelColor(alert.level),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '${alert.title} · ${alert.zone}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  StatusChip(
                                    label: epidemicLevelLabel(alert.level),
                                    color: epidemicLevelColor(alert.level),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                  ],
                ],
              ),
            );
          },
    );
  }
}

/// Grille de statistiques : six cartes sur une ligne en fenêtre large, trois
/// en tablette, deux sur téléphone.
class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        const double gap = 8;
        final double width = constraints.maxWidth;
                final int columns = width >= 1060 ? 6 : width >= 780 ? 3 : 2;
        final double itemWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: children
              .map(
                (Widget child) => SizedBox(width: itemWidth, child: child),
              )
              .toList(),
        );
      },
    );
  }
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.request, required this.onTap});

  final BloodRequest request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      borderColor: request.urgency == 'critical'
          ? const Color(0xFFC62828).withValues(alpha: 0.3)
          : hemoraLine,
      child: Row(
        children: <Widget>[
          BloodBadge(group: request.bloodGroup, rh: request.rh, size: 42),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${unitsLabel(request.units)} · '
                  '${request.patientName.isEmpty ? 'Patient non précisé' : request.patientName}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${urgencyLabel(request.urgency)} · rayon ${request.radiusKm.toStringAsFixed(0)} km · '
                  '${timeAgo(request.createdAt)}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF7A6C66),
                  ),
                ),
              ],
            ),
          ),
          StatusChip(
            label: requestStatusLabel(request.status),
            color: requestStatusColor(request.status),
          ),
        ],
      ),
    );
  }
}
