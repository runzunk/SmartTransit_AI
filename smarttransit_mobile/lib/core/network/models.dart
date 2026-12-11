class UserProfile {
  const UserProfile({
    required this.username,
    required this.fullName,
    required this.role,
  });

  final String username;
  final String fullName;
  final String role;

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    username: json['username'] as String,
    fullName: json['full_name'] as String,
    role: json['role'] as String? ?? 'passenger',
  );
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
  });

  final int id;
  final String username;
  final String fullName;
  final String email;
  final String role;
  final bool isActive;

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
    id: (json['id'] as num).toInt(),
    username: json['username'] as String,
    fullName: json['full_name'] as String,
    email: json['email'] as String,
    role: json['role'] as String,
    isActive: json['is_active'] as bool,
  );
}

class TransitRoute {
  const TransitRoute({
    required this.id,
    required this.routeCode,
    required this.name,
    required this.origin,
    required this.destination,
    required this.distanceKm,
    required this.colorHex,
    required this.isActive,
    required this.stops,
  });

  final int id;
  final String routeCode;
  final String name;
  final String origin;
  final String destination;
  final double distanceKm;
  final String colorHex;
  final bool isActive;
  final List<dynamic> stops;

  factory TransitRoute.fromJson(Map<String, dynamic> json) => TransitRoute(
    id: (json['id'] as num).toInt(),
    routeCode: json['route_code'] as String,
    name: json['name'] as String,
    origin: json['origin'] as String,
    destination: json['destination'] as String,
    distanceKm: (json['distance_km'] as num).toDouble(),
    colorHex: json['color_hex'] as String? ?? '#087E75',
    isActive: json['is_active'] as bool? ?? true,
    stops: json['stops'] as List<dynamic>? ?? const [],
  );
}

class TransitBus {
  const TransitBus({
    required this.id,
    required this.busNumber,
    required this.registrationPlate,
    required this.capacity,
    required this.currentRouteId,
    required this.routeCode,
    required this.status,
    required this.currentLat,
    required this.currentLon,
    required this.avgSpeedKmh,
    required this.lastDelaySeconds,
    required this.gpsValid,
    required this.trafficCondition,
    required this.weather,
  });

  final int id;
  final String busNumber;
  final String registrationPlate;
  final int capacity;
  final int? currentRouteId;
  final String? routeCode;
  final String status;
  final double? currentLat;
  final double? currentLon;
  final double avgSpeedKmh;
  final int lastDelaySeconds;
  final bool gpsValid;
  final String trafficCondition;
  final String weather;

  factory TransitBus.fromJson(Map<String, dynamic> json) => TransitBus(
    id: (json['id'] as num).toInt(),
    busNumber: json['bus_number'] as String,
    registrationPlate: json['registration_plate'] as String,
    capacity: (json['capacity'] as num).toInt(),
    currentRouteId: (json['current_route_id'] as num?)?.toInt(),
    routeCode: json['route_code'] as String?,
    status: json['status'] as String,
    currentLat: (json['current_lat'] as num?)?.toDouble(),
    currentLon: (json['current_lon'] as num?)?.toDouble(),
    avgSpeedKmh: (json['avg_speed_kmh'] as num).toDouble(),
    lastDelaySeconds: (json['last_observed_delay_sec'] as num).toInt(),
    gpsValid: json['gps_valid'] as bool,
    trafficCondition: json['traffic_condition'] as String,
    weather: json['weather'] as String,
  );
}

class ArrivalPrediction {
  const ArrivalPrediction({
    required this.busNumber,
    required this.routeCode,
    required this.stopName,
    required this.delayCategory,
    required this.confidenceScore,
    required this.remainingSeconds,
    required this.predictedEta,
    required this.scheduledEta,
    required this.delaySeconds,
    required this.modelUsed,
    required this.fallbackToSchedule,
    required this.intervalLowSeconds,
    required this.intervalHighSeconds,
    required this.remainingDistanceKm,
  });

  final String busNumber;
  final String routeCode;
  final String stopName;
  final String delayCategory;
  final double confidenceScore;
  final int remainingSeconds;
  final DateTime predictedEta, scheduledEta;
  final int delaySeconds;
  final String modelUsed;
  final bool fallbackToSchedule;
  final int intervalLowSeconds, intervalHighSeconds;
  final double remainingDistanceKm;

  factory ArrivalPrediction.fromJson(Map<String, dynamic> json) =>
      ArrivalPrediction(
        busNumber: json['bus_number'] as String,
        routeCode: json['route_code'] as String,
        stopName: json['stop_name'] as String,
        delayCategory: json['delay_category'] as String,
        confidenceScore: (json['confidence_score'] as num).toDouble(),
        remainingSeconds: (json['predicted_remaining_sec'] as num).toInt(),
        predictedEta: DateTime.parse(json['predicted_eta_iso'] as String),
        scheduledEta: DateTime.parse(json['scheduled_arrival_iso'] as String),
        delaySeconds: (json['predicted_delay_sec'] as num).toInt(),
        modelUsed: json['model_used'] as String,
        fallbackToSchedule: json['fallback_to_schedule'] as bool,
        intervalLowSeconds: (json['interval_low_sec'] as num).toInt(),
        intervalHighSeconds: (json['interval_high_sec'] as num).toInt(),
        remainingDistanceKm: (json['remaining_distance_km'] as num).toDouble(),
      );
}

class TransitNotification {
  const TransitNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.severity,
    required this.isRead,
    required this.createdAt,
  });

  final int id;
  final String title;
  final String message;
  final String severity;
  final bool isRead;
  final DateTime createdAt;

  factory TransitNotification.fromJson(Map<String, dynamic> json) =>
      TransitNotification(
        id: (json['id'] as num).toInt(),
        title: json['title'] as String,
        message: json['message'] as String,
        severity: json['severity'] as String,
        isRead: json['is_read'] as bool,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}
