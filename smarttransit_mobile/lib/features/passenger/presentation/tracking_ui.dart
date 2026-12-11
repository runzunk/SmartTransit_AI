import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/network/models.dart';
import '../../../services/widgets/async_content.dart';

const trackingInk = Color(0xFF11172E);
const trackingMutedInk = Color(0xFF596176);
const trackingLineColor = Color(0xFFE9E7F0);

class TrackingHeader extends StatelessWidget {
  const TrackingHeader({
    super.key,
    required this.fullName,
    required this.role,
    required this.onSignOut,
  });

  final String fullName;
  final String role;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xFF244BC7), Color(0xFF101936)]),
    ),
    child: Row(
      children: [
        const Icon(Icons.directions_bus_filled_rounded, color: Colors.white),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SMARTTRANSIT AI MOBILE',
                style: TextStyle(
                  color: Color(0xFFDCE5FF),
                  fontSize: 11,
                  letterSpacing: .5,
                ),
              ),
              SizedBox(height: 3),
              Text(
                'Live Bus ETA & Tracking',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        AccountMenu(fullName: fullName, role: role, onSignOut: onSignOut),
      ],
    ),
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.text, this.isDelayed = false});

  final String text;
  final bool isDelayed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: isDelayed ? const Color(0xFFFFE6E9) : const Color(0xFFD8FFF0),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: isDelayed ? const Color(0xFFB4233C) : const Color(0xFF087B5D),
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class RoutePill extends StatelessWidget {
  const RoutePill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xFFE9E7FF),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Color(0xFF4B44B3),
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class TrackingSectionCard extends StatelessWidget {
  const TrackingSectionCard({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: trackingInk,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
}

class TrackingError extends StatelessWidget {
  const TrackingError({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(24),
    children: [
      const SizedBox(height: 80),
      const Icon(Icons.cloud_off_outlined, size: 42),
      const SizedBox(height: 12),
      Text('$error', textAlign: TextAlign.center),
      const SizedBox(height: 12),
      Center(
        child: FilledButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ),
    ],
  );
}

class TrackingEmpty extends StatelessWidget {
  const TrackingEmpty({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      children: [
        const Icon(Icons.search_off, color: trackingMutedInk, size: 36),
        const SizedBox(height: 8),
        Text(message, style: const TextStyle(color: trackingMutedInk)),
      ],
    ),
  );
}

class RouteMapPreview extends StatelessWidget {
  const RouteMapPreview({super.key, required this.routes, required this.buses});

  final List<TransitRoute> routes;
  final List<TransitBus> buses;

  @override
  Widget build(BuildContext context) {
    final visibleRoutes = routes
        .where((route) => _routePoints(route).isNotEmpty)
        .toList();
    if (visibleRoutes.isEmpty) {
      return const SizedBox(
        height: 180,
        child: Center(child: Text('Route coordinates are not available.')),
      );
    }

    return Container(
      height: 300,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF8F8FE),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: trackingLineColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _RouteMapPainter(routes: visibleRoutes, buses: buses),
      ),
    );
  }
}

class _RouteMapPainter extends CustomPainter {
  _RouteMapPainter({required this.routes, required this.buses}) {
    final coordinates = <Offset>[
      for (final route in routes) ..._routePoints(route),
      for (final bus in buses)
        if (bus.currentLat != null && bus.currentLon != null)
          Offset(bus.currentLon!, bus.currentLat!),
    ];
    minX = coordinates.map((point) => point.dx).reduce(math.min);
    maxX = coordinates.map((point) => point.dx).reduce(math.max);
    minY = coordinates.map((point) => point.dy).reduce(math.min);
    maxY = coordinates.map((point) => point.dy).reduce(math.max);
  }

  final List<TransitRoute> routes;
  final List<TransitBus> buses;
  late final double minX, maxX, minY, maxY;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFFEDEDF7)
      ..strokeWidth = .6;
    for (double x = 18; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 18; y < size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    for (final route in routes) {
      final points = _routePoints(
        route,
      ).map((point) => _project(point, size)).toList();
      final color = _routeColor(route.colorHex);
      if (points.length > 1) {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..strokeWidth = 2.5
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      for (final point in points) {
        canvas.drawCircle(point, 4, Paint()..color = Colors.white);
        canvas.drawCircle(
          point,
          3,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
      if (points.isNotEmpty) {
        _drawLabel(
          canvas,
          route.routeCode,
          points.first + const Offset(5, -12),
        );
      }
    }

    for (final bus in buses) {
      if (bus.currentLat == null || bus.currentLon == null) continue;
      final point = _project(Offset(bus.currentLon!, bus.currentLat!), size);
      final color = bus.gpsValid ? const Color(0xFF168D67) : Colors.grey;
      canvas.drawCircle(point, 8, Paint()..color = color);
      canvas.drawCircle(
        point,
        8,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      _drawLabel(canvas, bus.busNumber, point + const Offset(8, -8));
    }
  }

  Offset _project(Offset coordinate, Size size) {
    const padding = 22.0;
    final width = math.max(1.0, maxX - minX);
    final height = math.max(1.0, maxY - minY);
    return Offset(
      padding + (coordinate.dx - minX) / width * (size.width - padding * 2),
      size.height -
          padding -
          (coordinate.dy - minY) / height * (size.height - padding * 2),
    );
  }

  void _drawLabel(Canvas canvas, String text, Offset position) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: trackingInk,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 110);
    painter.paint(canvas, position);
  }

  @override
  bool shouldRepaint(covariant _RouteMapPainter oldDelegate) =>
      oldDelegate.routes != routes || oldDelegate.buses != buses;
}

List<Offset> _routePoints(TransitRoute route) => [
  for (final value in route.stops)
    if (value is Map && value['latitude'] is num && value['longitude'] is num)
      Offset(
        (value['longitude'] as num).toDouble(),
        (value['latitude'] as num).toDouble(),
      ),
];

Color _routeColor(String colorHex) {
  final value = int.tryParse(colorHex.replaceFirst('#', ''), radix: 16);
  return value == null ? const Color(0xFF5379E8) : Color(0xFF000000 | value);
}
