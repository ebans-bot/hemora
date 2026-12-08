// Alertes de don du client (carte D6, écran 3).
//
// L'accueil n'affiche que les six premières alertes ; cet écran liste toutes
// les sollicitations reçues avec les réponses possibles (accepter, ou décliner
// avec confirmation) et l'état de chaque demande.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';

class ClientAlertsScreen extends StatelessWidget {
  const ClientAlertsScreen({super.key, required this.session});

  final SessionController session;

  Future<List<OfferView>> _load() async {
    final data = await session.api('alert_list', <String, dynamic>{
      'only_pending': false,
    });
    return asMapList(data['alerts']).map(OfferView.fromJson).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Alertes de don')),
      body: AsyncSection<List<OfferView>>(
        session: session,
        loader: _load,
        builder:
            (
              BuildContext context,
              List<OfferView> alerts,
              Future<void> Function() refresh,
            ) {
              final pending = alerts
                  .where((OfferView view) => view.isAwaitingReply)
                  .toList();
              final answered = alerts
                  .where((OfferView view) => !view.isAwaitingReply)
                  .toList();
              return RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: <Widget>[
                    HeroHeader(
                      title: 'Alertes de don',
                      subtitle: pending.isEmpty
                          ? 'Aucune alerte n’attend votre réponse.'
                          : '${pending.length} alerte(s) attendent votre réponse.',
                      icon: Icons.notifications_active_outlined,
                    ),
                    const SizedBox(height: 12),
                    if (pending.isEmpty)
                      const InfoBanner(
                        message:
                            'Restez disponible : le moteur vous contactera '
                            'lorsqu’un centre proche aura besoin de votre groupe.',
                        color: hemoraGreen,
                        icon: Icons.check_circle_outline,
                      )
                    else ...[
                      const SectionHeader(
                        title: 'À répondre',
                        subtitle:
                            'Votre réponse est transmise à l’hôpital qui a lancé '
                            'la demande.',
                      ),
                      ...pending.map(
                        (OfferView view) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AlertCard(
                            view: view,
                            onRespond: (bool accept) => respondToOffer(
                              context,
                              session,
                              view,
                              accept,
                              refresh,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (answered.isNotEmpty) ...<Widget>[
                      const SectionHeader(
                        title: 'Historique',
                        subtitle: 'Alertes déjà traitées et demandes clôturées.',
                      ),
                      ...answered.map(
                        (OfferView view) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AlertCard(view: view),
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

/// Réponse à une alerte : acceptation immédiate, refus confirmé.
Future<void> respondToOffer(
  BuildContext context,
  SessionController session,
  OfferView view,
  bool accept,
  Future<void> Function() refresh,
) async {
  if (!accept) {
    final ok = await confirmAction(
      context,
      title: 'Indisponible',
      message:
          'Votre réponse sera transmise à l’hôpital. Vous pourrez de nouveau '
          'être sollicité pour une autre demande.',
      confirmLabel: 'Je ne peux pas',
    );
    if (!ok) return;
  }
  try {
    final data = await session.api('alert_response', <String, dynamic>{
      'offer_id': view.offer.id,
      'accept': accept,
    });
    if (!context.mounted) return;
    showAppMessage(
      context,
      str(data['message']).isEmpty
          ? (accept ? 'Merci, l’hôpital est prévenu.' : 'Réponse enregistrée.')
          : str(data['message']),
    );
    await refresh();
  } catch (error) {
    if (context.mounted) {
      showAppMessage(context, errorText(error), error: true);
    }
  }
}

/// Carte d'une alerte de don, partagée par l'accueil et l'écran dédié.
class AlertCard extends StatelessWidget {
  const AlertCard({super.key, required this.view, this.onRespond});

  final OfferView view;

  /// Nul quand la demande est déjà traitée : la carte affiche alors l'état.
  final ValueChanged<bool>? onRespond;

  @override
  Widget build(BuildContext context) {
    final request = view.request;
    final color = urgencyColor(request.urgency);
    return AppCard(
      borderColor: view.isAwaitingReply
          ? color.withValues(alpha: 0.35)
          : hemoraLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              BloodBadge(group: request.bloodGroup, rh: request.rh, size: 44),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${unitsLabel(request.units)} ${request.group} recherchée(s)',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      view.hospital.name,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B5F5A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${view.hospital.city} · à ${view.distanceKm.toStringAsFixed(1)} km · '
                      '${timeAgo(view.offer.sentAt)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF8D7E77),
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(label: urgencyLabel(request.urgency), color: color),
            ],
          ),
          if (request.note.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              request.note,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF5F5550),
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (onRespond != null)
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => onRespond!(true),
                    icon: const Icon(Icons.favorite, size: 18),
                    label: const Text('Je donne'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => onRespond!(false),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Indisponible'),
                  ),
                ),
              ],
            )
          else
            Row(
              children: <Widget>[
                StatusChip(
                  label: offerStatusLabel(view.offer.status),
                  color: view.offer.status == 'accepted'
                      ? hemoraGreen
                      : view.offer.status == 'declined'
                      ? hemoraRed
                      : hemoraAmber,
                ),
                const Spacer(),
                Text(
                  'Réponse le ${frDateTime(view.offer.respondedAt)}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF8D7E77),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
