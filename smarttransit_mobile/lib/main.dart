import 'package:flutter/material.dart';

import 'services/api_client.dart';

void main() {
  runApp(SmartTransitApp(api: ApiClient()));
}

class SmartTransitApp extends StatelessWidget {
  const SmartTransitApp({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartTransit',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF087E75),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF5F7F6),
      ),
      home: SessionGate(api: api),
    );
  }
}

class SessionGate extends StatefulWidget {
  const SessionGate({super.key, required this.api});

  final ApiClient api;

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  late Future<UserProfile?> _session;

  @override
  void initState() {
    super.initState();
    _session = widget.api.restoreSession();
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
    return FutureBuilder<UserProfile?>(
      future: _session,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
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
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        setState(() {
                          _session = widget.api.restoreSession();
                        });
                      },
                      child: const Text('Try again'),
                    ),
                    TextButton(
                      onPressed: _onSignedOut,
                      child: const Text('Sign in with another account'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final user = snapshot.data;
        if (user == null) {
          return LoginScreen(api: widget.api, onAuthenticated: _onAuthenticated);
        }
        return TransitHome(
          api: widget.api,
          user: user,
          onSignedOut: _onSignedOut,
        );
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  final ApiClient api;
  final ValueChanged<UserProfile> onAuthenticated;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailController = TextEditingController();
  final _fullNameController = TextEditingController();
  bool _isRegistering = false;
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _emailController.dispose();
    _fullNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final user = _isRegistering
          ? await widget.api.register(
              username: _usernameController.text.trim(),
              email: _emailController.text.trim(),
              fullName: _fullNameController.text.trim(),
              password: _passwordController.text,
            )
          : await widget.api.login(
              username: _usernameController.text.trim(),
              password: _passwordController.text,
            );
      if (mounted) widget.onAuthenticated(user);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.directions_bus_filled_rounded,
                      size: 64,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'SmartTransit',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Plan your trip. Know when your bus arrives.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 28),
                    if (_isRegistering) ...[
                      TextFormField(
                        controller: _fullNameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) => (value == null || value.trim().length < 2)
                            ? 'Enter your full name'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            (value == null || !value.contains('@'))
                                ? 'Enter a valid email'
                                : null,
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextFormField(
                      controller: _usernameController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        prefixIcon: Icon(Icons.account_circle_outlined),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                              ? 'Enter your username'
                              : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: true,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock_outline),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) => (value == null || value.length < 6)
                          ? 'Password must be at least 6 characters'
                          : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _isLoading ? null : _submit,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_isRegistering ? 'Create account' : 'Sign in'),
                      ),
                    ),
                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () => setState(() {
                                _isRegistering = !_isRegistering;
                                _error = null;
                              }),
                      child: Text(
                        _isRegistering
                            ? 'Already have an account? Sign in'
                            : 'New here? Create a passenger account',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TransitHome extends StatefulWidget {
  const TransitHome({
    super.key,
    required this.api,
    required this.user,
    required this.onSignedOut,
  });

  final ApiClient api;
  final UserProfile user;
  final VoidCallback onSignedOut;

  @override
  State<TransitHome> createState() => _TransitHomeState();
}

class _TransitHomeState extends State<TransitHome> {
  int _selectedIndex = 0;
  late Future<List<dynamic>> _data;

  static const _titles = ['Routes', 'Buses', 'Arrivals'];
  static const _icons = [
    Icons.alt_route_rounded,
    Icons.directions_bus_filled_outlined,
    Icons.schedule_rounded,
  ];

  @override
  void initState() {
    super.initState();
    _data = _loadData(0);
  }

  Future<List<dynamic>> _loadData(int index) {
    switch (index) {
      case 0:
        return widget.api.getRoutes();
      case 1:
        return widget.api.getBuses();
      default:
        return widget.api.getEtas();
    }
  }

  void _selectTab(int index) {
    setState(() {
      _selectedIndex = index;
      _data = _loadData(index);
    });
  }

  Future<void> _refresh() async {
    final nextData = _loadData(_selectedIndex);
    setState(() => _data = nextData);
    await nextData;
  }

  Widget _buildItem(Map<String, dynamic> item) {
    switch (_selectedIndex) {
      case 0:
        final route = TransitRoute.fromJson(item);
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: _colorFromHex(route.colorHex),
              child: Text(
                route.routeCode,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(route.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${route.origin}  →  ${route.destination}\n'
                '${route.stops.length} stops · ${route.distanceKm.toStringAsFixed(1)} km'),
            isThreeLine: true,
            trailing: const Icon(Icons.chevron_right),
          ),
        );
      case 1:
        final bus = TransitBus.fromJson(item);
        return Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.directions_bus)),
            title: Text(bus.busNumber, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${bus.routeCode ?? 'No route'} · ${bus.status}'
                '${bus.currentLat == null || bus.currentLon == null ? '' : '\n'
                    '${bus.currentLat!.toStringAsFixed(4)}, ${bus.currentLon!.toStringAsFixed(4)}'}'),
            isThreeLine: bus.currentLat != null && bus.currentLon != null,
            trailing: Icon(
              bus.status == 'active' ? Icons.circle : Icons.circle_outlined,
              size: 13,
              color: bus.status == 'active' ? Colors.green : Colors.orange,
            ),
          ),
        );
      default:
        final eta = ArrivalPrediction.fromJson(item);
        return Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.schedule)),
            title: Text('${eta.busNumber} · ${eta.stopName}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${eta.routeCode} · ${eta.delayCategory} · '
                '${(eta.confidenceScore * 100).round()}% confidence'),
            trailing: Text(
              eta.remainingSeconds < 60
                  ? 'Now'
                  : '${(eta.remainingSeconds / 60).ceil()} min',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ),
        );
    }
  }

  Color _colorFromHex(String value) {
    final hex = value.replaceFirst('#', '');
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? Theme.of(context).colorScheme.primary : Color(0xFF000000 | parsed);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_selectedIndex]),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Account',
            icon: const Icon(Icons.account_circle_outlined),
            onSelected: (value) async {
              if (value == 'logout') {
                await widget.api.logout();
                if (mounted) widget.onSignedOut();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                enabled: false,
                child: Text('${widget.user.fullName}\n${widget.user.role}'),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: Text('Sign out'),
              ),
            ],
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErrorPanel(
              message: '${snapshot.error}',
              onRetry: () => setState(() => _data = _loadData(_selectedIndex)),
            );
          }
          final items = snapshot.data ?? const [];
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 160),
                  Icon(_icons[_selectedIndex], size: 48, color: Colors.grey),
                  const SizedBox(height: 12),
                  Center(child: Text('No ${_titles[_selectedIndex].toLowerCase()} found')),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) => _buildItem(
                Map<String, dynamic>.from(items[index] as Map),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        destinations: [
          for (var index = 0; index < _titles.length; index++)
            NavigationDestination(
              icon: Icon(_icons[index]),
              label: _titles[index],
            ),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
