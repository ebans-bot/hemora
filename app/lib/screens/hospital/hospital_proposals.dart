// File des propositions reçues par l'hôpital (docs/modifications-v2.md, D2).
//
// Un client propose un don ou une collecte ; l'hôpital accepte (et fixe le
// créneau, ou crée la campagne) ou refuse avec un motif. Chaque proposition
// n'est décidée qu'une fois.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';

class HospitalProposalsScreen extends StatefulWidget {
  const HospitalProposalsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalProposalsScreen> createState() =>
      _HospitalProposalsScreenState();
}

class _HospitalProposalsScreenState extends State<HospitalProposalsScreen> {
  /// Filtre courant : `pending` par défaut (la file à traiter), vide = tout.
  String _status = 'pending';

  /// Proposition sélectionnée dans la colonne de gauche (grand écran).
  String? _selectedId;

  Future<List<Proposal>> _load() async {
    final data = await widget.session.api('proposal_list', <String, dynamic>{
      if (_status.isNotEmpty) 'status': _status,
    });
    final proposals = asMapList(data['proposals'])
        .map(Proposal.fromJson)
        .toList()
      ..sort(
        (Proposal a, Proposal b) => (b.createdAt ?? DateTime(2000)).compareTo(
          a.createdAt ?? DateTime(2000),
        ),
      );
    return proposals;
  }

  Future<void> _accept(Proposal proposal, Future<void> Function() refresh) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: proposal.preferredAt ?? now.add(const Duration(days: 3)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      helpText: proposal.isDonation
          ? 'Créneau du rendez-vous'
          : 'Début de la campagne',
    );
    if (picked == null || !mounted) return;
    final slot = DateTime(picked.year, picked.month, picked.day, 9);
    try {
      await widget.session.api('proposal_decide', <String, dynamic>{
        'id': proposal.id,
        'accept': true,
        'scheduled_at': slot.toUtc().toIso8601String(),
      });
      if (!mounted) return;
      showAppMessage(
        context,
        proposal.isDonation
            ? 'Proposition acceptée : rendez-vous fixé le ${frDate(slot)}.'
            : 'Proposition acceptée : la campagne est créée.',
      );
      await refresh();
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    }
  }

  Future<void> _refuse(Proposal proposal, Future<void> Function() refresh) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => const _ReasonDialog(),
    );
    if (reason == null || !mounted) return;
    try {
      await widget.session.api('proposal_decide', <String, dynamic>{
        'id': proposal.id,
        'accept': false,
        'note': reason,
      });
      if (!mounted) return;
      showAppMessage(context, 'Proposition refusée, motif transmis au client.');
      await refresh();
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    }
  }

  /// Filtres de la file, utilisés en une comme en deux colonnes.
  Widget _filters() => Row(
    children: <Widget>[
      ChoiceChip(
        label: const Text('À traiter'),
        selected: _status == 'pending',
        onSelected: (_) => setState(() => _status = 'pending'),
      ),
      const SizedBox(width: 8),
      ChoiceChip(
        label: const Text('Toutes'),
        selected: _status.isEmpty,
        onSelected: (_) => setState(() => _status = ''),
      ),
    ],
  );

  /// Carte d'une proposition, avec les décisions permises par son statut.
  Widget _card(Proposal proposal, Future<void> Function() refresh) {
    return _ProposalQueueCard(
      proposal: proposal,
      onAccept: proposal.isPending ? () => _accept(proposal, refresh) : null,
      onRefuse: proposal.isPending ? () => _refuse(proposal, refresh) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<List<Proposal>>(
      // Le filtre change le chargeur : la clé force un rechargement.
      key: ValueKey<String>(_status),
      session: widget.session,
      loader: _load,
      builder:
          (
            BuildContext context,
            List<Proposal> proposals,
            Future<void> Function() refresh,
          ) {
            final Widget list = RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: <Widget>[
                  HeroHeader(
                    title: '${proposals.length} proposition(s)',
                    subtitle: _status == 'pending'
                        ? 'À valider avant tout rendez-vous.'
                        : 'Historique des propositions reçues.',
                    icon: Icons.mark_email_unread_outlined,
                  ),
                  const SizedBox(height: 10),
                  _filters(),
                  const SizedBox(height: 10),
                  if (proposals.isEmpty)
                    EmptyState(
                      icon: Icons.mark_email_read_outlined,
                      title: _status == 'pending'
                          ? 'Aucune proposition en attente'
                          : 'Aucune proposition',
                      message:
                          'Les clients peuvent proposer un don ou une collecte '
                          'depuis leur application.',
                    )
                  else
                    ...proposals.map(
                      (Proposal proposal) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _card(proposal, refresh),
                      ),
                    ),
                ],
              ),
            );
            if (proposals.isEmpty || !isTwoPane(context)) return list;
            final Proposal selected = proposals.firstWhere(
              (Proposal proposal) => proposal.id == _selectedId,
              orElse: () => proposals.first,
            );
            return TwoPaneLayout(
              side: SideList(
                title: '${proposals.length} proposition(s)',
                toolbar: _filters(),
                itemCount: proposals.length,
                itemBuilder: (BuildContext context, int index) {
                  final Proposal proposal = proposals[index];
                  return SelectableTile(
                    selected: proposal.id == selected.id,
                    onTap: () => setState(() => _selectedId = proposal.id),
                    icon: proposal.isDonation
                        ? Icons.water_drop_outlined
                        : Icons.campaign_outlined,
                    iconColor: hemoraRed,
                    title:
                        '${proposalKindLabel(proposal.kind)} · '
                        '${proposal.isDonation ? proposal.group : proposal.zone}',
                    subtitle: proposal.clientName.isEmpty
                        ? 'Client ${proposal.clientId}'
                        : proposal.clientName,
                    trailing: StatusChip(
                      label: proposalStatusLabel(proposal.status),
                      color: proposalStatusColor(proposal.status),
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
                          '${proposalKindLabel(selected.kind)} · '
                          '${selected.isDonation ? selected.group : selected.zone}',
                      subtitle: selected.clientName.isEmpty
                          ? 'Client ${selected.clientId}'
                          : selected.clientName,
                    ),
                    const SizedBox(height: 12),
                    _card(selected, refresh),
                  ],
                ),
              ),
            );
          },
    );
  }
}

