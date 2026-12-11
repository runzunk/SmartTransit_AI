import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/models.dart';
import 'tracking_ui.dart';

class LiveBusTrackingScreen extends StatefulWidget {
  const LiveBusTrackingScreen({
    super.key,
    required this.api,
    required this.user,
    required this.onSignedOut,
  });

  final ApiClient api;
  final UserProfile user;
  final Future<void> Function() onSignedOut;

  @override
  State<LiveBusTrackingScreen> createState() => _LiveBusTrackingScreenState();
}

class _LiveBusTrackingScreenState extends State<LiveBusTrackingScreen> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          TrackingHeader(
            fullName: widget.user.fullName,
            role: widget.user.role,
            onSignOut: widget.onSignedOut,
          ),
          Expanded(
            child: IndexedStack(
              index: _selectedTab,
              children: [
                LiveEtaTab(api: widget.api),
                MapStopsTab(api: widget.api),
                SchedulesTab(api: widget.api),
                AlertsTab(api: widget.api),
              ],
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: NavigationBar(
      height: 70,
      selectedIndex: _selectedTab,
      onDestinationSelected: (index) => setState(() => _selectedTab = index),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.schedule_rounded),
          label: 'Live ETA',
        ),
        NavigationDestination(
          icon: Icon(Icons.map_outlined),
          label: 'Map & Stops',
        ),
        NavigationDestination(
          icon: Icon(Icons.table_rows_outlined),
          label: 'Schedules',
        ),
        NavigationDestination(
          icon: Icon(Icons.notifications_none_rounded),
          label: 'Alerts',
        ),
      ],
    ),
  );
}

class LiveEtaTab extends StatefulWidget {
  const LiveEtaTab({super.key, required this.api});

  final ApiClient api;

  @override
  State<LiveEtaTab> createState() => _LiveEtaTabState();
}

class _LiveEtaTabState extends State<LiveEtaTab> {
  final _search = TextEditingController();
  String _route = 'All Routes';
  String _destination = 'All Stops';
  late Future<List<ArrivalPrediction>> _future;
  Timer? _refreshTimer;
  bool _requestInFlight = false;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted || _requestInFlight) return;
      setState(_load);
    });
  }

  void _load() {
    _requestInFlight = true;
    _future = widget.api.getEtas().whenComplete(() {
      _requestInFlight = false;
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!_requestInFlight) setState(_load);
    await _future;
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _refresh,
    child: FutureBuilder<List<ArrivalPrediction>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TrackingError(error: snapshot.error!, onRetry: _refresh);
        }
        final all = snapshot.data;
        if (all == null) {
          return const Center(child: CircularProgressIndicator());
        }

        final routes = all.map((eta) => eta.routeCode).toSet().toList()..sort();
        final stops = all.map((eta) => eta.stopName).toSet().toList()..sort();
        final query = _search.text.trim().toLowerCase();
        final predictions = all.where((eta) {
          final matchesRoute =
              _route == 'All Routes' || eta.routeCode == _route;
          final matchesStop =
              _destination == 'All Stops' || eta.stopName == _destination;
          final matchesQuery =
              query.isEmpty ||
              '${eta.busNumber} ${eta.routeCode} ${eta.stopName}'
                  .toLowerCase()
                  .contains(query);
          return matchesRoute && matchesStop && matchesQuery;
        }).toList();

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Search bus, route, or stop',
                      hintText: 'e.g. R101 or Central Station',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: _filterDropdown(
                    label: 'Route',
                    value: _route,
                    values: ['All Routes', ...routes],
                    onChanged: (value) => setState(() => _route = value),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 250,
                child: _filterDropdown(
                  label: 'Destination stop',
                  value: _destination,
                  values: ['All Stops', ...stops],
                  onChanged: (value) => setState(() => _destination = value),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (predictions.isEmpty)
              const TrackingEmpty(message: 'No buses match your filters.')
            else
              for (final prediction in predictions) ...[
                _PredictionCard(prediction: prediction),
                const SizedBox(height: 12),
              ],
          ],
        );
      },
    ),
  );
}

class _PredictionCard extends StatelessWidget {
  const _PredictionCard({required this.prediction});

  final ArrivalPrediction prediction;

