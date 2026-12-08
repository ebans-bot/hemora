// Espace client : proposer un don ou une collecte à un hôpital (D2).
//
// Le client prend l'initiative : il remplit un formulaire adressé à un centre
// de santé enregistré, puis suit l'état de ses propositions. Rien n'est
// planifié avant la décision de l'hôpital, qui peut accepter (et fixer le
// créneau) ou refuser avec un motif.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/pickers.dart';

class _ProposeData {
  const _ProposeData({required this.hospitals, required this.proposals});

  final List<Hospital> hospitals;
  final List<Proposal> proposals;
}

class ClientProposeScreen extends StatefulWidget {
  const ClientProposeScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<ClientProposeScreen> createState() => _ClientProposeScreenState();
}

class _ClientProposeScreenState extends State<ClientProposeScreen> {
  final TextEditingController _slotHint = TextEditingController();
  final TextEditingController _zone = TextEditingController();
  final TextEditingController _message = TextEditingController();

  String _kind = 'donation';
  String _group = 'O';
  String _rh = '-';
  String? _hospitalId;
  DateTime? _preferredAt;
  int _participants = 5;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final donor = widget.session.donor;
    if (donor != null) {
      if (donor.bloodGroup.isNotEmpty) _group = donor.bloodGroup;
      if (donor.rh.isNotEmpty) _rh = donor.rh;
      if (donor.city.isNotEmpty) _zone.text = donor.city;
    }
  }

  @override
  void dispose() {
    _slotHint.dispose();
    _zone.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<_ProposeData> _load() async {
    final results = await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        widget.session.api('hospital_list', <String, dynamic>{
          'validated_only': true,
        }),
        widget.session.api('proposal_list'),
      ],
    );
    final hospitals = asMapList(results[0]['hospitals'])
        .map(Hospital.fromJson)
        .toList();
    final proposals = asMapList(results[1]['proposals'])
        .map(Proposal.fromJson)
        .toList();
    return _ProposeData(hospitals: hospitals, proposals: proposals);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _preferredAt ?? now.add(const Duration(days: 3)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 180)),
      helpText: _kind == 'donation' ? 'Date souhaitée du don' : 'Date de la collecte',
    );
    if (picked == null) return;
    setState(() => _preferredAt = picked);
  }

  Future<void> _submit(
    Future<void> Function() refresh,
    String? hospitalId,
  ) async {
    if (hospitalId == null || hospitalId.isEmpty) {
      setState(() => _error = 'Choisissez l’hôpital destinataire.');
      return;
    }
    if (_kind == 'campaign' && _zone.text.trim().isEmpty) {
      setState(() => _error = 'Indiquez la zone ou le lieu de la collecte.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.api('proposal_create', <String, dynamic>{
        'hospital_id': hospitalId,
        'kind': _kind,
        if (_kind == 'donation') 'blood_group': _group,
        if (_kind == 'donation') 'rh': _rh,
        if (_preferredAt != null)
          'preferred_at': _preferredAt!.toUtc().toIso8601String(),
        if (_slotHint.text.trim().isNotEmpty) 'slot_hint': _slotHint.text.trim(),
        if (_kind == 'campaign') 'zone': _zone.text.trim(),
        if (_kind == 'campaign') 'participants': _participants,
        if (_message.text.trim().isNotEmpty) 'message': _message.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _busy = false;
        _preferredAt = null;
        _slotHint.clear();
        _message.clear();
      });
      showAppMessage(
        context,
        'Proposition envoyée. L’hôpital décide, puis vous êtes prévenu.',
      );
      await refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(error);
      });
    }
  }

  Future<void> _cancel(Proposal proposal, Future<void> Function() refresh) async {
    final ok = await confirmAction(
      context,
      title: 'Retirer la proposition',
      message:
          'Cette proposition sera annulée et l’hôpital ne pourra plus l’accepter.',
      confirmLabel: 'Retirer',
      destructive: true,
    );
    if (!ok) return;
    try {
      await widget.session.api('proposal_cancel', <String, dynamic>{
        'id': proposal.id,
      });
      if (!mounted) return;
      showAppMessage(context, 'Proposition retirée.');
      await refresh();
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<_ProposeData>(
      session: widget.session,
      loader: _load,
      builder: (BuildContext context, _ProposeData data, Future<void> Function() refresh) {
        final pending = data.proposals.where((Proposal p) => p.isPending).toList();
        final hospitalId = _hospitalId ??
            (data.hospitals.isEmpty ? null : data.hospitals.first.id);
        return RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: <Widget>[
              HeroHeader(
                title: 'Proposer à un hôpital',
                subtitle:
                    'Un don ou une collecte : c’est l’hôpital qui valide et fixe '
                    'le rendez-vous.',
                icon: Icons.send_outlined,
              ),
              const SizedBox(height: 12),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SegmentedButton<String>(
                      segments: const <ButtonSegment<String>>[
                        ButtonSegment<String>(
                          value: 'donation',
                          label: Text('Don de sang'),
                          icon: Icon(Icons.water_drop_outlined, size: 16),
                        ),
                        ButtonSegment<String>(
                          value: 'campaign',
                          label: Text('Collecte'),
                          icon: Icon(Icons.campaign_outlined, size: 16),
                        ),
                      ],
                      selected: <String>{_kind},
                      showSelectedIcon: false,
                      onSelectionChanged: _busy
                          ? null
                          : (Set<String> values) =>
                                setState(() => _kind = values.first),
                    ),
                    const SizedBox(height: 14),
                    LabeledField(
                      label: 'Hôpital destinataire',
                      child: DropdownButtonFormField<String>(
                        initialValue: hospitalId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.local_hospital_outlined),
                          isDense: true,
                        ),
                        items: data.hospitals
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
                            : (String? value) =>
                                  setState(() => _hospitalId = value),
                      ),
                    ),
                    if (data.hospitals.isEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      const InfoBanner(
                        message:
                            'Aucun hôpital validé pour le moment. Réessayez une '
                            'fois un centre enregistré.',
                        color: hemoraAmber,
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (_kind == 'donation') ...<Widget>[
                      const Text(
                        'Groupe sanguin proposé',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF6B5F5A),
                        ),
                      ),
                      const SizedBox(height: 6),
                      BloodGroupSelector(
                        group: _group,
                        rh: _rh,
                        enabled: !_busy,
                        onGroupChanged: (String value) =>
                            setState(() => _group = value),
                        onRhChanged: (String value) =>
                            setState(() => _rh = value),
                      ),
                      const SizedBox(height: 14),
                      LabeledField(
                        label: 'Créneau préféré (facultatif)',
                        child: TextField(
                          controller: _slotHint,
                          enabled: !_busy,
                          decoration: const InputDecoration(
                            hintText: 'Matin, après 17 h, samedi…',
                            prefixIcon: Icon(Icons.schedule),
                            isDense: true,
                          ),
                        ),
                      ),
                    ] else ...<Widget>[
                      LabeledField(
                        label: 'Zone ou lieu de la collecte',
                        child: TextField(
                          controller: _zone,
                          enabled: !_busy,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            hintText: 'Quartier, entreprise, paroisse…',
                            prefixIcon: Icon(Icons.place_outlined),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          const Expanded(
                            child: Text(
                              'Participants estimés',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF6B5F5A),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _busy || _participants <= 1
                                ? null
                                : () => setState(() => _participants--),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text(
                            '$_participants',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          IconButton(
                            onPressed: _busy || _participants >= 500
                                ? null
                                : () => setState(() => _participants++),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    LabeledField(
                      label: 'Date souhaitée',
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _pickDate,
                        icon: const Icon(Icons.event_outlined, size: 18),
                        label: Text(
                          _preferredAt == null
                              ? 'Choisir une date'
                              : frDate(_preferredAt),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _message,
                      enabled: !_busy,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Message à l’hôpital (facultatif)',
                        hintText: 'Contexte, disponibilité, questions…',
                        prefixIcon: Icon(Icons.notes_outlined),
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
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _submit(refresh, hospitalId),
                        icon: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send),
                        label: Text(_busy ? 'Envoi…' : 'Envoyer la proposition'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Votre proposition n’est pas un rendez-vous : l’hôpital '
                      'doit l’accepter avant toute planification.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF9A8C85),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              SectionHeader(
                title: 'Mes propositions',
                subtitle: pending.isEmpty
                    ? '${data.proposals.length} proposition(s) au total.'
                    : '${pending.length} en attente de la décision de l’hôpital.',
              ),
              if (data.proposals.isEmpty)
                const EmptyState(
                  icon: Icons.mark_email_unread_outlined,
                  title: 'Aucune proposition',
                  message:
                      'Proposez un don ou organisez une collecte : le centre de '
                      'santé choisira le créneau.',
                )
              else
                ...data.proposals.map(
                  (Proposal proposal) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: _ProposalCard(
                      proposal: proposal,
                      onCancel: proposal.isPending
                          ? () => _cancel(proposal, refresh)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ProposalCard extends StatelessWidget {
  const _ProposalCard({required this.proposal, this.onCancel});

  final Proposal proposal;
  final VoidCallback? onCancel;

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
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: hemoraRed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  proposal.isDonation
                      ? Icons.water_drop_outlined
                      : Icons.campaign_outlined,
                  color: hemoraRed,
                  size: 19,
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
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      proposal.hospital,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF6B5F5A),
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(label: proposalStatusLabel(proposal.status), color: color),
            ],
          ),
          const SizedBox(height: 10),
          InfoRow(
            label: 'Envoyée le',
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
              label: 'Réponse',
              value: proposal.decisionNote,
              icon: Icons.reply_outlined,
            ),
          if (proposal.status == 'accepted')
            InfoRow(
              label: proposal.isDonation ? 'Rendez-vous' : 'Campagne',
              value: proposal.isDonation
                  ? (proposal.appointmentId.isEmpty
                        ? 'Créé par l’hôpital'
                        : 'Planifié — voir mes rendez-vous')
                  : (proposal.campaignId.isEmpty
                        ? 'Créée par l’hôpital'
                        : 'Campagne publiée par l’hôpital'),
              icon: Icons.check_circle_outline,
            ),
          if (onCancel != null) ...<Widget>[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onCancel,
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('Retirer'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
