import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplove/app.dart';
import 'package:maplove/config/supabase_config.dart';

void main() {
  setUp(() => SupabaseConfig.forceUiOnlyForTesting = true);
  tearDown(() => SupabaseConfig.forceUiOnlyForTesting = false);

  testWidgets('Users switches to the isolated read-only test chats tab', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AdminUsersScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.tap(find.text('Test account chats'));
    await tester.pumpAndSettle();
    expect(find.text('4b24a37a-2fb0-44aa-a8e8-1a07eb176139'), findsOneWidget);
    expect(find.text('No conversations yet.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Users'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('No conversations yet.'), findsNothing);
  });
}