  @override
  Widget build(BuildContext context) {
    final delayed = prediction.delaySeconds > 120;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                RoutePill(prediction.routeCode),
                Text(
                  prediction.busNumber,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                StatusPill(
                  text: _humanize(prediction.delayCategory),
                  isDelayed: delayed,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Target stop: '),
                  TextSpan(
                    text: prediction.stopName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text:
                        ' · ${prediction.remainingDistanceKm.toStringAsFixed(2)} km away',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Metric(
                    title: 'PREDICTED ETA',
                    value: _time(prediction.predictedEta),
                    detail: 'in ${_duration(prediction.remainingSeconds)}',
                  ),
                ),
                Expanded(
                  child: _Metric(
                    title: 'SCHEDULED',
                    value: _time(prediction.scheduledEta),
                    detail: _delayText(prediction.delaySeconds),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    title: 'CONFIDENCE',
                    value: '${(prediction.confidenceScore * 100).round()}%',
                    detail:
                        '${_duration(prediction.intervalLowSeconds)}–'
                        '${_duration(prediction.intervalHighSeconds)}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              prediction.fallbackToSchedule
                  ? 'Schedule fallback · ${prediction.modelUsed}'
                  : 'Model: ${prediction.modelUsed}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.title,
    required this.value,
    required this.detail,
  });

  final String title;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: trackingMutedInk,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        Text(
          detail,
          style: const TextStyle(fontSize: 11, color: Color(0xFF697184)),
        ),
      ],
    ),
  );
}

class MapStopsTab extends StatefulWidget {
  const MapStopsTab({super.key, required this.api});

  final ApiClient api;

  @override
  State<MapStopsTab> createState() => _MapStopsTabState();
}

class _MapStopsTabState extends State<MapStopsTab> {
  int? _selectedRouteId;
  int? _selectedBusId;
  late Future<_MapData> _future;
  Future<List<Map<String, dynamic>>>? _stopEtas;

  @override
  void initState() {
    super.initState();
    _load();
    _stopEtas = Future.value(const []);
  }

  void _load() {
    _future = _fetch();
  }

  Future<_MapData> _fetch() async {
    final routesFuture = widget.api.getRoutes();
    final busesFuture = widget.api.getBuses();
    return _MapData(await routesFuture, await busesFuture);
  }

