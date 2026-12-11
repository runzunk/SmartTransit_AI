import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/models.dart';
import '../../../features/transit/presentation/routes_page.dart';
import '../../../services/widgets/async_content.dart';
import '../../../services/widgets/metric_card.dart';

class AdminHome extends StatefulWidget {
  const AdminHome({
    super.key,
    required this.user,
    required this.api,
    required this.onSignedOut,
  });

  final UserProfile user;
  final ApiClient api;
  final VoidCallback onSignedOut;

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _index = 0;
  static const _titles = [
    'Overview',
    'Users',
    'Routes',
    'Activity',
    'AI & settings',
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      _AdminOverview(api: widget.api),
      _AdminUsersPage(api: widget.api),
      RoutesPage(api: widget.api, canManage: true),
      _AdminActivityPage(api: widget.api),
      _AdminAiPage(api: widget.api),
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
            label: 'Overview',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Users',
          ),
          NavigationDestination(
            icon: Icon(Icons.alt_route_outlined),
            selectedIcon: Icon(Icons.alt_route),
            label: 'Routes',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: 'Activity',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_graph_outlined),
            selectedIcon: Icon(Icons.auto_graph),
            label: 'AI',
          ),
        ],
      ),
    );
  }
}

class _AdminOverview extends StatefulWidget {
  const _AdminOverview({required this.api});

  final ApiClient api;

  @override
  State<_AdminOverview> createState() => _AdminOverviewState();
}

class _AdminOverviewState extends State<_AdminOverview> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.getAdminDashboard();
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

      final data = snapshot.data!;
      final kpis = Map<String, dynamic>.from(data['kpis'] as Map);
      final validation = Map<String, dynamic>.from(
        data['gtfs_validation'] as Map,
      );
      final flaggedVehicles =
          (validation['flagged_vehicles'] as num?)?.toInt() ?? 0;
      final metrics = <(String, String, IconData, Color?)>[
        ('Users', '${kpis['total_users'] ?? 0}', Icons.people_outline, null),
        (
          'Active buses',
          '${kpis['active_buses'] ?? 0}/${kpis['total_buses'] ?? 0}',
          Icons.directions_bus_outlined,
          null,
        ),
        ('Routes', '${kpis['total_routes'] ?? 0}', Icons.alt_route, null),
        (
          'Delayed buses',
          '${kpis['delayed_buses'] ?? 0}',
          Icons.warning_amber_rounded,
          Theme.of(context).colorScheme.error,
        ),
        (
          'Predictions',
          '${kpis['total_predictions'] ?? 0}',
          Icons.insights_outlined,
          null,
        ),
        (
          'GPS flags',
          '$flaggedVehicles',
          Icons.gps_off_outlined,
          flaggedVehicles > 0
              ? Theme.of(context).colorScheme.error
              : Colors.green,
        ),
      ];

      return RefreshIndicator(
        onRefresh: () async {
          setState(_load);
          await _future;
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'System overview',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Live operating metrics from SmartTransit.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth > 680 ? 3 : 2;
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
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                  child: Icon(
                    flaggedVehicles > 0
                        ? Icons.warning_amber_rounded
                        : Icons.verified_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                title: const Text('GTFS realtime validation'),
                subtitle: Text(
                  '${validation['flagged_vehicles'] ?? 0} vehicle issues flagged',
                ),
                trailing: const Icon(Icons.refresh),
                onTap: () => setState(_load),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Recent activity',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final log in (data['recent_activity'] as List).take(4))
              Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.bolt_outlined),
                  title: Text('${log['action']} · ${log['resource']}'),
                  subtitle: Text(
                    '${log['actor_username']} (${log['actor_role']})',
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _AdminUsersPage extends StatefulWidget {
  const _AdminUsersPage({required this.api});

  final ApiClient api;

  @override
  State<_AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<_AdminUsersPage> {
  late Future<List<AdminUser>> _future;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.getAdminUsers();
  }

  Future<void> _openCreateDialog() async {
    final user = await showDialog<AdminUser>(
      context: context,
      builder: (context) => _CreateAdminUserDialog(api: widget.api),
    );
    if (user == null || !mounted) return;
    setState(_load);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Created ${user.username}')));
  }

  Future<void> _toggleUser(AdminUser user) async {
    try {
      await widget.api.updateAdminUser(user.id, isActive: !user.isActive);
      if (mounted) setState(_load);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update user: $error')));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Manage accounts and access',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            FilledButton.icon(
              onPressed: _creating
                  ? null
                  : () async {
                      setState(() => _creating = true);
                      await _openCreateDialog();
                      if (mounted) setState(() => _creating = false);
                    },
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add user'),
            ),
          ],
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () async {
            setState(_load);
            await _future;
          },
          child: FutureBuilder<List<AdminUser>>(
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
              final users = snapshot.data ?? const <AdminUser>[];
              if (users.isEmpty) {
                return const Center(child: Text('No users found'));
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: users.length,
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final user = users[index];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text(user.fullName.characters.first),
                      ),
                      title: Text(
                        user.fullName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${user.username} · ${user.email}\n'
                        '${user.role} · ${user.isActive ? 'Active' : 'Inactive'}',
                      ),
                      isThreeLine: true,
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'toggle') _toggleUser(user);
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'toggle',
                            child: Text(
                              user.isActive ? 'Deactivate' : 'Activate',
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    ],
  );
}

class _CreateAdminUserDialog extends StatefulWidget {
  const _CreateAdminUserDialog({required this.api});

  final ApiClient api;

  @override
  State<_CreateAdminUserDialog> createState() => _CreateAdminUserDialogState();
}

class _CreateAdminUserDialogState extends State<_CreateAdminUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'passenger';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final user = await widget.api.createAdminUser(
        username: _username.text.trim(),
        email: _email.text.trim(),
        fullName: _name.text.trim(),
        password: _password.text,
        role: _role,
      );
      if (mounted) Navigator.pop(context, user);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not create user: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Create account'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Full name'),
              validator: (value) =>
                  value == null || value.trim().length < 2 ? 'Required' : null,
            ),
            TextFormField(
              controller: _username,
              decoration: const InputDecoration(labelText: 'Username'),
              validator: (value) => value == null || value.trim().length < 3
                  ? 'Min 3 chars'
                  : null,
            ),
            TextFormField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              validator: (value) => value == null || !value.contains('@')
                  ? 'Enter a valid email'
                  : null,
            ),
            TextFormField(
              controller: _password,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
              validator: (value) =>
                  value == null || value.length < 6 ? 'Min 6 chars' : null,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: const [
                DropdownMenuItem(value: 'passenger', child: Text('Passenger')),
                DropdownMenuItem(value: 'operator', child: Text('Operator')),
                DropdownMenuItem(value: 'admin', child: Text('Admin')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _role = value);
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _create,
        child: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Create'),
      ),
    ],
  );
}

