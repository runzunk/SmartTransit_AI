import 'package:flutter/material.dart';

import '../core/network/api_client.dart';
import '../core/network/models.dart';
import '../features/admin/presentation/admin_home.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/operator/presentation/operator_home.dart';
import '../features/passenger/presentation/passenger_home.dart';

class SmartTransitApp extends StatefulWidget {
  const SmartTransitApp({super.key});

  @override
  State<SmartTransitApp> createState() => _SmartTransitAppState();
}

class _SmartTransitAppState extends State<SmartTransitApp> {
  final ApiClient _api = ApiClient();
  late Future<UserProfile?> _session;

  @override
  void initState() {
    super.initState();
    _session = _api.restoreSession();
  }

  void _onAuthenticated(UserProfile user) {
    setState(() {
      _session = Future.value(user);
    });
  }

  void _onSignedOut() {
    setState(() {
      _session = Future.value(null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartTransit',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF087E75),
          surface: const Color(0xFFF7F9F8),
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7F6),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          surfaceTintColor: Colors.transparent,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE6ECE9)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE0E7E4)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE0E7E4)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF087E75), width: 1.5),
          ),
        ),
      ),
      home: FutureBuilder<UserProfile?>(
        future: _session,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return _SessionError(
              message: '${snapshot.error}',
              onRetry: () => setState(() {
                _session = _api.restoreSession();
              }),
              onSignIn: _onSignedOut,
            );
          }
          final user = snapshot.data;
          if (user == null) {
            return LoginScreen(api: _api, onAuthenticated: _onAuthenticated);
          }
          final role = user.role.toLowerCase();
          if (role == 'admin') {
            return AdminHome(user: user, api: _api, onSignedOut: _onSignedOut);
          }
          if (role == 'operator') {
            return OperatorHome(
              user: user,
              api: _api,
              onSignedOut: _onSignedOut,
            );
          }
          return PassengerHome(
            user: user,
            api: _api,
            onSignedOut: _onSignedOut,
          );
        },
      ),
    );
  }
}

class _SessionError extends StatelessWidget {
  const _SessionError({
    required this.message,
    required this.onRetry,
    required this.onSignIn,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: 12),
            const Text('Could not connect to SmartTransit.'),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
            TextButton(
              onPressed: onSignIn,
              child: const Text('Sign in with another account'),
            ),
          ],
        ),
      ),
    ),
  );
}
