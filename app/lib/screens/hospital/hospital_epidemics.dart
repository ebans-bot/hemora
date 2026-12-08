// Alertes épidémiques : validation et publication par le personnel hospitalier.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import '../../widgets/remote_image.dart';

class HospitalEpidemicsScreen extends StatefulWidget {
  const HospitalEpidemicsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalEpidemicsScreen> createState() =>
      _HospitalEpidemicsScreenState();
}

class _HospitalEpidemicsScreenState extends State<HospitalEpidemicsScreen> {
  String _filter = 'pending';

  /// Alerte sélectionnée dans la colonne de gauche (grand écran).
  String? _selectedId;

  Future<List<EpidemicAlert>> _load() async {
    final data = await widget.session.api('epidemic_list', <String, dynamic>{
      if (_filter != 'all') 'status': _filter,
    });
    final items = asMapList(data['alerts'])
        .map(EpidemicAlert.fromJson)
        .toList();
    items.sort(
      (EpidemicAlert a, EpidemicAlert b) =>
          (b.publishedAt ?? b.createdAt ?? DateTime(2000)).compareTo(
            a.publishedAt ?? a.createdAt ?? DateTime(2000),
          ),
    );
    return items;
  }

  Future<void> _validate(
    EpidemicAlert alert,
    bool publish,
    Future<void> Function() refresh,
  ) async {
    final ok = await confirmAction(
      context,
      title: publish ? 'Publier l’alerte' : 'Rejeter l’alerte',
      message: publish
          ? 'L’alerte « ${alert.title} » sera publiée auprès de la population '
                'et des professionnels abonnés. Continuer ?'
          : 'L’alerte « ${alert.title} » sera rejetée et ne sera pas publiée.',
      confirmLabel: publish ? 'Publier' : 'Rejeter',
      destructive: !publish,
    );
    if (!ok || !mounted) return;
    try {
      await widget.session.api('epidemic_validate', <String, dynamic>{
        'id': alert.id,
        'publish': publish,
      });
      if (!mounted) return;
      showAppMessage(context, publish ? 'Alerte publiée.' : 'Alerte rejetée.');
      await refresh();
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    }
  }

  Future<void> _showDetail(EpidemicAlert alert) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: <Widget>[
              Icon(
                Icons.coronavirus_outlined,
                color: epidemicLevelColor(alert.level),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(alert.title)),
            ],
          ),
          content: SizedBox(
            width: 470,
            child: SingleChildScrollView(child: _AlertFacts(alert: alert)),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Alertes épidémiques')),
      body: AsyncSection<List<EpidemicAlert>>(
        key: ValueKey<String>('alertes-$_filter'),
        session: widget.session,
        loader: _load,
        builder:
            (
              BuildContext context,
              List<EpidemicAlert> alerts,
              Future<void> Function() refresh,
            ) {
              final pending = alerts
                  .where((EpidemicAlert a) => a.status == 'pending')
                  .length;

              final Widget list = RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: <Widget>[
                    HeroHeader(
                      title: 'Veille sanitaire',
                      subtitle:
                          '$pending alerte(s) en attente de validation par un professionnel.',
                      icon: Icons.coronavirus_outlined,
                    ),
                    const SizedBox(height: 12),
                    Center(child: _filterBar()),
                    const SizedBox(height: 8),
                    if (alerts.isEmpty)
                      const EmptyState(
                        icon: Icons.verified_outlined,
                        title: 'Aucune alerte',
                        message: 'Les alertes sanitaires en attente apparaîtront ici pour validation.',
                      )
                    else
                      ...alerts.map(
                        (EpidemicAlert alert) => Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: AppCard(
                            onTap: () => _showDetail(alert),
                            borderColor: alert.status == 'pending'
                                ? hemoraAmber.withValues(alpha: 0.35)
                                : hemoraLine,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Icon(
                                      Icons.coronavirus_outlined,
                                      color: epidemicLevelColor(alert.level),
                                      size: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            alert.title,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              height: 1.25,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${alert.disease} · ${alert.zone} · '
                                            '${timeAgo(alert.publishedAt ?? alert.createdAt)}',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              color: Color(0xFF7A6C66),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    StatusChip(
                                      label: epidemicLevelLabel(alert.level),
                                      color: epidemicLevelColor(alert.level),
                                    ),
                                  ],
                                ),
                                if (alert.imageUrl.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 9),
                                  RemoteImage(
                                    url: alert.imageUrl,
                                    height: 110,
                                    icon: Icons.coronavirus_outlined,
                                  ),
                                ],
                                const SizedBox(height: 9),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: <Widget>[
                                    StatusChip(
                                      label: epidemicStatusLabel(alert.status),
                                      color: alert.status == 'published'
                                          ? hemoraGreen
                                          : alert.status == 'pending'
                                          ? hemoraAmber
                                          : const Color(0xFF6B5F5A),
                                    ),
                                    if (alert.sourceName.isNotEmpty)
                                      StatusChip(
                                        label: alert.sourceName,
                                        color: hemoraBlue,
                                        icon: Icons.public_outlined,
                                      ),
                                  ],
                                ),
                                if (alert.sourceUrl.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 6),
                                  SelectableText(
                                    alert.sourceUrl,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: hemoraBlue,
                                    ),
                                  ),
                                ],
                                if (alert.status == 'pending') ...<Widget>[
                                  const SizedBox(height: 10),
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () =>
                                              _validate(alert, false, refresh),
                                          icon: const Icon(
                                            Icons.close,
                                            size: 18,
                                          ),
                                          label: const Text('Rejeter'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: () =>
                                              _validate(alert, true, refresh),
                                          icon: const Icon(
                                            Icons.publish_outlined,
                                            size: 18,
                                          ),
                                          label: const Text('Publier'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
              if (alerts.isEmpty || !isTwoPane(context)) return list;
              final EpidemicAlert selected = alerts.firstWhere(
                (EpidemicAlert alert) => alert.id == _selectedId,
                orElse: () => alerts.first,
              );
              return TwoPaneLayout(
                side: SideList(
                  title: '${alerts.length} alerte(s)',
                  toolbar: _filterBar(),
                  itemCount: alerts.length,
                  itemBuilder: (BuildContext context, int index) {
                    final EpidemicAlert alert = alerts[index];
                    return SelectableTile(
                      selected: alert.id == selected.id,
                      onTap: () => setState(() => _selectedId = alert.id),
                      icon: Icons.coronavirus_outlined,
                      iconColor: epidemicLevelColor(alert.level),
                      title: alert.title,
                      maxTitleLines: 2,
                      subtitle: '${alert.disease} · ${alert.zone}',
                      trailing: StatusChip(
                        label: epidemicLevelLabel(alert.level),
                        color: epidemicLevelColor(alert.level),
                      ),
                    );
                  },
                ),
                main: _AlertDetailPane(
                  alert: selected,
                  onValidate: (bool publish) {
                    _validate(selected, publish, refresh);
                  },
                ),
              );
            },
      ),
    );
  }

  /// Filtres de la file, utilisés en une comme en deux colonnes.
  Widget _filterBar() => SegmentedButton<String>(
    segments: const <ButtonSegment<String>>[
      ButtonSegment<String>(value: 'pending', label: Text('À valider')),
      ButtonSegment<String>(value: 'published', label: Text('Publiées')),
      ButtonSegment<String>(value: 'all', label: Text('Toutes')),
    ],
    selected: <String>{_filter},
    showSelectedIcon: false,
    onSelectionChanged: (Set<String> values) =>
        setState(() => _filter = values.first),
  );
}