class _AdminActivityPage extends StatefulWidget {
  const _AdminActivityPage({required this.api});

  final ApiClient api;

  @override
  State<_AdminActivityPage> createState() => _AdminActivityPageState();
}

class _AdminActivityPageState extends State<_AdminActivityPage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.getAdminActivity();
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<Map<String, dynamic>>>(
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
      final entries = snapshot.data ?? const <Map<String, dynamic>>[];
      if (entries.isEmpty) return const Center(child: Text('No activity yet'));
      return RefreshIndicator(
        onRefresh: () async {
          setState(_load);
          await _future;
        },
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 4),
          itemBuilder: (context, index) {
            final item = entries[index];
            return Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.bolt_outlined)),
                title: Text('${item['action']} · ${item['resource']}'),
                subtitle: Text(
                  '${item['actor_username']} (${item['actor_role']})\n'
                  '${item['details'] ?? ''}',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
              ),
            );
          },
        ),
      );
    },
  );
}

class _AdminAiPage extends StatefulWidget {
  const _AdminAiPage({required this.api});

  final ApiClient api;

  @override
  State<_AdminAiPage> createState() => _AdminAiPageState();
}

class _AdminAiPageState extends State<_AdminAiPage> {
  late Future<Map<String, dynamic>> _metrics;
  late Future<Map<String, dynamic>> _config;
  bool _training = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _metrics = widget.api.getEvaluationMetrics();
    _config = widget.api.getAdminConfig();
  }

  Future<void> _runEvaluation() async {
    setState(() => _training = true);
    try {
      final result = await widget.api.runEvaluation();
      if (!mounted) return;
      setState(() {
        _metrics = Future.value(result);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Model evaluation completed')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Evaluation failed: $error')));
    } finally {
      if (mounted) setState(() => _training = false);
    }
  }

  Future<void> _saveConfig(Map<String, dynamic> updates) async {
    setState(() => _saving = true);
    try {
      final config = await widget.api.updateAdminConfig(updates);
      if (!mounted) return;
      setState(() {
        _config = Future.value(config);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Configuration saved')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save settings: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text(
        'AI model evaluation',
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      FutureBuilder<Map<String, dynamic>>(
        future: _metrics,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return Text('Could not load evaluation metrics: ${snapshot.error}');
          }
          final comparisons = snapshot.data?['comparison'] as List? ?? const [];
          if (comparisons.isEmpty) {
            return const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No model evaluation results are available yet.'),
              ),
            );
          }
          return Column(
            children: [
              for (final item in comparisons)
                Card(
                  child: ListTile(
                    title: Text('${item['method']}'),
                    subtitle: Text(
                      'MAE ${item['mae_sec']} sec · '
                      'RMSE ${item['rmse_sec']} sec',
                    ),
                    trailing: Text(
                      '${((item['r2'] as num?) ?? 0).toStringAsFixed(2)} R²',
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      FilledButton.icon(
        onPressed: _training ? null : _runEvaluation,
        icon: _training
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.play_arrow),
        label: Text(_training ? 'Evaluating…' : 'Run evaluation'),
      ),
      const SizedBox(height: 24),
      Text(
        'System configuration',
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      FutureBuilder<Map<String, dynamic>>(
        future: _config,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return Text('Could not load configuration: ${snapshot.error}');
          }
          final config = snapshot.data!;
          final model =
              config['active_ml_model'] as String? ?? 'GradientBoosting';
          final simulationEnabled =
              config['simulation_enabled'] as bool? ?? true;
          return Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Active prediction model'),
                  subtitle: const Text('Used for ETA and delay predictions'),
                  trailing: DropdownButton<String>(
                    value: model,
                    items: const [
                      DropdownMenuItem(
                        value: 'GradientBoosting',
                        child: Text('Gradient Boosting'),
                      ),
                      DropdownMenuItem(
                        value: 'RandomForest',
                        child: Text('Random Forest'),
                      ),
                      DropdownMenuItem(
                        value: 'LinearRegression',
                        child: Text('Linear Regression'),
                      ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value != null) {
                              _saveConfig({'active_ml_model': value});
                            }
                          },
                  ),
                ),
                SwitchListTile(
                  title: const Text('Live bus simulation'),
                  subtitle: const Text(
                    'Advance vehicle positions automatically',
                  ),
                  value: simulationEnabled,
                  onChanged: _saving
                      ? null
                      : (value) => _saveConfig({'simulation_enabled': value}),
                ),
              ],
            ),
          );
        },
      ),
    ],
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
