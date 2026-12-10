import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _authTokenKey = 'smarttransit_access_token';
const _configuredBaseUrl = String.fromEnvironment('API_BASE_URL');

String get _defaultBaseUrl {
  if (_configuredBaseUrl.isNotEmpty) return _configuredBaseUrl;
  return kIsWeb ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';
}

class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    Dio? dio,
    FlutterSecureStorage? storage,
    String? baseUrl,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? _defaultBaseUrl,
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
                headers: const {'Accept': 'application/json'},
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read(key: _authTokenKey);
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;
  final FlutterSecureStorage _storage;

  Future<UserProfile?> restoreSession() async {
    final token = await _storage.read(key: _authTokenKey);
    if (token == null || token.isEmpty) return null;

    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/auth/me');
      return UserProfile.fromJson(response.data!);
    } on DioException catch (error) {
      if (error.response?.statusCode == 401 ||
          error.response?.statusCode == 403) {
        await _storage.delete(key: _authTokenKey);
        return null;
      }
      throw _toApiException(error);
    }
  }

  Future<UserProfile> login({
    required String username,
    required String password,
  }) async {
    return _authenticate('/api/auth/login', {
      'username': username,
      'password': password,
    });
  }

  Future<UserProfile> register({
    required String username,
    required String email,
    required String fullName,
    required String password,
  }) async {
    return _authenticate('/api/auth/register', {
      'username': username,
      'email': email,
      'full_name': fullName,
      'password': password,
    });
  }

  Future<UserProfile> _authenticate(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: body);
      final data = response.data!;
      final token = data['access_token'] as String;
      await _storage.write(key: _authTokenKey, value: token);
      return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<void> logout() => _storage.delete(key: _authTokenKey);

  Future<List<dynamic>> getRoutes() => _getList('/api/routes');
  Future<List<dynamic>> getBuses() => _getList('/api/buses');
  Future<List<dynamic>> getEtas() => _getList('/api/predictions/eta');

  Future<List<dynamic>> _getList(String path) async {
    try {
      final response = await _dio.get<List<dynamic>>(path);
      final data = response.data;
      if (data == null) {
        throw const ApiException('The server returned an empty response.');
      }
      return data;
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  ApiException _toApiException(DioException error) {
    final responseData = error.response?.data;
    if (responseData is Map && responseData['detail'] is String) {
      return ApiException(responseData['detail'] as String);
    }
    if (error.response == null) {
      return ApiException(
        'Cannot reach ${_dio.options.baseUrl}. Check that the backend is running '
        'and the API_BASE_URL is correct.',
      );
    }
    return ApiException(
      'Request failed (${error.response?.statusCode ?? 'unknown status'}).',
    );
  }
}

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
        role: json['role'] as String,
      );
}

class TransitRoute {
  const TransitRoute({
    required this.routeCode,
    required this.name,
    required this.origin,
    required this.destination,
    required this.distanceKm,
    required this.colorHex,
    required this.stops,
  });

  final String routeCode;
  final String name;
  final String origin;
  final String destination;
  final double distanceKm;
  final String colorHex;
  final List<dynamic> stops;

  factory TransitRoute.fromJson(Map<String, dynamic> json) => TransitRoute(
        routeCode: json['route_code'] as String,
        name: json['name'] as String,
        origin: json['origin'] as String,
        destination: json['destination'] as String,
        distanceKm: (json['distance_km'] as num).toDouble(),
        colorHex: json['color_hex'] as String,
        stops: json['stops'] as List<dynamic>? ?? const [],
      );
}

class TransitBus {
  const TransitBus({
    required this.busNumber,
    required this.routeCode,
    required this.status,
    required this.currentLat,
    required this.currentLon,
  });

  final String busNumber;
  final String? routeCode;
  final String status;
  final double? currentLat;
  final double? currentLon;

  factory TransitBus.fromJson(Map<String, dynamic> json) => TransitBus(
        busNumber: json['bus_number'] as String,
        routeCode: json['route_code'] as String?,
        status: json['status'] as String,
        currentLat: (json['current_lat'] as num?)?.toDouble(),
        currentLon: (json['current_lon'] as num?)?.toDouble(),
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
  });

  final String busNumber;
  final String routeCode;
  final String stopName;
  final String delayCategory;
  final double confidenceScore;
  final int remainingSeconds;

  factory ArrivalPrediction.fromJson(Map<String, dynamic> json) =>
      ArrivalPrediction(
        busNumber: json['bus_number'] as String,
        routeCode: json['route_code'] as String,
        stopName: json['stop_name'] as String,
        delayCategory: json['delay_category'] as String,
        confidenceScore: (json['confidence_score'] as num).toDouble(),
        remainingSeconds: json['predicted_remaining_sec'] as int,
      );
}