class _ProposalQueueCard extends StatelessWidget {
  const _ProposalQueueCard({
    required this.proposal,
    this.onAccept,
    this.onRefuse,
  });

  final Proposal proposal;
  final VoidCallback? onAccept;
  final VoidCallback? onRefuse;

  @override
  Widget build(BuildContext context) {
    final color = proposalStatusColor(proposal.status);
    return AppCard(
      borderColor: proposal.isPending
          ? color.withValues(alpha: 0.35)
          : hemoraLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: hemoraRed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  proposal.isDonation
                      ? Icons.water_drop_outlined
                      : Icons.campaign_outlined,
                  color: hemoraRed,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${proposalKindLabel(proposal.kind)} · '
                      '${proposal.isDonation ? proposal.group : proposal.zone}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      proposal.clientName.isEmpty
                          ? 'Client ${proposal.clientId}'
                          : proposal.clientName,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B5F5A),
                      ),
                    ),
                    if (proposal.clientPhone.isNotEmpty)
                      Text(
                        proposal.clientPhone,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF8D7E77),
                        ),
                      ),
                  ],
                ),
              ),
              StatusChip(
                label: proposalStatusLabel(proposal.status),
                color: color,
              ),
            ],
          ),
          const SizedBox(height: 10),
          InfoRow(
            label: 'Reçue le',
            value: frDateTime(proposal.createdAt),
            icon: Icons.schedule,
          ),
          if (proposal.preferredAt != null)
            InfoRow(
              label: 'Date souhaitée',
              value: frDate(proposal.preferredAt),
              icon: Icons.event_outlined,
            ),
          if (proposal.slotHint.isNotEmpty)
            InfoRow(
              label: 'Créneau',
              value: proposal.slotHint,
              icon: Icons.access_time,
            ),
          if (proposal.participants > 0)
            InfoRow(
              label: 'Participants',
              value: '${proposal.participants}',
              icon: Icons.groups_outlined,
            ),
          if (proposal.message.isNotEmpty)
            InfoRow(
              label: 'Message',
              value: proposal.message,
              icon: Icons.notes_outlined,
            ),
          if (proposal.decisionNote.isNotEmpty)
            InfoRow(
              label: 'Motif du refus',
              value: proposal.decisionNote,
              icon: Icons.reply_outlined,
            ),
          if (proposal.decidedAt != null)
            InfoRow(
              label: 'Décidée le',
              value: frDateTime(proposal.decidedAt),
              icon: Icons.verified_outlined,
            ),
          if (onAccept != null && onRefuse != null) ...<Widget>[
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onAccept,
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(proposal.isDonation ? 'Accepter' : 'Créer la collecte'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onRefuse,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Refuser'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Saisie du motif de refus : le serveur exige un refus motivé.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final TextEditingController _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _confirm() {
    final value = _note.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'Le motif est obligatoire.');
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Refuser la proposition'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _note,
              maxLines: 3,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Motif du refus',
                hintText: 'Créneau indisponible, stock suffisant…',
              ),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              InfoBanner(
                message: _error!,
                color: hemoraRed,
                icon: Icons.error_outline,
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF8E1616)),
          onPressed: _confirm,
          child: const Text('Refuser'),
        ),
      ],
    );
  }
}
