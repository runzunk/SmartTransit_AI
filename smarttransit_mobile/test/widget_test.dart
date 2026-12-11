import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smarttransit_mobile/core/network/api_client.dart';
import 'package:smarttransit_mobile/core/network/models.dart';
import 'package:smarttransit_mobile/features/auth/presentation/login_screen.dart';
import 'package:smarttransit_mobile/features/passenger/presentation/live_bus_tracking_screen.dart';

void main() {
  testWidgets('shows sign-in and passenger registration form', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(api: ApiClient(), onAuthenticated: (_) {}),
      ),
    );

    expect(find.text('SmartTransit'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);

    await tester.tap(find.text('New here? Create a passenger account'));
    await tester.pumpAndSettle();

    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
  });

  testWidgets('shows the four backend-backed passenger tracking tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LiveBusTrackingScreen(
          api: _FakeApiClient(),
          user: const UserProfile(
            username: 'rider',
            fullName: 'Test Rider',
            role: 'passenger',
          ),
          onSignedOut: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Live Bus ETA & Tracking'), findsOneWidget);
    expect(find.text('Live ETA'), findsOneWidget);
    expect(find.text('Map & Stops'), findsOneWidget);
    expect(find.text('Schedules'), findsOneWidget);
    expect(find.text('Alerts'), findsOneWidget);

    await tester.tap(find.text('Schedules'));
    await tester.pumpAndSettle();
    expect(find.text('Planned trip timetables'), findsOneWidget);
  });

  testWidgets(
    'retrying a failed ETA request refreshes without setState errors',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LiveEtaTab(api: _RetryApiClient())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Simulated network failure'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('No buses match your filters.'), findsOneWidget);
    },
  );

  testWidgets('live ETA automatically reloads predictions', (tester) async {
    final api = _CountingApiClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LiveEtaTab(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.etaRequests, 1);

    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();

    expect(api.etaRequests, 2);
  });
}

class _FakeApiClient extends ApiClient {
  _FakeApiClient() : super(baseUrl: 'http://127.0.0.1:8000');

  @override
  Future<List<ArrivalPrediction>> getEtas({bool persist = false}) async =>
      const [];

  @override
  Future<List<TransitRoute>> getRoutes({String? query}) async => const [];

  @override
  Future<List<TransitBus>> getBuses({String? query, int? routeId}) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getSchedules({int? routeId}) async =>
      const [];

  @override
  Future<List<TransitNotification>> getNotifications({int limit = 30}) async =>
      const [];
}

class _RetryApiClient extends _FakeApiClient {
  int _etaRequests = 0;

  @override
  Future<List<ArrivalPrediction>> getEtas({bool persist = false}) async {
    _etaRequests++;
    if (_etaRequests == 1) {
      throw const ApiException('Simulated network failure');
    }
    return const [];
  }
}

class _CountingApiClient extends _FakeApiClient {
  int etaRequests = 0;

  @override
  Future<List<ArrivalPrediction>> getEtas({bool persist = false}) async {
    etaRequests++;
    return const [];
  }
}
