import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pg_connect/core/api/api_client.dart';
import 'package:pg_connect/core/auth/token_storage.dart';
import 'package:pg_connect/features/admin/admin_mfa_gate.dart';

void main() {
  testWidgets('enrolls and stores the administrator session', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(TokenStorage());
    final calls = <String>[];
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      calls.add(request.path);
      final Object data = switch (request.path) {
        '/admin-mfa/status' => {'verified': false, 'enrolled': false, 'pending': false},
        '/admin-mfa/enrollment' => {'secret': 'JBSWY3DPEHPK3PXP'},
        '/admin-mfa/enrollment/confirm' => {'adminSession': 'x' * 43},
        '/admin/operations' => <String, dynamic>{},
        _ => throw StateError('Unexpected request'),
      };
      handler.resolve(Response(requestOptions: request, statusCode: 200, data: data));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: AdminMfaGate())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set up authenticator'));
    await tester.pumpAndSettle();
    expect(calls, ['/admin-mfa/status']);
    await tester.enterText(find.byType(TextField), 'a' * 64);
    await tester.tap(find.text('Set up authenticator'));
    await tester.pumpAndSettle();
    expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(find.text('Admin workspace'), findsOneWidget);
    expect(await TokenStorage().readAdminSession(), 'x' * 43);
    expect(calls, contains('/admin-mfa/enrollment/confirm'));
  });

  testWidgets('resumes pending enrollment without requiring a second setup code', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(TokenStorage());
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      handler.resolve(Response(requestOptions: request, statusCode: 200,
        data: {'verified': false, 'enrolled': false, 'pending': true}));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: AdminMfaGate())));
    await tester.pumpAndSettle();
    expect(find.text('Authenticator code'), findsOneWidget);
    expect(find.text('Setup code'), findsNothing);
    expect(find.textContaining('reset your setup'), findsOneWidget);
  });

  testWidgets('existing admin verification uses the admin session', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'pg_connect_access_token': 'token',
      'pg_connect_owner_session': 'owner',
    });
    final api = ApiClient(TokenStorage());
    final paths = <String>[];
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      paths.add(request.path);
      final data = switch (request.path) {
        '/admin-mfa/status' => {'verified': false, 'enrolled': true, 'pending': false},
        '/admin-mfa/verify' => {'adminSession': 'z' * 43},
        _ => <String, dynamic>{},
      };
      handler.resolve(Response(requestOptions: request, statusCode: 200, data: data));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: AdminMfaGate())));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(paths, contains('/admin-mfa/verify'));
    expect(await TokenStorage().readAdminSession(), 'z' * 43);
    expect(await TokenStorage().readOwnerSession(), 'owner');
  });
}
