import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pg_connect/core/api/api_client.dart';
import 'package:pg_connect/core/auth/auth_controller.dart';
import 'package:pg_connect/core/auth/token_storage.dart';
import 'package:pg_connect/features/owner/owner_entry.dart';

class TestOwnerAuth extends AuthController {
  TestOwnerAuth(AuthState initial) : super(TokenStorage(), ApiClient(TokenStorage())) {
    state = initial;
  }
  @override
  Future<void> restore() async {}
}

void main() {
  testWidgets('application screens reflect review and rejection status', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    Future<void> render(String? status) async {
      await tester.pumpWidget(ProviderScope(key: ValueKey(status),
        overrides: [authControllerProvider.overrideWith((ref) => TestOwnerAuth(
          AuthState(isAuthenticated: true, displayName: 'Owner', ownerApplicationStatus: status)))],
        child: const MaterialApp(home: OwnerEntry())));
      await tester.pumpAndSettle();
    }

    await render(null);
    expect(find.text('Start application'), findsOneWidget);
    await render('PENDING');
    expect(find.text('Application under review'), findsOneWidget);
    expect(find.text('Start application'), findsNothing);
    await render('REJECTED');
    expect(find.textContaining('24 hours after rejection'), findsOneWidget);
    expect(find.text('Submit another application'), findsOneWidget);
  });
}
