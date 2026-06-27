// Verifies the custom event editor renders the Google-parity fields in
// create mode. Providers are only read in action handlers (save/delete), so the
// screen builds without Firebase/Google initialisation.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sophie/features/calendar/presentation/event_editor_screen.dart';

void main() {
  testWidgets('Event editor shows the core Google Calendar fields',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: EventEditorScreen(initialDay: DateTime(2026, 6, 14)),
        ),
      ),
    );

    expect(find.text('New event'), findsOneWidget);
    expect(find.text('Add title'), findsOneWidget);
    expect(find.text('All-day'), findsOneWidget);
    expect(find.text('Starts'), findsOneWidget);
    expect(find.text('Ends'), findsOneWidget);
    expect(find.text('Does not repeat'), findsOneWidget); // recurrence
    expect(find.text('Add location'), findsOneWidget);
    expect(find.text('Add guests (email)'), findsOneWidget);
    expect(find.text('30 minutes before'), findsOneWidget); // notification
    expect(find.text('Add description'), findsOneWidget);
  });
}
