// Détail d'une demande de sang et des offres envoyées aux donneurs.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../state/session.dart';

class RequestDetailScreen extends StatefulWidget {
  const RequestDetailScreen({
    super.key,
    required this.session,
    required this.requestId,
  });

  final SessionController session;
  final String requestId;

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  late Future<RequestDetail> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<RequestDetail> _load() async {
    final data = await widget.session.api('request_get', <String, dynamic>{
      'id': widget.requestId,
    });
    return RequestDetail.fromJson(data);
  }

  Future<void> _reload() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _close(BloodRequest request, String status) async {
    final label = status == 'fulfilled' ? 'satisfaite' : 'annulée';
    final ok = await confirmAction(
      context,
      title: 'Clôturer la demande',
      message:
          'Marquer cette demande comme $label ? Les donneurs encore '
          'sollicités seront prévenus.',
      confirmLabel: 'Clôturer',
      destructive: status == 'cancelled',
    );
    if (!ok) return;
    try {
      await widget.session.api('request_close', <String, dynamic>{
        'id': request.id,
        'status': status,
      });
      if (!mounted) return;
      showAppMessage(context, 'Demande $label.');
      await _reload();
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Demande de sang')),
      body: FutureBuilder<RequestDetail>(
        future: _future,
        builder: (BuildContext context, AsyncSnapshot<RequestDetail> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorRetry(
              error: snapshot.error!,
              onRetry: () async => setState(() => _future = _load()),
            );
          }
          final detail = snapshot.data!;
          final request = detail.request;
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: <Widget>[
                HeroHeader(
                  title: '${request.group} · ${unitsLabel(request.units)}',
                  subtitle:
                      '${request.hospital} · urgence ${urgencyLabel(request.urgency).toLowerCase()}',
                  icon: Icons.bloodtype_outlined,
                  trailing: BloodBadge(
                    group: request.bloodGroup,
                    rh: request.rh,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    StatusChip(
                      label: requestStatusLabel(request.status),
                      color: requestStatusColor(request.status),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(
                      label: 'Rayon ${request.radiusKm.toStringAsFixed(0)} km',
                      color: hemoraBlue,
                      icon: Icons.radar,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      InfoRow(
                        label: 'Créée le',
                        value: frDateTime(request.createdAt),
                        icon: Icons.schedule,
                      ),
                      InfoRow(
                        label: 'Patient',
                        value: request.patientName.isEmpty
                            ? 'Non précisé'
                            : request.patientName,
                        icon: Icons.person_outline,
                      ),
                      InfoRow(
                        label: 'Hôpital',
                        value: request.hospital,
                        icon: Icons.local_hospital_outlined,
                      ),
                      InfoRow(
                        label: 'Paliers',
                        value:
                            '${request.tier} · ${request.accepted} acceptation(s)',
                        icon: Icons.filter_alt_outlined,
                      ),
                      if (request.closedAt != null)
                        InfoRow(
                          label: 'Clôturée le',
                          value: frDateTime(request.closedAt),
                          icon: Icons.lock_clock,
                        ),
                      if (request.note.isNotEmpty)
                        InfoRow(
                          label: 'Précisions',
                          value: request.note,
                          icon: Icons.notes_outlined,
                        ),
                    ],
                  ),
                ),
                const SectionHeader(
                  title: 'Donneurs sollicités',
                  subtitle: 'Les offres s’élargissent automatiquement par anneaux de distance.',
                ),
                if (detail.offers.isEmpty)
                  const EmptyState(
                    icon: Icons.people_outline,
                    title: 'Aucune offre pour le moment',
                    message: 'Le moteur élargit le rayon tant qu’aucun donneur compatible ne répond.',
                  )
                else
                  ...detail.offers.map((OfferView view) {
                    final donor = view.donor;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: AppCard(
                        child: Row(
                          children: <Widget>[
                            BloodBadge(
                              group: donor?.bloodGroup ?? '—',
                              rh: donor?.rh,
                              size: 40,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    donor?.fullName.isEmpty == false
                                        ? donor!.fullName
                                        : 'Donneur ${view.offer.donorId}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${donor?.city.isNotEmpty == true ? donor!.city : 'Ville inconnue'} · '
                                    '${donor?.phone.isNotEmpty == true ? donor!.phone : 'téléphone masqué'}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF7A6C66),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Palier ${view.offer.tier} · '
                                    '${view.offer.channel == 'sms' ? 'SMS de secours' : 'notification'} · '
                                    '${timeAgo(view.offer.sentAt)}',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: Color(0xFF8D7E77),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusChip(
                              label: offerStatusLabel(view.offer.status),
                              color: view.offer.status == 'accepted'
                                  ? hemoraGreen
                                  : view.offer.status == 'declined'
                                  ? hemoraRed
                                  : hemoraAmber,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 16),
                if (request.isActive &&
                    (widget.session.user?.isHospital ?? false)) ...<Widget>[
                  OutlinedButton.icon(
                      onPressed: () => _close(request, 'fulfilled'),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Marquer comme satisfaite'),
                    ),
                    const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => _close(request, 'cancelled'),
                    icon: const Icon(Icons.cancel_outlined, color: hemoraRed),
                    label: const Text(
                      'Annuler la demande',
                      style: TextStyle(color: hemoraRed),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
