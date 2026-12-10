import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smarttransit_mobile/main.dart';
import 'package:smarttransit_mobile/services/api_client.dart';

void main() {
  testWidgets('shows sign-in and passenger registration form', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          api: ApiClient(),
          onAuthenticated: (_) {},
        ),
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
}
