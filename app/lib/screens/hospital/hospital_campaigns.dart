// Campagnes du centre : collectes, dépistages et sensibilisation.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/pickers.dart';
import '../../widgets/remote_image.dart';

const List<String> _campaignThemes = <String>[
  'Don de sang',
  'Dépistage',
  'Sensibilisation',
  'Vaccination',
  'Santé maternelle',
];

const Map<String, String> _audienceLabels = <String, String>{
  'all': 'Tout public',
  'adults': 'Adultes',
  'pregnant': 'Femmes enceintes',
  'children': 'Enfants',
  'infants': 'Nourrissons',
};

class HospitalCampaignsScreen extends StatefulWidget {
  const HospitalCampaignsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalCampaignsScreen> createState() =>
      _HospitalCampaignsScreenState();
}

class _HospitalCampaignsScreenState extends State<HospitalCampaignsScreen> {
  String _filter = 'all';
  int _reloadToken = 0;

  Future<List<Campaign>> _load() async {
    final hospitalId = widget.session.hospital?.id ?? '';
    final data = await widget.session.api('campaign_list', <String, dynamic>{
      if (hospitalId.isNotEmpty) 'hospital_id': hospitalId,
    });
    final items = asMapList(data['campaigns']).map(Campaign.fromJson).toList();
    items.sort(
      (Campaign a, Campaign b) => (b.startsAt ?? DateTime(2000)).compareTo(
        a.startsAt ?? DateTime(2000),
      ),
    );
    return items;
  }

  Future<void> _openCreate() async {
    final campaign = await showDialog<Campaign>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) =>
          _CampaignForm(session: widget.session),
    );
    if (!mounted || campaign == null) return;
    showAppMessage(context, 'Campagne « ${campaign.title} » créée.');
    setState(() => _reloadToken++);
  }

  @override
  Widget build(BuildContext context) {
    // Sur grand écran, le formulaire reste affiché à côté de la liste.
    final bool wide = isTwoPane(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Campagnes'),
        actions: <Widget>[
          if (!wide)
            IconButton(
              tooltip: 'Nouvelle campagne',
              onPressed: _openCreate,
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: AsyncSection<List<Campaign>>(
        key: ValueKey<int>(_reloadToken),
        session: widget.session,
        loader: _load,
        builder:
            (
              BuildContext context,
              List<Campaign> campaigns,
              Future<void> Function() refresh,
            ) {
              final now = DateTime.now();
              final filtered = campaigns.where((Campaign campaign) {
                final start = campaign.startsAt;
                final end = campaign.endsAt;
                if (_filter == 'upcoming') {
                  return start == null || end == null || end.isAfter(now);
                }
                if (_filter == 'past') {
                  return end != null && end.isBefore(now);
                }
                return true;
              }).toList();

              final Widget list = RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  children: <Widget>[
                    HeroHeader(
                      title: 'Campagnes du centre',
                      subtitle: widget.session.hospital?.name ?? 'Collectes, dépistages et actions de sensibilisation.',
                      icon: Icons.campaign_outlined,
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: SegmentedButton<String>(
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'all',
                            label: Text('Toutes'),
                          ),
                          ButtonSegment<String>(
                            value: 'upcoming',
                            label: Text('À venir'),
                          ),
                          ButtonSegment<String>(
                            value: 'past',
                            label: Text('Terminées'),
                          ),
                        ],
                        selected: <String>{_filter},
                        showSelectedIcon: false,
                        onSelectionChanged: (Set<String> values) =>
                            setState(() => _filter = values.first),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (filtered.isEmpty)
                      const EmptyState(
                        icon: Icons.campaign_outlined,
                        title: 'Aucune campagne',
                        message: 'Créez une campagne pour informer et mobiliser la population.',
                      )
                    else
                      ...filtered.map(
                        (Campaign campaign) => Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: _CampaignCard(campaign: campaign),
                        ),
                      ),
                  ],
                ),
              );
              if (!wide) return list;
              return TwoPaneLayout(
                side: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: _CampaignForm(
                    session: widget.session,
                    onCreated: (Campaign campaign) {
                      showAppMessage(
                        context,
                        'Campagne « ${campaign.title} » créée.',
                      );
                      refresh();
                    },
                  ),
                ),
                main: list,
              );
            },
      ),
      floatingActionButton: wide
          ? null
          : FloatingActionButton.extended(
              onPressed: _openCreate,
              icon: const Icon(Icons.add),
              label: const Text('Campagne'),
            ),
    );
  }
}

