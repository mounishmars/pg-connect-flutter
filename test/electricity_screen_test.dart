import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pg_connect/core/api/api_client.dart';
import 'package:pg_connect/core/auth/token_storage.dart';
import 'package:pg_connect/features/electricity/electricity_screens.dart';

void main() {
  testWidgets('a resident can accept a co-worker invitation', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'pg_connect_access_token': 'token'});
    final api = ApiClient(TokenStorage());
    String? accepted;
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      accepted = request.path;
      handler.resolve(Response(requestOptions: request, statusCode: 200));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [
      apiClientProvider.overrideWithValue(api),
      electricityInvitationsProvider.overrideWith((ref) async => [
        {'id': 'invite', 'propertyName': 'Green PG', 'city': 'Chennai', 'status': 'PENDING'},
      ]),
      electricityPropertiesProvider.overrideWith((ref) async => []),
      myElectricityBillsProvider.overrideWith((ref) async => []),
    ], child: const MaterialApp(home: ElectricityHome())));
    await tester.pumpAndSettle();
    expect(find.text('Green PG · Chennai'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(accepted, '/electricity/invitations/invite/accept');
  });

  testWidgets('owner previews a correction and publishes custom shares', (tester) async {
    await tester.binding.setSurfaceSize(const Size(500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({'pg_connect_access_token': 'token'});
    final api = ApiClient(TokenStorage());
    Map<String, dynamic>? submitted;
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      if (request.path == '/electricity/bills/preview') {
        handler.resolve(Response(requestOptions: request, statusCode: 200,
          data: {'totalAmount': 100, 'suggestedShares': {'resident': 100}}));
      } else if (request.path == '/electricity/bills/bill' && request.method == 'PUT') {
        submitted = Map<String, dynamic>.from(request.data as Map);
        handler.resolve(Response(requestOptions: request, statusCode: 200, data: {}));
      } else {
        handler.reject(DioException(requestOptions: request));
      }
    }));
    final existing = <String, dynamic>{
      'id': 'bill', 'version': 1, 'mode': 'MANUAL', 'totalAmount': 100,
      'billingMonth': '2026-02-01', 'dueDate': '2026-03-05',
      'occupancies': [
        {'bookingId': 'booking', 'residentId': 'resident', 'from': '2026-02-01', 'through': '2026-02-28'},
      ],
      'shares': [
        {'residentId': 'resident', 'name': 'Resident', 'amount': 100, 'status': 'UNPAID'},
      ],
    };
    await tester.pumpWidget(ProviderScope(overrides: [
      apiClientProvider.overrideWithValue(api),
      electricityResidentsProvider.overrideWith((ref, room) async => [
        {'id': 'booking', 'residentId': 'resident', 'name': 'Resident', 'bedLabel': 'A', 'status': 'APPROVED'},
      ]),
    ], child: MaterialApp(home: ElectricityBillForm(
      propertyId: 'property', room: const {'id': 'room', 'name': '101'}, existing: existing))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Calculate suggested shares'));
    await tester.tap(find.text('Calculate suggested shares'));
    await tester.pumpAndSettle();
    expect(find.text('Room total: INR 100.00'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Save correction'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save correction'));
    await tester.pumpAndSettle();
    expect(submitted, isNull);
    expect(find.text('Confirm that the resident list and actual dates are complete.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('I included every actual resident and confirmed their occupancy dates.'), 200,
      scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('I included every actual resident and confirmed their occupancy dates.'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Save correction'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save correction'));
    await tester.pumpAndSettle();
    expect(submitted?['version'], 1);
    expect(submitted?['shares'], {'resident': '100.00'});
    expect(submitted?['rosterConfirmed'], true);
  });
}
