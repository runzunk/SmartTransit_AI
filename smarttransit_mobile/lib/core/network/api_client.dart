import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../storage/token_storage.dart';
import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({Dio? dio, TokenStorage? tokenStorage, String? baseUrl})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl ?? defaultApiBaseUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
              headers: const {'Accept': 'application/json'},
            ),
          ),
      _tokenStorage = tokenStorage ?? const TokenStorage() {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _tokenStorage.read();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  final TokenStorage _tokenStorage;

  Future<UserProfile?> restoreSession() async {
    final token = await _tokenStorage.read();
    if (token == null || token.isEmpty) return null;

    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/auth/me');
      final data = response.data;
      if (data == null) {
        throw const ApiException('The server returned an empty user profile.');
      }
      return UserProfile.fromJson(data);
    } on DioException catch (error) {
      if (error.response?.statusCode == 401 ||
          error.response?.statusCode == 403) {
        await _tokenStorage.clear();
        return null;
      }
      throw _toApiException(error);
    }
  }

  Future<UserProfile> login({
    required String username,
    required String password,
  }) => _authenticate('/api/auth/login', {
    'username': username,
    'password': password,
  });

  Future<UserProfile> register({
    required String username,
    required String email,
    required String fullName,
    required String password,
  }) => _authenticate('/api/auth/register', {
    'username': username,
    'email': email,
    'full_name': fullName,
    'password': password,
  });

  Future<UserProfile> _authenticate(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: body);
      final data = response.data;
      if (data == null ||
          data['access_token'] is! String ||
          data['user'] is! Map<String, dynamic>) {
        throw const ApiException(
          'The server returned an invalid login response.',
        );
      }

      final user = UserProfile.fromJson(data['user'] as Map<String, dynamic>);
      await _tokenStorage.save(data['access_token'] as String);
      return user;
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<void> logout() => _tokenStorage.clear();

  Future<List<TransitRoute>> getRoutes({String? query}) => _getList(
    '/api/routes',
    TransitRoute.fromJson,
    queryParameters: query == null || query.trim().isEmpty
        ? null
        : {'q': query.trim()},
  );

  Future<TransitRoute> createRoute({
    required String routeCode,
    required String name,
    required String origin,
    required String destination,
    required double distanceKm,
    required String colorHex,
  }) async {
    final response = await _postObject('/api/routes', {
      'route_code': routeCode,
      'name': name,
      'origin': origin,
      'destination': destination,
      'distance_km': distanceKm,
      'color_hex': colorHex,
      'is_active': true,
    });
    return TransitRoute.fromJson(response);
  }

  Future<TransitRoute> updateRoute(
    int routeId, {
    required String name,
    required String origin,
    required String destination,
    required double distanceKm,
    required String colorHex,
    required bool isActive,
  }) async {
    final response = await _putObject('/api/routes/$routeId', {
      'name': name,
      'origin': origin,
      'destination': destination,
      'distance_km': distanceKm,
      'color_hex': colorHex,
      'is_active': isActive,
    });
    return TransitRoute.fromJson(response);
  }

  Future<List<Map<String, dynamic>>> getSchedules({int? routeId}) =>
      _getMapList(
        '/api/schedules',
        queryParameters: routeId == null ? null : {'route_id': routeId},
      );

  Future<List<TransitBus>> getBuses({String? query, int? routeId}) {
    final params = <String, dynamic>{};
    if (query != null && query.trim().isNotEmpty) params['q'] = query.trim();
    if (routeId != null) params['route_id'] = routeId;
    return _getList(
      '/api/buses',
      TransitBus.fromJson,
      queryParameters: params.isEmpty ? null : params,
    );
  }

  Future<TransitBus> createBus({
    required String busNumber,
    required String registrationPlate,
    required int capacity,
    int? routeId,
    required String status,
    required double averageSpeedKmh,
  }) async {
    final response = await _postObject('/api/buses', {
      'bus_number': busNumber,
      'registration_plate': registrationPlate,
      'capacity': capacity,
      'current_route_id': routeId,
      'status': status,
      'avg_speed_kmh': averageSpeedKmh,
    });
    return TransitBus.fromJson(response);
  }

  Future<TransitBus> updateBus(
    int busId, {
    required int capacity,
    int? routeId,
    required String status,
    required double averageSpeedKmh,
  }) async {
    final response = await _putObject('/api/buses/$busId', {
      'capacity': capacity,
      'current_route_id': routeId,
      'status': status,
      'avg_speed_kmh': averageSpeedKmh,
    });
    return TransitBus.fromJson(response);
  }

  Future<List<ArrivalPrediction>> getEtas({bool persist = false}) => _getList(
    '/api/predictions/eta',
    ArrivalPrediction.fromJson,
    queryParameters: {'persist': persist},
  );

  Future<List<Map<String, dynamic>>> getRouteStopEtas(int busId) => _getMapList(
    '/api/predictions/route-stops',
    queryParameters: {'bus_id': busId},
  );

  Future<List<TransitNotification>> getNotifications({int limit = 30}) =>
      _getList(
        '/api/notifications',
        TransitNotification.fromJson,
        queryParameters: {'limit': limit},
      );

  Future<void> markNotificationRead(int id) async {
    try {
      await _dio.post<void>('/api/notifications/$id/read');
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<Map<String, dynamic>> getAdminDashboard() =>
      _getObject('/api/admin/dashboard');

  Future<List<AdminUser>> getAdminUsers() =>
      _getList('/api/admin/users', AdminUser.fromJson);

  Future<AdminUser> createAdminUser({
    required String username,
    required String email,
    required String fullName,
    required String password,
    required String role,
  }) async {
    final result = await _postObject('/api/admin/users', {
      'username': username,
      'email': email,
      'full_name': fullName,
      'password': password,
      'role_name': role,
    });
    return AdminUser.fromJson(result);
  }

  Future<AdminUser> updateAdminUser(
    int userId, {
    String? fullName,
    String? email,
    String? role,
    bool? isActive,
  }) async {
    final body = <String, dynamic>{};
    if (fullName != null) body['full_name'] = fullName;
    if (email != null) body['email'] = email;
    if (role != null) body['role_name'] = role;
    if (isActive != null) body['is_active'] = isActive;
    final result = await _putObject('/api/admin/users/$userId', body);
    return AdminUser.fromJson(result);
  }

  Future<List<Map<String, dynamic>>> getAdminRoles() =>
      _getMapList('/api/admin/roles');

  Future<List<Map<String, dynamic>>> getAdminActivity() =>
      _getMapList('/api/admin/activity');

  Future<Map<String, dynamic>> getOperatorReport() =>
      _getObject('/api/reports/operator');

  Future<Map<String, dynamic>> getAdminConfig() =>
      _getObject('/api/admin/config');

  Future<Map<String, dynamic>> updateAdminConfig(
    Map<String, dynamic> updates,
  ) => _putObject('/api/admin/config', updates);

  Future<Map<String, dynamic>> getEvaluationMetrics() =>
      _getObject('/api/evaluation/metrics');

  Future<Map<String, dynamic>> runEvaluation() =>
      _postObject('/api/evaluation/run', const {});

  Future<Map<String, dynamic>> controlSimulator({
    required String action,
    int? busId,
    String? trafficCondition,
    String? weather,
  }) {
    final parameters = <String, dynamic>{'action': action};
    if (busId != null) parameters['bus_id'] = busId;
    if (trafficCondition != null) {
      parameters['traffic_condition'] = trafficCondition;
    }
    if (weather != null) parameters['weather'] = weather;
    return _postObject('/api/simulator/control', parameters);
  }

  Future<Map<String, dynamic>> _getObject(String path) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(path);
      final data = response.data;
      if (data == null) {
        throw const ApiException('The server returned an empty response.');
      }
      return data;
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<Map<String, dynamic>> _postObject(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: body);
      final data = response.data;
      if (data == null) {
        throw const ApiException('The server returned an empty response.');
      }
      return data;
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<Map<String, dynamic>> _putObject(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(path, data: body);
      final data = response.data;
      if (data == null) {
        throw const ApiException('The server returned an empty response.');
      }
      return data;
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<List<Map<String, dynamic>>> _getMapList(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.get<List<dynamic>>(
        path,
        queryParameters: queryParameters,
      );
      final data = response.data;
      if (data == null) {
        throw const ApiException('The server returned an empty response.');
      }
      return data
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<List<T>> _getList<T>(
    String path,
    T Function(Map<String, dynamic>) fromJson, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.get<List<dynamic>>(
        path,
        queryParameters: queryParameters,
      );
      final data = response.data;
      if (data == null) {
        throw const ApiException('The server returned an empty response.');
      }
      return data
          .map((item) => fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  ApiException _toApiException(DioException error) {
    final responseData = error.response?.data;
    if (responseData is Map && responseData['detail'] != null) {
      final detail = responseData['detail'];
      if (detail is String) return ApiException(detail);
      if (detail is List) {
        return ApiException(
          detail
              .map((item) => item is Map ? item['msg'] ?? item : item)
              .join('; '),
        );
      }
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