class _CampaignCard extends StatelessWidget {
  const _CampaignCard({required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    final audiences = campaign.audience
        .map((String value) => _audienceLabels[value] ?? audienceLabel(value))
        .toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (campaign.imageUrl.isNotEmpty) ...<Widget>[
            RemoteImage(
              url: campaign.imageUrl,
              height: 132,
              icon: Icons.campaign_outlined,
            ),
            const SizedBox(height: 10),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: hemoraGreen.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.campaign_outlined,
                  color: hemoraGreen,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      campaign.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      campaign.description.isEmpty
                          ? campaign.theme
                          : '${campaign.theme} · ${campaign.description}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF7A6C66),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              StatusChip(
                label: campaign.theme,
                color: hemoraGreen,
                icon: Icons.local_activity_outlined,
              ),
              if (campaign.proposalId.isNotEmpty)
                const StatusChip(
                  label: 'Proposée par un donneur',
                  color: hemoraAmber,
                  icon: Icons.handshake_outlined,
                ),
              if (campaign.freeScreening)
                const StatusChip(
                  label: 'Dépistage gratuit',
                  color: hemoraBlue,
                  icon: Icons.science_outlined,
                ),
              ...audiences
                  .take(3)
                  .map(
                    (String label) => StatusChip(
                      label: label,
                      color: const Color(0xFF6B5F5A),
                    ),
                  ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${frDate(campaign.startsAt)} → ${frDate(campaign.endsAt)}',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: hemoraInk,
            ),
          ),
          if (campaign.location.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Row(
              children: <Widget>[
                const Icon(
                  Icons.place_outlined,
                  size: 14,
                  color: Color(0xFF8D7E77),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    campaign.location,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF7A6C66),
                    ),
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

/// Formulaire de campagne : boîte de dialogue sur téléphone, panneau à gauche
/// sur grand écran (voir [TwoPaneLayout]).
class _CampaignForm extends StatefulWidget {
  const _CampaignForm({required this.session, this.onCreated});

  final SessionController session;

  /// Renseigné en mode panneau : appelé après création, sans fermer d'écran.
  final ValueChanged<Campaign>? onCreated;

  @override
  State<_CampaignForm> createState() => _CampaignFormState();
}

class _CampaignFormState extends State<_CampaignForm> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _location = TextEditingController();
  final TextEditingController _image = TextEditingController();

  String _theme = _campaignThemes.first;
  final Set<String> _audience = <String>{'all'};
  DateTime _startsAt = DateTime.now().add(const Duration(days: 1));
  DateTime _endsAt = DateTime.now().add(const Duration(days: 2));
  bool _freeScreening = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    _image.dispose();
    super.dispose();
  }

  /// Remet le panneau à zéro pour saisir la campagne suivante.
  void _reset() {
    _title.clear();
    _description.clear();
    _location.clear();
    _image.clear();
    _theme = _campaignThemes.first;
    _audience
      ..clear()
      ..add('all');
    _startsAt = DateTime.now().add(const Duration(days: 1));
    _endsAt = DateTime.now().add(const Duration(days: 2));
    _freeScreening = false;
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Le titre de la campagne est obligatoire.');
      return;
    }
    if (_endsAt.isBefore(_startsAt)) {
      setState(() => _error = 'La date de fin précède la date de début.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.session.api(
        'campaign_create',
        <String, dynamic>{
          'title': _title.text.trim(),
          'theme': _theme,
          'audience': _audience.toList(),
          'description': _description.text.trim(),
          'location': _location.text.trim(),
          'starts_at': _startsAt.toUtc().toIso8601String(),
          'ends_at': _endsAt.toUtc().toIso8601String(),
          'free_screening': _freeScreening,
          if (_image.text.trim().isNotEmpty) 'image_url': _image.text.trim(),
        },
      );
      if (!mounted) return;
      final campaign = Campaign.fromJson(asMap(data['campaign']));
      final onCreated = widget.onCreated;
      if (onCreated != null) {
        setState(() {
          _busy = false;
          _error = null;
          _reset();
        });
        onCreated(campaign);
        return;
      }
      Navigator.pop(context, campaign);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(error);
      });
    }
  }

  List<Widget> _fields() => <Widget>[
    TextField(
      controller: _title,
      enabled: !_busy,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        labelText: 'Titre',
        prefixIcon: Icon(Icons.title),
      ),
    ),
    const SizedBox(height: 12),
    DropdownButtonFormField<String>(
      initialValue: _theme,
      decoration: const InputDecoration(
        labelText: 'Thème',
        prefixIcon: Icon(Icons.local_activity_outlined),
      ),
      items: _campaignThemes
          .map(
            (String theme) =>
                DropdownMenuItem<String>(value: theme, child: Text(theme)),
          )
          .toList(),
      onChanged: _busy
          ? null
          : (String? value) => setState(() => _theme = value ?? _theme),
    ),
    const SizedBox(height: 12),
    const Text(
      'Public concerné',
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: Color(0xFF6B5F5A),
      ),
    ),
    const SizedBox(height: 6),
    Wrap(
      spacing: 6,
      runSpacing: 6,
      children: _audienceLabels.entries.map((
        MapEntry<String, String> entry,
      ) {
        final selected = _audience.contains(entry.key);
        return FilterChip(
          label: Text(entry.value),
          selected: selected,
          onSelected: _busy
              ? null
              : (bool value) => setState(() {
                  if (entry.key == 'all') {
                    _audience
                      ..clear()
                      ..add('all');
                    return;
                  }
                  _audience.remove('all');
                  if (value) {
                    _audience.add(entry.key);
                  } else {
                    _audience.remove(entry.key);
                  }
                  if (_audience.isEmpty) _audience.add('all');
                }),
        );
      }).toList(),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _description,
      enabled: !_busy,
      maxLines: 2,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        labelText: 'Description',
        prefixIcon: Icon(Icons.notes_outlined),
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _location,
      enabled: !_busy,
      decoration: const InputDecoration(
        labelText: 'Lieu',
        hintText: 'Centre-ville, quartier, école…',
        prefixIcon: Icon(Icons.place_outlined),
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _image,
      enabled: !_busy,
      keyboardType: TextInputType.url,
      decoration: const InputDecoration(
        labelText: 'Affiche de la campagne (URL)',
        hintText: 'https://exemple.org/affiche.jpg',
        helperText: 'Facultatif : visuel affiché aux clients dans Apprendre.',
        prefixIcon: Icon(Icons.image_outlined),
      ),
    ),
    const SizedBox(height: 12),
    DateTimeField(
      label: 'Début',
      value: _startsAt,
      onChanged: (DateTime value) => setState(() => _startsAt = value),
    ),
    const SizedBox(height: 10),
    DateTimeField(
      label: 'Fin',
      value: _endsAt,
      firstDate: _startsAt,
      onChanged: (DateTime value) => setState(() => _endsAt = value),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      value: _freeScreening,
      onChanged: _busy
          ? null
          : (bool value) => setState(() => _freeScreening = value),
      title: const Text('Dépistage gratuit', style: TextStyle(fontSize: 13)),
      subtitle: const Text(
        'Les participants sont reçus sans frais.',
        style: TextStyle(fontSize: 11),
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
  ];

  Widget _submitButton(String label) {
    return FilledButton.icon(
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
          : const Icon(Icons.send_outlined),
      label: Text(_busy ? 'Publication…' : label),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onCreated == null) {
      return AlertDialog(
        title: const Row(
          children: <Widget>[
            Icon(Icons.campaign_outlined, color: hemoraGreen),
            SizedBox(width: 10),
            Expanded(child: Text('Nouvelle campagne')),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _fields(),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          _submitButton('Créer'),
        ],
      );
    }
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.campaign_outlined, color: hemoraGreen),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Nouvelle campagne',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: hemoraInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ..._fields(),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: _submitButton('Créer la campagne'),
          ),
        ],
      ),
    );
  }
}
