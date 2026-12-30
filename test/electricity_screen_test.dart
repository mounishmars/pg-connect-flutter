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

  testWidgets('owner invites and revokes a co-worker, including request errors', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(TokenStorage());
    final requests = <RequestOptions>[];
    var invitations = 0;
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      requests.add(request);
      if (request.path == '/electricity/properties/property/invitations' && ++invitations == 1) {
        handler.reject(DioException(requestOptions: request,
          response: Response(requestOptions: request, statusCode: 400, data: {'detail': 'User not found.'}),
          type: DioExceptionType.badResponse));
      } else {
        handler.resolve(Response(requestOptions: request, statusCode: 200));
      }
    }));
    await tester.pumpWidget(ProviderScope(overrides: [
      apiClientProvider.overrideWithValue(api),
      electricityRoomsProvider.overrideWith((ref, property) async => []),
      electricityBillsProvider.overrideWith((ref, property) async => []),
      electricityStaffProvider.overrideWith((ref, property) async => [
        {'id': 'staff', 'name': 'Alex', 'phone': '+910000000000', 'status': 'ACCEPTED'},
      ]),
    ], child: const MaterialApp(home: ElectricityPropertyScreen(
      property: {'id': 'property', 'name': 'Test PG', 'isOwner': true}))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invite'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' +910000000000 ');
    await tester.tap(find.text('Invite').last);
    await tester.pumpAndSettle();
    expect(find.text('User not found.'), findsOneWidget);
    expect(requests.last.data, {'phone': '+910000000000'});
    await tester.tap(find.text('Invite').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '+910000000000');
    await tester.tap(find.text('Invite').last);
    await tester.pumpAndSettle();
    expect(invitations, 2);
    await tester.tap(find.text('Revoke'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(requests.where((request) => request.path.endsWith('/revoke')), isEmpty);
    await tester.tap(find.text('Revoke'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoke').last);
    await tester.pumpAndSettle();
    expect(requests.last.path, '/electricity/properties/property/invitations/staff/revoke');
  });

  testWidgets('creates a metered bill with confirmed occupancy and retries publication', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({'pg_connect_access_token': 'token'});
    final api = ApiClient(TokenStorage());
    final previews = <Map<String, dynamic>>[];
    final publications = <Map<String, dynamic>>[];
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      if (request.path == '/electricity/bills/preview') {
        previews.add(Map<String, dynamic>.from(request.data as Map));
        handler.resolve(Response(requestOptions: request, statusCode: 200,
          data: {'totalAmount': 100, 'suggestedShares': {'resident': 100}}));
      } else if (request.path == '/electricity/bills') {
        publications.add(Map<String, dynamic>.from(request.data as Map));
        if (publications.length == 1) {
          handler.reject(DioException(requestOptions: request,
            response: Response(requestOptions: request, statusCode: 503, data: {'detail': 'Unavailable.'}),
            type: DioExceptionType.badResponse));
        } else {
          handler.resolve(Response(requestOptions: request, statusCode: 200, data: <String, dynamic>{}));
        }
      } else {
        handler.reject(DioException(requestOptions: request));
      }
    }));
    await tester.pumpWidget(ProviderScope(overrides: [
      apiClientProvider.overrideWithValue(api),
      electricityResidentsProvider.overrideWith((ref, room) async => [
        {'id': 'booking', 'residentId': 'resident', 'name': 'Resident', 'bedLabel': 'A', 'status': 'APPROVED'},
      ]),
    ], child: MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () => Navigator.push<bool>(context, MaterialPageRoute<bool>(
        builder: (_) => const ElectricityBillForm(propertyId: 'property', room: {'id': 'room', 'name': '101'}))),
        child: const Text('Open bill')),
    )))));
    await tester.tap(find.text('Open bill'));
    await tester.pumpAndSettle();

    Future<void> tapVisible(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tapVisible(find.text('Select billing month'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tapVisible(find.text('Select due date'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tapVisible(find.text('Enter total'));
    await tester.tap(find.text('Meter readings and rate').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Previous reading'), '-1');
    await tester.enterText(find.widgetWithText(TextFormField, 'Current reading'), '120');
    await tester.enterText(find.widgetWithText(TextFormField, 'Rate per unit (INR)'), '5');
    await tapVisible(find.text('Calculate suggested shares'));
    expect(find.text('Enter a number with up to 3 decimal places.'), findsOneWidget);
    expect(previews, isEmpty);
    await tester.enterText(find.widgetWithText(TextFormField, 'Previous reading'), '100');
    await tapVisible(find.text('Resident · Bed A'));
    await tapVisible(find.text('From: select'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tapVisible(find.text('Through: select'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tapVisible(find.text('Calculate suggested shares'));
    expect(previews.single['mode'], 'METER');
    expect(previews.single['previousReading'], '100');
    expect(previews.single['currentReading'], '120');
    expect(previews.single['unitRate'], '5');
    final occupancy = Map<String, dynamic>.from((previews.single['occupancies'] as List).single as Map);
    expect(occupancy['bookingId'], 'booking');
    expect(occupancy['from'], occupancy['through']);
    expect(occupancy['from'], startsWith((previews.single['billingMonth'] as String).substring(0, 7)));
    expect(previews.single['dueDate'], occupancy['from']);
    expect(find.text('Room total: INR 100.00'), findsOneWidget);
    await tapVisible(find.text('I included every actual resident and confirmed their occupancy dates.'));
    await tapVisible(find.text('Publish bill'));
    expect(find.text('Unavailable. Check the bill list before retrying.'), findsOneWidget);
    expect(publications.single['rosterConfirmed'], true);
    expect(publications.single['shares'], {'resident': '100.00'});
    await tapVisible(find.text('Publish bill'));
    expect(publications.length, 2);
    expect(find.text('Open bill'), findsOneWidget);
  });
}
