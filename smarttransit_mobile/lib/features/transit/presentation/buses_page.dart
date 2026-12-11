import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/models.dart';
import '../../../services/widgets/async_content.dart';

class BusesPage extends StatefulWidget {
  const BusesPage({super.key, required this.api, this.canManage = false});

  final ApiClient api;
  final bool canManage;

  @override
  State<BusesPage> createState() => _BusesPageState();
}

class _BusesPageState extends State<BusesPage> {
  final _search = TextEditingController();
  late Future<List<TransitBus>> _future;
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
    _future = widget.api.getBuses(query: _search.text);
  }

  Future<void> _openEditor({TransitBus? bus}) async {
    setState(() => _openingEditor = true);
    try {
      final routes = await widget.api.getRoutes();
      if (!mounted) return;
      final saved = await showDialog<bool>(
        context: context,
        builder: (context) =>
            _BusEditorDialog(api: widget.api, routes: routes, bus: bus),
      );
      if (saved == true && mounted) setState(_load);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open bus editor: $error')),
      );
    } finally {
      if (mounted) setState(() => _openingEditor = false);
    }
  }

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
                  hintText: 'Search bus number or route',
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
                tooltip: 'Add bus',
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
          child: AsyncContent<TransitBus>(
            future: _future,
            emptyMessage: 'No buses match your search',
            onRetry: () => setState(_load),
            itemBuilder: (context, bus) {
              final hasLocation =
                  bus.currentLat != null && bus.currentLon != null;
              final isDelayed = bus.lastDelaySeconds > 120;
              return Card(
                child: ExpansionTile(
                  leading: CircleAvatar(
                    backgroundColor: bus.gpsValid
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Theme.of(context).colorScheme.errorContainer,
                    child: Icon(
                      Icons.directions_bus_filled_outlined,
                      color: bus.gpsValid
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.error,
                    ),
                  ),
                  title: Text(
                    bus.busNumber,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${bus.routeCode ?? 'Unassigned'} · ${bus.status}',
                  ),
                  trailing: widget.canManage
                      ? PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') _openEditor(bus: bus);
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit bus'),
                            ),
                          ],
                        )
                      : Icon(
                          isDelayed
                              ? Icons.schedule
                              : Icons.check_circle_outline,
                          color: isDelayed
                              ? Theme.of(context).colorScheme.error
                              : Colors.green,
                        ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    _BusDetailRow(
                      label: 'Registration',
                      value: bus.registrationPlate,
                    ),
                    _BusDetailRow(
                      label: 'Passenger capacity',
                      value: '${bus.capacity}',
                    ),
                    _BusDetailRow(
                      label: 'Average speed',
                      value: '${bus.avgSpeedKmh.toStringAsFixed(1)} km/h',
                    ),
                    _BusDetailRow(
                      label: 'Observed delay',
                      value: isDelayed
                          ? '${(bus.lastDelaySeconds / 60).toStringAsFixed(1)} min'
                          : 'On time',
                    ),
                    _BusDetailRow(
                      label: 'GPS',
                      value: bus.gpsValid ? 'Connected' : 'Signal unavailable',
                    ),
                    _BusDetailRow(
                      label: 'Traffic / weather',
                      value: '${bus.trafficCondition} · ${bus.weather}',
                    ),
                    _BusDetailRow(
                      label: 'Location',
                      value: hasLocation
                          ? '${bus.currentLat!.toStringAsFixed(5)}, '
                                '${bus.currentLon!.toStringAsFixed(5)}'
                          : 'Location unavailable',
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ],
  );
}

class _BusEditorDialog extends StatefulWidget {
  const _BusEditorDialog({required this.api, required this.routes, this.bus});

  final ApiClient api;
  final List<TransitRoute> routes;
  final TransitBus? bus;

  @override
  State<_BusEditorDialog> createState() => _BusEditorDialogState();
}

class _BusEditorDialogState extends State<_BusEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  final _busNumber = TextEditingController();
  final _registrationPlate = TextEditingController();
  final _capacity = TextEditingController();
  final _speed = TextEditingController();
  int? _routeId;
  String _status = 'active';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final bus = widget.bus;
    _busNumber.text = bus?.busNumber ?? '';
    _registrationPlate.text = bus?.registrationPlate ?? '';
    _capacity.text = '${bus?.capacity ?? 45}';
    _speed.text = '${bus?.avgSpeedKmh ?? 28}';
    _routeId = bus?.currentRouteId;
    _status = bus?.status ?? 'active';
  }

  @override
  void dispose() {
    _busNumber.dispose();
    _registrationPlate.dispose();
    _capacity.dispose();
    _speed.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      if (widget.bus == null) {
        await widget.api.createBus(
          busNumber: _busNumber.text.trim(),
          registrationPlate: _registrationPlate.text.trim(),
          capacity: int.parse(_capacity.text),
          routeId: _routeId,
          status: _status,
          averageSpeedKmh: double.parse(_speed.text),
        );
      } else {
        await widget.api.updateBus(
          widget.bus!.id,
          capacity: int.parse(_capacity.text),
          routeId: _routeId,
          status: _status,
          averageSpeedKmh: double.parse(_speed.text),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save bus: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.bus == null ? 'Add bus' : 'Edit ${widget.bus!.busNumber}',
    ),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.bus == null) ...[
              TextFormField(
                controller: _busNumber,
                decoration: const InputDecoration(labelText: 'Bus number'),
                validator: (value) => value == null || value.trim().length < 2
                    ? 'Enter a bus number'
                    : null,
              ),
              TextFormField(
                controller: _registrationPlate,
                decoration: const InputDecoration(
                  labelText: 'Registration plate',
                ),
                validator: (value) => value == null || value.trim().length < 4
                    ? 'Enter a valid registration'
                    : null,
              ),
            ],
            TextFormField(
              controller: _capacity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Capacity'),
              validator: (value) {
                final number = int.tryParse(value ?? '');
                return number == null || number < 10 || number > 120
                    ? 'Capacity must be 10–120'
                    : null;
              },
            ),
            TextFormField(
              controller: _speed,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Average speed (km/h)',
              ),
              validator: (value) {
                final number = double.tryParse(value ?? '');
                return number == null || number < 5 || number > 90
                    ? 'Speed must be 5–90 km/h'
                    : null;
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              initialValue: _routeId,
              decoration: const InputDecoration(labelText: 'Route'),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Unassigned'),
                ),
                for (final route in widget.routes)
                  DropdownMenuItem<int?>(
                    value: route.id,
                    child: Text('${route.routeCode} · ${route.origin}'),
                  ),
              ],
              onChanged: (value) => setState(() => _routeId = value),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Service status'),
              items: const [
                DropdownMenuItem(value: 'active', child: Text('Active')),
                DropdownMenuItem(value: 'delayed', child: Text('Delayed')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _status = value);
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

class _BusDetailRow extends StatelessWidget {
  const _BusDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}
