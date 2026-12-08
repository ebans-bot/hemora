// Liste et création des demandes de sang de l'hôpital.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../shared/request_create_dialog.dart';
import '../shared/request_detail.dart';

class HospitalRequestsScreen extends StatelessWidget {
  const HospitalRequestsScreen({super.key, required this.session});

  final SessionController session;

  Future<List<BloodRequest>> _load() async {
    final data = await session.api('request_list', <String, dynamic>{
      'scope': 'hospital',
    });
    final items =
        asMapList(data['requests']).map(BloodRequest.fromJson).toList()..sort(
          (BloodRequest a, BloodRequest b) => (b.createdAt ?? DateTime(2000))
              .compareTo(a.createdAt ?? DateTime(2000)),
        );
    return items;
  }

  Future<void> _create(
    BuildContext context,
    Future<void> Function() refresh,
  ) async {
    final request = await showRequestCreateDialog(context, session);
    if (request == null || !context.mounted) return;
    showAppMessage(context, 'Demande créée, alerte lancée.');
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<List<BloodRequest>>(
      session: session,
      loader: _load,
      builder:
          (
            BuildContext context,
            List<BloodRequest> requests,
            Future<void> Function() refresh,
          ) {
            return _RequestsBody(
              session: session,
              requests: requests,
              refresh: refresh,
              onCreate: () => _create(context, refresh),
            );
          },
    );
  }
}

class _RequestsBody extends StatefulWidget {
  const _RequestsBody({
    required this.session,
    required this.requests,
    required this.refresh,
    required this.onCreate,
  });

  final SessionController session;
  final List<BloodRequest> requests;
  final Future<void> Function() refresh;
  final VoidCallback onCreate;

  @override
  State<_RequestsBody> createState() => _RequestsBodyState();
}

class _RequestsBodyState extends State<_RequestsBody> {
  int _filter = 0;

  @override
  Widget build(BuildContext context) {
    final active = widget.requests
        .where((BloodRequest r) => r.isActive)
        .toList();
    final closed = widget.requests
        .where((BloodRequest r) => !r.isActive)
        .toList();
    final visible = _filter == 0
        ? widget.requests
        : _filter == 1
        ? active
        : closed;

    return RefreshIndicator(
      onRefresh: widget.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: <Widget>[
          const HeroHeader(
            title: 'Demandes de sang',
            subtitle: 'Chaque demande déclenche le moteur de rayon croissant auprès des donneurs.',
            icon: Icons.bloodtype_outlined,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: widget.onCreate,
            icon: const Icon(Icons.add),
            label: const Text('Créer une demande'),
          ),
          const SizedBox(height: 10),
          // Filtres en puces : sur un écran étroit elles passent à la ligne au
          // lieu de déborder (une rangée de trois boutons fixes dépassait de
          // quelques pixels sur les petits téléphones).
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              ChoiceChip(
                label: Text('Toutes (${widget.requests.length})'),
                selected: _filter == 0,
                onSelected: (_) => setState(() => _filter = 0),
              ),
              ChoiceChip(
                label: Text('Actives (${active.length})'),
                selected: _filter == 1,
                onSelected: (_) => setState(() => _filter = 1),
              ),
              ChoiceChip(
                label: Text('Clôturées (${closed.length})'),
                selected: _filter == 2,
                onSelected: (_) => setState(() => _filter = 2),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (visible.isEmpty)
            EmptyState(
              icon: Icons.bloodtype_outlined,
              title: _filter == 1
                  ? 'Aucune demande active'
                  : 'Aucune demande enregistrée',
              message: 'Créez une demande pour mobiliser les donneurs compatibles autour du centre.',
            )
          else
            ...visible.map((BloodRequest request) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RequestDetailScreen(
                          session: widget.session,
                          requestId: request.id,
                        ),
                      ),
                    );
                    await widget.refresh();
                  },
                  borderColor: request.urgency == 'critical' && request.isActive
                      ? const Color(0xFFC62828).withValues(alpha: 0.3)
                      : hemoraLine,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          BloodBadge(
                            group: request.bloodGroup,
                            rh: request.rh,
                            size: 42,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        '${unitsLabel(request.units)} · '
                                        '${request.patientName.isEmpty ? 'Patient non précisé' : request.patientName}',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${timeAgo(request.createdAt)} · urgence '
                                  '${urgencyLabel(request.urgency).toLowerCase()} · '
                                  'rayon ${request.radiusKm.toStringAsFixed(0)} km',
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
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          // Les libellés de statut sont longs : ils passent à la
                          // ligne au lieu de pousser l'identifiant hors de la carte.
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: <Widget>[
                                StatusChip(
                                  label: requestStatusLabel(request.status),
                                  color: requestStatusColor(request.status),
                                ),
                                StatusChip(
                                  label: '${request.accepted} acceptation(s)',
                                  color: request.accepted > 0
                                      ? hemoraGreen
                                      : const Color(0xFF6B5F5A),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '#${request.id.replaceFirst('req_', '')}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFF9A8C85),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