  Future<void> _refresh() async {
    setState(() {
      _load();
      _stopEtas = Future.value(const []);
      _selectedBusId = null;
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _refresh,
    child: FutureBuilder<_MapData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TrackingError(error: snapshot.error!, onRetry: _refresh);
        }
        final data = snapshot.data;
        if (data == null) {
          return ListView(
            physics: AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(height: 170),
              Center(child: CircularProgressIndicator()),
            ],
          );
        }

        final routeId = _selectedRouteId;
        final buses = data.buses
            .where((bus) => routeId == null || bus.currentRouteId == routeId)
            .toList();
        final selectedBus = buses.where((bus) => bus.id == _selectedBusId);
        final bus = selectedBus.isNotEmpty
            ? selectedBus.first
            : buses.isEmpty
            ? null
            : buses.first;
        if (bus != null && bus.id != _selectedBusId) {
          _selectedBusId = bus.id;
          _stopEtas = widget.api.getRouteStopEtas(bus.id);
        }
        final visibleRoutes = routeId == null
            ? data.routes
            : data.routes.where((route) => route.id == routeId).toList();
        final visibleBuses = routeId == null
            ? data.buses
            : data.buses
                  .where((vehicle) => vehicle.currentRouteId == routeId)
                  .toList();

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            TrackingSectionCard(
              title: 'Live vehicle positions',
              child: Column(
                children: [
                  DropdownButtonFormField<int?>(
                    initialValue: _selectedRouteId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Route'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('All Routes'),
                      ),
                      for (final route in data.routes)
                        DropdownMenuItem<int?>(
                          value: route.id,
                          child: Text('${route.routeCode} · ${route.name}'),
                        ),
                    ],
                    onChanged: (value) {
                      final routeBuses = data.buses
                          .where(
                            (vehicle) =>
                                value == null ||
                                vehicle.currentRouteId == value,
                          )
                          .toList();
                      setState(() {
                        _selectedRouteId = value;
                        _selectedBusId = routeBuses.isEmpty
                            ? null
                            : routeBuses.first.id;
                        _stopEtas = _selectedBusId == null
                            ? Future.value(const [])
                            : widget.api.getRouteStopEtas(_selectedBusId!);
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  RouteMapPreview(routes: visibleRoutes, buses: visibleBuses),
                  if (visibleBuses.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 14,
                      children: [
                        for (final vehicle in visibleBuses)
                          Chip(
                            avatar: Icon(
                              Icons.directions_bus,
                              size: 18,
                              color: vehicle.gpsValid
                                  ? Colors.green
                                  : Colors.grey,
                            ),
                            label: Text(vehicle.busNumber),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            TrackingSectionCard(
              title: 'Stop-by-stop ETA breakdown',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: bus?.id,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Bus'),
                    items: [
                      for (final vehicle in buses)
                        DropdownMenuItem<int>(
                          value: vehicle.id,
                          child: Text(
                            '${vehicle.busNumber} (${vehicle.routeCode ?? 'No route'})',
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _selectedBusId = value;
                        _stopEtas = widget.api.getRouteStopEtas(value);
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  if (bus == null)
                    const TrackingEmpty(message: 'No buses on this route.')
                  else
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _stopEtas,
                      builder: (context, stopSnapshot) {
                        if (stopSnapshot.hasError) {
                          return Text(
                            'Could not load stop ETAs: ${stopSnapshot.error}',
                          );
                        }
                        if (!stopSnapshot.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        final rows = stopSnapshot.data!;
                        if (rows.isEmpty) {
                          return const TrackingEmpty(
                            message: 'No upcoming stop predictions.',
                          );
                        }
                        return Column(
                          children: [
                            for (final row in rows)
                              _StopEtaRow(prediction: row),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _MapData {
  const _MapData(this.routes, this.buses);

  final List<TransitRoute> routes;
  final List<TransitBus> buses;
}

class _StopEtaRow extends StatelessWidget {
  const _StopEtaRow({required this.prediction});

  final Map<String, dynamic> prediction;

  @override
  Widget build(BuildContext context) {
    final name = prediction['stop_name']?.toString() ?? 'Stop';
    final eta = DateTime.tryParse(
      prediction['predicted_eta_iso']?.toString() ?? '',
    );
    final remaining = (prediction['predicted_remaining_sec'] as num?)?.toInt();
    final distance = (prediction['remaining_distance_km'] as num?)?.toDouble();
    final delay = (prediction['predicted_delay_sec'] as num?)?.toInt() ?? 0;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: trackingLineColor)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${distance?.toStringAsFixed(2) ?? '—'} km · '
                  'ETA ${eta == null ? '—' : _time(eta)}',
                  style: const TextStyle(color: trackingMutedInk, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                remaining == null ? '—' : _duration(remaining),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              StatusPill(text: _delayText(delay), isDelayed: delay > 120),
            ],
          ),
        ],
      ),
    );
  }
}

class SchedulesTab extends StatefulWidget {
  const SchedulesTab({super.key, required this.api});

  final ApiClient api;

  @override
  State<SchedulesTab> createState() => _SchedulesTabState();
}

class _SchedulesTabState extends State<SchedulesTab> {
  String _route = 'All Routes';
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.getSchedules();
  }

  Future<void> _refresh() async {
    setState(_load);
    await _future;
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _refresh,
    child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TrackingError(error: snapshot.error!, onRetry: _refresh);
        }
        final schedules = snapshot.data;
        if (schedules == null) {
          return ListView(
            physics: AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(height: 170),
              Center(child: CircularProgressIndicator()),
            ],
          );
        }
        final routes =
            schedules
                .map((schedule) => schedule['route_code']?.toString())
                .whereType<String>()
                .toSet()
                .toList()
              ..sort();
        final trips = schedules
            .where(
              (schedule) =>
                  _route == 'All Routes' || schedule['route_code'] == _route,
            )
            .toList();

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            TrackingSectionCard(
              title: 'Planned trip timetables',
              child: Column(
                children: [
                  _filterDropdown(
                    label: 'Filter route',
                    value: _route,
                    values: ['All Routes', ...routes],
                    onChanged: (value) => setState(() => _route = value),
                  ),
                  const SizedBox(height: 12),
                  if (trips.isEmpty)
                    const TrackingEmpty(message: 'No published schedules.')
                  else
                    for (final trip in trips) _ScheduleRow(schedule: trip),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.schedule});

  final Map<String, dynamic> schedule;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 13),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: trackingLineColor)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            schedule['trip_id']?.toString() ?? 'Trip',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ),
        Expanded(
          flex: 2,
          child: Text(
            '${schedule['route_code'] ?? '—'}\n'
            '${schedule['bus_number'] ?? 'Bus unassigned'}',
            style: const TextStyle(fontSize: 12, height: 1.5),
          ),
        ),
        Expanded(
          flex: 3,
          child: Text(
            '${schedule['stop_sequence'] ?? ''} '
            '${schedule['stop_name'] ?? 'Stop'}',
            style: const TextStyle(fontSize: 12, height: 1.5),
          ),
        ),
        Expanded(
          flex: 2,
          child: Text(
            '${schedule['scheduled_arrival'] ?? '—'}\n'
            '${schedule['scheduled_departure'] ?? '—'}',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ),
      ],
    ),
  );
}

class AlertsTab extends StatefulWidget {
  const AlertsTab({super.key, required this.api});

  final ApiClient api;

  @override
  State<AlertsTab> createState() => _AlertsTabState();
}

class _AlertsTabState extends State<AlertsTab> {
  late Future<List<TransitNotification>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.getNotifications();
  }

  Future<void> _refresh() async {
    setState(_load);
    await _future;
  }

  Future<void> _markRead(TransitNotification notification) async {
    if (notification.isRead) return;
    try {
      await widget.api.markNotificationRead(notification.id);
      if (mounted) await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not mark alert as read: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _refresh,
    child: FutureBuilder<List<TransitNotification>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TrackingError(error: snapshot.error!, onRetry: _refresh);
        }
        final alerts = snapshot.data;
        if (alerts == null) {
          return ListView(
            physics: AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(height: 170),
              Center(child: CircularProgressIndicator()),
            ],
          );
        }
        if (alerts.isEmpty) {
          return ListView(
            physics: AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(height: 100),
              TrackingEmpty(message: 'No service alerts yet.'),
            ],
          );
        }
        return ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          itemCount: alerts.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final alert = alerts[index];
            final isUrgent =
                alert.severity.toLowerCase() == 'high' ||
                alert.severity.toLowerCase() == 'critical';
            return InkWell(
              onTap: () => _markRead(alert),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: BoxDecoration(
                  color: isUrgent
                      ? const Color(0xFFFFF0F3)
                      : const Color(0xFFFFF8E8),
                  borderRadius: BorderRadius.circular(14),
                  border: Border(
                    left: BorderSide(
                      color: isUrgent
                          ? const Color(0xFFD21F3C)
                          : const Color(0xFFE28B21),
                      width: 5,
                    ),
                  ),
                ),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            alert.title,
                            style: TextStyle(
                              color: isUrgent
                                  ? const Color(0xFF7C1B2B)
                                  : const Color(0xFF674516),
                              fontWeight: alert.isRead
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _dateTime(alert.createdAt),
                          style: const TextStyle(
                            color: trackingMutedInk,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      alert.message,
                      style: TextStyle(
                        color: isUrgent
                            ? const Color(0xFF7C1B2B)
                            : const Color(0xFF674516),
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${alert.severity} · ${alert.isRead ? 'Read' : 'Tap to mark read'}',
                      style: const TextStyle(
                        color: trackingMutedInk,
                        fontSize: 11,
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
  );
}

Widget _filterDropdown({
  required String label,
  required String value,
  required List<String> values,
  required ValueChanged<String> onChanged,
}) => DropdownButtonFormField<String>(
  initialValue: values.contains(value) ? value : values.first,
  isExpanded: true,
  decoration: InputDecoration(labelText: label),
  items: values
      .map((item) => DropdownMenuItem(value: item, child: Text(item)))
      .toList(),
  onChanged: (next) {
    if (next != null) onChanged(next);
  },
);

String _time(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final suffix = local.hour < 12 ? 'AM' : 'PM';
  return '$hour:${local.minute.toString().padLeft(2, '0')} $suffix';
}

String _dateTime(DateTime value) {
  final local = value.toLocal();
  return '${local.month}/${local.day} ${_time(local)}';
}

String _duration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final minutes = seconds ~/ 60;
  final remainder = seconds % 60;
  if (minutes < 60) {
    return remainder == 0 ? '${minutes}m' : '${minutes}m ${remainder}s';
  }
  final hours = minutes ~/ 60;
  return '${hours}h ${minutes % 60}m';
}

String _delayText(int seconds) {
  if (seconds.abs() < 60) return 'On time';
  final prefix = seconds > 0 ? '+' : '−';
  return '$prefix${(seconds.abs() / 60).toStringAsFixed(1)} min';
}

String _humanize(String value) => value
    .split('_')
    .map(
      (part) =>
          part.isEmpty ? part : '${part[0].toUpperCase()}${part.substring(1)}',
    )
    .join(' ');
