import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/models.dart';
import '../../../services/widgets/async_content.dart';

class RoutesPage extends StatefulWidget {
  const RoutesPage({super.key, required this.api, this.canManage = false});

  final ApiClient api;
  final bool canManage;

  @override
  State<RoutesPage> createState() => _RoutesPageState();
}

class _RoutesPageState extends State<RoutesPage> {
  final _search = TextEditingController();
  late Future<List<TransitRoute>> _future;
  bool _openingEditor = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load() {
    _future = widget.api.getRoutes(query: _search.text);
  }

  Future<void> _openEditor({TransitRoute? route}) async {
    setState(() => _openingEditor = true);
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (context) => _RouteEditorDialog(api: widget.api, route: route),
      );
      if (saved == true && mounted) setState(_load);
    } finally {
      if (mounted) setState(() => _openingEditor = false);
    }
  }

  Future<void> _showRoute(TransitRoute route) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Text(
              route.routeCode,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              route.name,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text('${route.origin}  →  ${route.destination}'),
            Text(
              '${route.distanceKm.toStringAsFixed(1)} km · '
              '${route.stops.length} stops',
            ),
            const SizedBox(height: 20),
            Text(
              'Stops',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final stop in route.stops)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 16,
                  child: Text('${stop['sequence_order']}'),
                ),
                title: Text('${stop['name']}'),
                subtitle: Text('${stop['stop_code']}'),
                trailing: Text(
                  '${(stop['distance_from_start_km'] as num).toStringAsFixed(1)} km',
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'Schedules',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: widget.api.getSchedules(routeId: route.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Text('Could not load schedules: ${snapshot.error}');
                }
                final schedules = snapshot.data ?? const [];
                if (schedules.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No schedules published for this route.'),
                  );
                }
                return Column(
                  children: [
                    for (final schedule in schedules)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.trip_origin),
                        title: Text(
                          '${schedule['scheduled_arrival']} · '
                          '${schedule['stop_name'] ?? 'Stop'}',
                        ),
                        subtitle: Text(
                          '${schedule['trip_id']} · '
                          '${schedule['day_type']}',
                        ),
                        trailing: Text(
                          schedule['bus_number']?.toString() ?? 'No bus',
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => setState(_load),
                decoration: InputDecoration(
                  hintText: 'Search route, destination or stop',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      _search.clear();
                      setState(_load);
                    },
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
            ),
            if (widget.canManage) ...[
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Add route',
                onPressed: _openingEditor ? null : () => _openEditor(),
                icon: _openingEditor
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add),
              ),
            ],
          ],
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () async {
            setState(_load);
            await _future;
          },
          child: AsyncContent<TransitRoute>(
            future: _future,
            emptyMessage: 'No routes match your search',
            onRetry: () => setState(_load),
            itemBuilder: (context, route) {
              final raw = int.tryParse(
                route.colorHex.replaceFirst('#', ''),
                radix: 16,
              );
              return Card(
                child: ListTile(
                  onTap: () => _showRoute(route),
                  leading: CircleAvatar(
                    backgroundColor: raw == null
                        ? Theme.of(context).colorScheme.primary
                        : Color(0xFF000000 | raw),
                    child: Text(
                      route.routeCode,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(
                    route.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${route.origin}  →  ${route.destination}\n'
                    '${route.stops.length} stops · '
                    '${route.distanceKm.toStringAsFixed(1)} km',
                  ),
                  isThreeLine: true,
                  trailing: widget.canManage
                      ? PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') _openEditor(route: route);
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit route'),
                            ),
                          ],
                        )
                      : const Icon(Icons.chevron_right),
                ),
              );
            },
          ),
        ),
      ),
    ],
  );
}

class _RouteEditorDialog extends StatefulWidget {
  const _RouteEditorDialog({required this.api, this.route});

  final ApiClient api;
  final TransitRoute? route;

  @override
  State<_RouteEditorDialog> createState() => _RouteEditorDialogState();
}

class _RouteEditorDialogState extends State<_RouteEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _origin = TextEditingController();
  final _destination = TextEditingController();
  final _distance = TextEditingController();
  final _color = TextEditingController();
  bool _isActive = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final route = widget.route;
    _code.text = route?.routeCode ?? '';
    _name.text = route?.name ?? '';
    _origin.text = route?.origin ?? '';
    _destination.text = route?.destination ?? '';
    _distance.text = route == null ? '' : '${route.distanceKm}';
    _color.text = route?.colorHex ?? '#087E75';
    _isActive = route?.isActive ?? true;
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _origin.dispose();
    _destination.dispose();
    _distance.dispose();
    _color.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      if (widget.route == null) {
        await widget.api.createRoute(
          routeCode: _code.text.trim(),
          name: _name.text.trim(),
          origin: _origin.text.trim(),
          destination: _destination.text.trim(),
          distanceKm: double.parse(_distance.text),
          colorHex: _color.text.trim(),
        );
      } else {
        await widget.api.updateRoute(
          widget.route!.id,
          name: _name.text.trim(),
          origin: _origin.text.trim(),
          destination: _destination.text.trim(),
          distanceKm: double.parse(_distance.text),
          colorHex: _color.text.trim(),
          isActive: _isActive,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save route: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.route == null ? 'Add route' : 'Edit route'),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.route == null)
              TextFormField(
                controller: _code,
                decoration: const InputDecoration(labelText: 'Route code'),
                validator: (value) => value == null || value.trim().length < 2
                    ? 'Enter a route code'
                    : null,
              ),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Route name'),
              validator: (value) => value == null || value.trim().length < 3
                  ? 'Enter a route name'
                  : null,
            ),
            TextFormField(
              controller: _origin,
              decoration: const InputDecoration(labelText: 'Origin'),
              validator: (value) => value == null || value.trim().length < 2
                  ? 'Enter an origin'
                  : null,
            ),
            TextFormField(
              controller: _destination,
              decoration: const InputDecoration(labelText: 'Destination'),
              validator: (value) => value == null || value.trim().length < 2
                  ? 'Enter a destination'
                  : null,
            ),
            TextFormField(
              controller: _distance,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Distance (km)'),
              validator: (value) {
                final distance = double.tryParse(value ?? '');
                return distance == null || distance <= 0
                    ? 'Enter a positive distance'
                    : null;
              },
            ),
            TextFormField(
              controller: _color,
              decoration: const InputDecoration(
                labelText: 'Color (hex)',
                hintText: '#087E75',
              ),
              validator: (value) =>
                  value == null ||
                      !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value.trim())
                  ? 'Use a color like #087E75'
                  : null,
            ),
            if (widget.route != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Route active'),
                value: _isActive,
                onChanged: (value) => setState(() => _isActive = value),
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
        onPressed: _saving ? null : _save,
        child: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Save'),
      ),
    ],
  );
}
