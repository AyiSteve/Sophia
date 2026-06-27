// Smoke test: the sign-in screen renders its Google button when signed out.
//
// This avoids initialising Firebase by exercising SignInScreen directly inside
// a ProviderScope rather than booting the whole app.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sophie/features/auth/presentation/sign_in_screen.dart';

void main() {
  testWidgets('SignInScreen shows the Google sign-in button',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SignInScreen()),
      ),
    );

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Sophie'), findsOneWidget);
  });
}