/// Aperçu détaillé d'une alerte, avec les actions de validation, affiché à
/// droite sur grand écran.
class _AlertDetailPane extends StatelessWidget {
  const _AlertDetailPane({required this.alert, required this.onValidate});

  final EpidemicAlert alert;
  final ValueChanged<bool> onValidate;

  @override
  Widget build(BuildContext context) {
    return DetailPane(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          PaneTitle(
            title: alert.title,
            subtitle: timeAgo(alert.publishedAt ?? alert.createdAt),
          ),
          const SizedBox(height: 14),
          _AlertFacts(alert: alert),
          if (alert.status == 'pending') ...<Widget>[
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => onValidate(false),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Rejeter'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => onValidate(true),
                    icon: const Icon(Icons.publish_outlined, size: 18),
                    label: const Text('Publier'),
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

/// Contenu factuel d'une alerte, partagé par l'aperçu large et la fenêtre de
/// détail du téléphone.
class _AlertFacts extends StatelessWidget {
  const _AlertFacts({required this.alert});

  final EpidemicAlert alert;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            StatusChip(
              label: epidemicLevelLabel(alert.level),
              color: epidemicLevelColor(alert.level),
            ),
            StatusChip(
              label: epidemicStatusLabel(alert.status),
              color: alert.isPublished ? hemoraGreen : hemoraAmber,
            ),
            StatusChip(
              label: alert.zone,
              color: hemoraBlue,
              icon: Icons.place_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (alert.imageUrl.isNotEmpty) ...<Widget>[
          RemoteImage(
            url: alert.imageUrl,
            height: 150,
            icon: Icons.coronavirus_outlined,
          ),
          const SizedBox(height: 12),
        ],
        Text(
          alert.body,
          style: const TextStyle(fontSize: 12.5, height: 1.5),
        ),
        const SizedBox(height: 12),
        InfoRow(
          label: 'Maladie',
          value: alert.disease,
          icon: Icons.sick_outlined,
        ),
        InfoRow(
          label: 'Source',
          value: alert.sourceName,
          icon: Icons.public_outlined,
        ),
        InfoRow(
          label: 'Publiée le',
          value: frDateTime(alert.publishedAt),
          icon: Icons.schedule,
        ),
        if (alert.sourceUrl.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          SelectableText(
            alert.sourceUrl,
            style: const TextStyle(fontSize: 11, color: hemoraBlue),
          ),
        ],
      ],
    );
  }
}
