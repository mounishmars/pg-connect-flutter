import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pg_connect/core/api/api_client.dart';
import 'package:pg_connect/core/auth/token_storage.dart';
import 'package:pg_connect/features/owner/owner_mfa_gate.dart';

void main() {
  testWidgets('owner sets up an authenticator and stores the session', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'pg_connect_access_token': 'token'});
    final api = ApiClient(TokenStorage());
    final calls = <String>[];
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      calls.add(request.path);
      final Object data = switch (request.path) {
        '/owner-mfa/status' => {'verified': false, 'enrolled': false, 'pending': false},
        '/owner-mfa/enrollment' => {'secret': 'A' * 32},
        '/owner-mfa/enrollment/confirm' => {'ownerSession': 'x' * 43},
        _ => <String, dynamic>{},
      };
      handler.resolve(Response(requestOptions: request, statusCode: 200, data: data));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: OwnerMfaGate())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set up authenticator'));
    await tester.pumpAndSettle();
    expect(find.text('A' * 32), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(await TokenStorage().readOwnerSession(), 'x' * 43);
    expect(calls, contains('/owner-mfa/enrollment/confirm'));
  });

  testWidgets('pending setup can be resumed or recovered', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(TokenStorage());
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      handler.resolve(Response(requestOptions: request, statusCode: 200,
        data: {'verified': false, 'enrolled': false, 'pending': true}));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: OwnerMfaGate())));
    await tester.pumpAndSettle();
    expect(find.text('Authenticator code'), findsOneWidget);
    expect(find.textContaining('contact an administrator'), findsOneWidget);
  });

  testWidgets('existing owner rejects an invalid session and can retry', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'pg_connect_access_token': 'token',
      'pg_connect_admin_session': 'admin',
    });
    final api = ApiClient(TokenStorage());
    var attempts = 0;
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      final data = switch (request.path) {
        '/owner-mfa/status' => {'verified': false, 'enrolled': true, 'pending': false},
        '/owner-mfa/verify' => {'ownerSession': ++attempts == 1 ? 'invalid' : 'y' * 43},
        _ => <String, dynamic>{},
      };
      handler.resolve(Response(requestOptions: request, statusCode: 200, data: data));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: OwnerMfaGate())));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(find.text('Invalid owner session.'), findsOneWidget);
    expect(await TokenStorage().readOwnerSession(), isNull);
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(await TokenStorage().readOwnerSession(), 'y' * 43);
    expect(await TokenStorage().readAdminSession(), 'admin');
    expect(attempts, 2);
  });
}
