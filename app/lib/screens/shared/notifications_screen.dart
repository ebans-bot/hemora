import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, required this.session});

  final SessionController session;

  Future<List<NotificationItem>> _load() async {
    final data = await session.api('notification_list', <String, dynamic>{
      'unread_only': false,
    });
    return asMapList(data['notifications'])
        .map(NotificationItem.fromJson)
        .toList();
  }

  IconData _icon(String kind) {
    switch (kind) {
      case 'request':
        return Icons.bloodtype_outlined;
      case 'results':
        return Icons.assignment_outlined;
      case 'eligibility':
        return Icons.event_available_outlined;
      case 'appointment':
        return Icons.event_note_outlined;
      case 'vaccination':
        return Icons.vaccines_outlined;
      case 'epidemic':
        return Icons.coronavirus_outlined;
      default:
        return Icons.notifications_none;
    }
  }

  Future<void> _markAll(
    BuildContext context,
    List<NotificationItem> items,
    Future<void> Function() refresh,
  ) async {
    final unread = items.where((NotificationItem item) => !item.read).toList();
    if (unread.isEmpty) return;
    try {
      for (final NotificationItem item in unread) {
        await session.api('notification_read', <String, dynamic>{
          'id': item.id,
        });
      }
      await session.refreshUnread();
      await refresh();
    } catch (error) {
      if (context.mounted) {
        showAppMessage(context, errorText(error), error: true);
      }
    }
  }

  void _showDetail(BuildContext context, NotificationItem item) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(item.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(item.body, style: const TextStyle(height: 1.45)),
            const SizedBox(height: 12),
            Text(
              timeAgo(item.createdAt),
              style: const TextStyle(fontSize: 11, color: Color(0xFF8D7E77)),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Actualiser',
            onPressed: () => session.refreshUnread(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncSection<List<NotificationItem>>(
        session: session,
        loader: _load,
        builder:
            (
              BuildContext context,
              List<NotificationItem> items,
              Future<void> Function() refresh,
            ) {
              final unread = items
                  .where((NotificationItem item) => !item.read)
                  .length;
              return RefreshIndicator(
                onRefresh: refresh,
                child: items.isEmpty
                    ? ListView(
                        children: const <Widget>[
                          SizedBox(height: 60),
                          EmptyState(
                            icon: Icons.notifications_none,
                            title: 'Aucune notification',
                            message:
                                'Les alertes de don, propositions et résultats apparaîtront ici.',
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  unread == 0
                                      ? 'Tout est à jour'
                                      : '$unread non lue${unread > 1 ? 's' : ''}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF7A6C66),
                                  ),
                                ),
                              ),
                              if (unread > 0)
                                TextButton(
                                  onPressed: () =>
                                      _markAll(context, items, refresh),
                                  child: const Text('Tout marquer lu'),
                                ),
                            ],
                          ),
                          ...items.map((NotificationItem item) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: AppCard(
                                onTap: () async {
                                  if (!item.read) {
                                    try {
                                      await session.api(
                                        'notification_read',
                                        <String, dynamic>{'id': item.id},
                                      );
                                      await session.refreshUnread();
                                      await refresh();
                                    } catch (_) {}
                                  }
                                  if (context.mounted) {
                                    _showDetail(context, item);
                                  }
                                },
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Container(
                                      padding: const EdgeInsets.all(9),
                                      decoration: BoxDecoration(
                                        color:
                                            (item.read
                                                    ? const Color(0xFF8D7E77)
                                                    : hemoraRed)
                                                .withValues(alpha: 0.09),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        _icon(item.kind),
                                        size: 18,
                                        color: item.read
                                            ? const Color(0xFF8D7E77)
                                            : hemoraRed,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: Text(
                                                  item.title,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: item.read
                                                        ? FontWeight.w500
                                                        : FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              if (!item.read)
                                                Container(
                                                  width: 7,
                                                  height: 7,
                                                  decoration:
                                                      const BoxDecoration(
                                                        color: hemoraRed,
                                                        shape: BoxShape.circle,
                                                      ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            item.body,
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: Color(0xFF5F5550),
                                              height: 1.4,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            timeAgo(item.createdAt),
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              color: Color(0xFF9A8C85),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
              );
            },
      ),
    );
  }
}
