// Stock de poches de l'hôpital, groupe par groupe.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';

const List<String> _groups = <String>['O', 'A', 'B', 'AB'];
const List<String> _rhs = <String>['+', '-'];

class HospitalStockScreen extends StatelessWidget {
  const HospitalStockScreen({super.key, required this.session});

  final SessionController session;

  Future<List<StockItem>> _load() async {
    final data = await session.api('stock_list');
    return asMapList(data['items']).map(StockItem.fromJson).toList();
  }

  Future<void> _update(
    BuildContext context,
    String group,
    String rh,
    int units,
    Future<void> Function() refresh,
  ) async {
    try {
      await session.api('stock_update', <String, dynamic>{
        'blood_group': group,
        'rh': rh,
        'units': units < 0 ? 0 : units,
      });
      await refresh();
    } catch (error) {
      if (context.mounted) {
        showAppMessage(context, errorText(error), error: true);
      }
    }
  }

  Future<void> _edit(
    BuildContext context,
    String group,
    String rh,
    int current,
    Future<void> Function() refresh,
  ) async {
    final controller = TextEditingController(text: '$current');
    final result = await showDialog<int>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text('Stock $group$rh'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
          decoration: const InputDecoration(
            labelText: 'Nombre de poches',
            prefixIcon: Icon(Icons.inventory_2_outlined),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              int.tryParse(controller.text) ?? current,
            ),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !context.mounted) return;
    await _update(context, group, rh, result, refresh);
  }

  /// Carte d'un groupe : badge, niveau et ajustement direct.
  Widget _card(
    BuildContext context,
    String group,
    String rh,
    Map<String, StockItem> index,
    Future<void> Function() refresh,
    double width,
  ) {
    final StockItem? item = index['$group$rh'];
    final int units = item?.units ?? 0;
    final bool low = item?.lowLevel ?? units <= 2;
    return SizedBox(
      width: width,
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        borderColor: low
            ? hemoraAmber.withValues(alpha: 0.35)
            : hemoraLine,
        child: Row(
          children: <Widget>[
            BloodBadge(group: group, rh: rh, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    unitsLabel(units),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    low ? 'Niveau bas' : 'Stock suffisant',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: low ? hemoraAmber : hemoraGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: units <= 0
                  ? null
                  : () => _update(context, group, rh, units - 1, refresh),
              tooltip: 'Retirer une poche',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.remove_circle_outline, size: 20),
            ),
            IconButton(
              onPressed: () => _update(context, group, rh, units + 1, refresh),
              tooltip: 'Ajouter une poche',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add_circle_outline, size: 20),
            ),
            IconButton(
              onPressed: () => _edit(context, group, rh, units, refresh),
              tooltip: 'Saisir une quantité',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.edit_outlined, size: 19),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<List<StockItem>>(
      session: session,
      loader: _load,
      builder:
          (
            BuildContext context,
            List<StockItem> items,
            Future<void> Function() refresh,
          ) {
            final index = <String, StockItem>{
              for (final StockItem item in items)
                '${item.bloodGroup}${item.rh}': item,
            };
            final total = items.fold<int>(
              0,
              (int sum, StockItem item) => sum + item.units,
            );
            final low = items.where((StockItem item) => item.lowLevel).length;

            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: <Widget>[
                  ReadingWidth(
                    maxWidth: 1080,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        HeroHeader(
                          title: 'Stock du centre',
                          subtitle:
                              '${session.hospital?.name ?? 'Centre de santé'} · '
                              '$total poches · $low groupe(s) sous le seuil',
                          icon: Icons.inventory_2_outlined,
                        ),
                        const SizedBox(height: 12),
                        const InfoBanner(
                          message:
                              'Chaque mise à jour est diffusée en temps réel aux '
                              'abonnés du centre. Le seuil d’alerte est fixé par '
                              'le serveur.',
                          color: hemoraBlue,
                          icon: Icons.sync_outlined,
                        ),
                        const SectionHeader(
                          title: 'Poches disponibles',
                          subtitle:
                              'Ajustez avec +/− ou saisissez une quantité exacte.',
                        ),
                        LayoutBuilder(
                          builder:
                              (
                                BuildContext context,
                                BoxConstraints constraints,
                              ) {
                                final double width =
                                    constraints.maxWidth >= 720
                                    ? (constraints.maxWidth - 10) / 2
                                    : constraints.maxWidth;
                                return Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: <Widget>[
                                    for (final String group in _groups)
                                      for (final String rh in _rhs)
                                        _card(
                                          context,
                                          group,
                                          rh,
                                          index,
                                          refresh,
                                          width,
                                        ),
                                  ],
                                );
                              },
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
}
