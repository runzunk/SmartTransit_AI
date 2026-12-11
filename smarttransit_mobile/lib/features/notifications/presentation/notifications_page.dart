import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/models.dart';
import '../../../services/widgets/async_content.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) => _NotificationsList(api: api);
}

class _NotificationsList extends StatefulWidget {
  const _NotificationsList({required this.api});

  final ApiClient api;

  @override
  State<_NotificationsList> createState() => _NotificationsListState();
}

class _NotificationsListState extends State<_NotificationsList> {
  late Future<List<TransitNotification>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.getNotifications();
  }

  Future<void> _markRead(TransitNotification notification) async {
    if (notification.isRead) return;
    try {
      await widget.api.markNotificationRead(notification.id);
      if (mounted) setState(_load);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not mark notification as read: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async {
      setState(_load);
      await _future;
    },
    child: AsyncContent<TransitNotification>(
      future: _future,
      emptyMessage: 'No notifications yet',
      onRetry: () => setState(_load),
      itemBuilder: (context, notification) => Card(
        child: ListTile(
          onTap: () => _markRead(notification),
          leading: Icon(
            notification.isRead
                ? Icons.notifications_none_rounded
                : Icons.notifications_active_outlined,
            color: notification.isRead
                ? Theme.of(context).colorScheme.outline
                : Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            notification.title,
            style: TextStyle(
              fontWeight: notification.isRead
                  ? FontWeight.normal
                  : FontWeight.bold,
            ),
          ),
          subtitle: Text(
            '${notification.message}\n'
            '${notification.severity} · '
            '${notification.createdAt.toLocal()}',
          ),
          isThreeLine: true,
          trailing: notification.isRead
              ? null
              : const Icon(Icons.mark_email_unread_outlined),
        ),
      ),
    ),
  );
}
