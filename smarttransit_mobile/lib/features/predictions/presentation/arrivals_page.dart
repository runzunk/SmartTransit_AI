import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/models.dart';
import '../../../services/widgets/async_content.dart';

class ArrivalsPage extends StatefulWidget {
  const ArrivalsPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<ArrivalsPage> createState() => _ArrivalsPageState();
}

class _ArrivalsPageState extends State<ArrivalsPage> {
  late Future<List<ArrivalPrediction>> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.api.getEtas();
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async {
      setState(_load);
      await _future;
    },
    child: AsyncContent<ArrivalPrediction>(
      future: _future,
      emptyMessage: 'No arrival predictions found',
      onRetry: () => setState(_load),
      itemBuilder: (context, eta) {
        final etaTime = eta.predictedEta.toLocal();
        final timeLabel =
            '${etaTime.hour.toString().padLeft(2, '0')}:'
            '${etaTime.minute.toString().padLeft(2, '0')}';
        final delayed = eta.delaySeconds > 120;
        return Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Icon(
                  Icons.directions_bus_filled_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              title: Text(
                '${eta.busNumber} · ${eta.stopName}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${eta.routeCode} · ${eta.delayCategory}\n'
                '${(eta.confidenceScore * 100).round()}% confidence'
                '${eta.fallbackToSchedule ? ' · Schedule fallback' : ' · ${eta.modelUsed}'}',
              ),
              isThreeLine: true,
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    eta.remainingSeconds < 60
                        ? 'Now'
                        : '${(eta.remainingSeconds / 60).ceil()} min',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    timeLabel,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: delayed
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
