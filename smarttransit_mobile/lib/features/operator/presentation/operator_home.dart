import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/models.dart';
import '../../../features/notifications/presentation/notifications_page.dart';
import '../../../features/predictions/presentation/arrivals_page.dart';
import '../../../features/transit/presentation/buses_page.dart';
import '../../../features/transit/presentation/routes_page.dart';
import '../../../services/widgets/async_content.dart';
import '../../../services/widgets/metric_card.dart';

class OperatorHome extends StatefulWidget {
  const OperatorHome({
    super.key,
    required this.user,
    required this.api,
    required this.onSignedOut,
  });

  final UserProfile user;
  final ApiClient api;
  final VoidCallback onSignedOut;

  @override
  State<OperatorHome> createState() => _OperatorHomeState();
}

class _OperatorHomeState extends State<OperatorHome> {
  int _index = 0;
  static const _titles = [
    'Operations',
    'Fleet',
    'Routes',
    'Arrivals',
    'Alerts',
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      _OperatorOverview(api: widget.api),
      BusesPage(api: widget.api, canManage: true),
      RoutesPage(api: widget.api, canManage: true),
      ArrivalsPage(api: widget.api),
      NotificationsPage(api: widget.api),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          AccountMenu(
            fullName: widget.user.fullName,
            role: widget.user.role,
            onSignOut: () async {
              await widget.api.logout();
              if (mounted) widget.onSignedOut();
            },
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard),
            label: 'Operations',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_bus_outlined),
            selectedIcon: Icon(Icons.directions_bus),
            label: 'Fleet',
          ),
          NavigationDestination(
            icon: Icon(Icons.alt_route_outlined),
            selectedIcon: Icon(Icons.alt_route),
            label: 'Routes',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: 'Arrivals',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: 'Alerts',
          ),
        ],
      ),
    );
  }
}

class _OperatorOverview extends StatefulWidget {
  const _OperatorOverview({required this.api});

  final ApiClient api;

  @override
  State<_OperatorOverview> createState() => _OperatorOverviewState();
}

class _OperatorOverviewState extends State<_OperatorOverview> {
  late Future<Map<String, dynamic>> _future;
  bool _advancing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.getOperatorReport();
  }

  Future<void> _advanceSimulation() async {
    setState(() => _advancing = true);
    try {
      await widget.api.controlSimulator(action: 'tick');
      if (!mounted) return;
      setState(_load);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Fleet positions updated')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update fleet: $error')));
    } finally {
      if (mounted) setState(() => _advancing = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return _ErrorPanel(
          error: snapshot.error!,
          onRetry: () => setState(_load),
        );
      }

      final report = snapshot.data!;
      final metrics = <(String, String, IconData, Color?)>[
        (
          'Fleet vehicles',
          '${report['fleet_total'] ?? 0}',
          Icons.directions_bus_outlined,
          null,
        ),
        (
          'On-time',
          '${report['on_time_rate_pct'] ?? 0}%',
          Icons.check_circle_outline,
          Colors.green,
        ),
        (
          'GPS healthy',
          '${report['gps_healthy_count'] ?? 0}',
          Icons.gps_fixed,
          null,
        ),
        (
          'Service alerts',
          '${report['alerts_count'] ?? 0}',
          Icons.notifications_active_outlined,
          Theme.of(context).colorScheme.tertiary,
        ),
      ];
      final routes = report['route_summaries'] as List? ?? const <dynamic>[];

      return RefreshIndicator(
        onRefresh: () async {
          setState(_load);
          await _future;
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Fleet operations',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Monitor vehicle health, punctuality, and route performance.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth > 680 ? 4 : 2;
                final cardWidth =
                    (constraints.maxWidth - (columns - 1) * 10) / columns;
                return Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    for (final item in metrics)
                      SizedBox(
                        width: cardWidth,
                        child: MetricCard(
                          label: item.$1,
                          value: item.$2,
                          icon: item.$3,
                          color: item.$4,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _advancing ? null : _advanceSimulation,
              icon: _advancing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_rounded),
              label: Text(
                _advancing ? 'Updating vehicles…' : 'Advance simulation',
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Route performance',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final item in routes)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text('${item['route_code'] ?? 'R'}'),
                  ),
                  title: Text('${item['name']}'),
                  subtitle: Text(
                    '${item['active_buses']} buses · '
                    '${item['on_time_buses']} on time · '
                    '${item['avg_speed_kmh']} km/h',
                  ),
                  trailing: Text(
                    '${item['avg_delay_sec']}s',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 42),
          const SizedBox(height: 12),
          Text('$error', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}
