import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/models.dart';
import 'live_bus_tracking_screen.dart';

class PassengerHome extends StatefulWidget {
  const PassengerHome({
    super.key,
    required this.user,
    required this.api,
    required this.onSignedOut,
  });
  final UserProfile user;
  final ApiClient api;
  final VoidCallback onSignedOut;
  @override
  State<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends State<PassengerHome> {
  @override
  Widget build(BuildContext context) => LiveBusTrackingScreen(
    api: widget.api,
    user: widget.user,
    onSignedOut: () async {
      await widget.api.logout();
      if (mounted) widget.onSignedOut();
    },
  );
}
