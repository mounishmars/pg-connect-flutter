import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pg_connect/app/admin_app.dart';
import 'package:pg_connect/core/api/api_client.dart';
import 'package:pg_connect/core/auth/auth_controller.dart';
import 'package:pg_connect/core/auth/token_storage.dart';
import 'package:pg_connect/features/admin/owner_mfa_recovery_screen.dart';
import 'package:pg_connect/features/customer/customer_shell.dart';

class TestAuth extends AuthController {
  TestAuth(AuthState initial) : super(TokenStorage(), ApiClient(TokenStorage())) {
    state = initial;
  }
  @override
  Future<void> restore() async {}
}

void main() {
  testWidgets('customer profile hides admin and owner options', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    Future<void> render(bool allowed) async {
      await tester.pumpWidget(ProviderScope(
        key: ValueKey(allowed),
        overrides: [authControllerProvider.overrideWith((ref) => TestAuth(AuthState(
          isAuthenticated: true, isAdmin: true, canApplyForOwner: allowed, displayName: 'Test',
          ownerVerificationStatus: 'REQUIRED')))],
        child: const MaterialApp(home: AccountScreen()),
      ));
      await tester.pumpAndSettle();
    }
    await render(false);
    expect(find.text('Admin workspace'), findsNothing);
    expect(find.text('Apply for owner access'), findsNothing);
    expect(find.text('Owner verification: REQUIRED'), findsNothing);
    await render(true);
    expect(find.text('Admin workspace'), findsNothing);
    expect(find.text('Apply for owner access'), findsNothing);
    expect(find.text('Owner verification: REQUIRED'), findsNothing);
  });

  testWidgets('separate admin app denies customers', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(ProviderScope(
      overrides: [authControllerProvider.overrideWith((ref) => TestAuth(
        const AuthState(isAuthenticated: true, displayName: 'Customer')))],
      child: const AdminApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('This account does not have administrator access.'), findsOneWidget);
    expect(find.text('Admin workspace'), findsNothing);
  });

  testWidgets('admin must confirm identity before resetting an owner authenticator', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(TokenStorage());
    Map<String, dynamic>? change;
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      if (request.path == '/admin/owner-mfa/lookup') {
        handler.resolve(Response(requestOptions: request, statusCode: 200,
          data: {'id': 'user-id', 'fullName': 'Owner', 'isOwner': true}));
      } else if (request.path == '/admin/owner-mfa/user-id/reset') {
        change = request.data as Map<String, dynamic>;
        handler.resolve(Response(requestOptions: request, statusCode: 200));
      } else {
        handler.reject(DioException(requestOptions: request));
      }
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: OwnerMfaRecoveryScreen())));
    await tester.enterText(find.byType(TextField), '+919000000001');
    await tester.tap(find.text('Find account'));
    await tester.pumpAndSettle();
    expect(find.text('Owner'), findsOneWidget);
    await tester.tap(find.text('Reset authenticator'));
    await tester.pumpAndSettle();
    expect(change, isNull);
    await tester.tap(find.text('Identity verified; reset'));
    await tester.pumpAndSettle();
    expect(change, {'identityVerified': true});
    expect(find.text('Authenticator reset. The owner can set it up again.'), findsOneWidget);
  });
}
