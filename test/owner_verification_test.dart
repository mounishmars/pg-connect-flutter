import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';
import 'package:pg_connect/core/api/api_client.dart';
import 'package:pg_connect/core/auth/token_storage.dart';
import 'package:pg_connect/features/owner/owner_verification_screens.dart';
import 'package:pg_connect/features/operations/operations_screens.dart';

final class TestFile extends PlatformFile {
  TestFile(this.name, this.contents, {this.knownLength = true});
  @override
  final String name;
  final Uint8List contents;
  final bool knownLength;
  @override
  Uri get uri => Uri.parse('file:///test/$name');
  @override
  XFile get xFile => XFile.fromData(contents, name: name);
  @override
  int? lengthSync() => knownLength ? contents.length : null;
  @override
  Future<int?> length() async => lengthSync();
  @override
  Future<Uint8List> readAsBytes() async => contents;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(contents);
}

class TestPicker {
  int picks = 0;
  Future<PlatformFile?> pickFile() async {
    picks++;
    return TestFile('test$picks.png', Uint8List.fromList([1, 2, 3]));
  }
}

void main() {
  testWidgets('rejects an oversized document when its size is unknown', (tester) async {
    final file = TestFile('large.png', Uint8List(5 * 1024 * 1024 + 1), knownLength: false);
    var called = false;
    await tester.pumpWidget(ProviderScope(overrides: [
      ownerDocumentPickerProvider.overrideWithValue(() async { called = true; return file; }),
    ], child: const MaterialApp(home: OwnerVerificationForm(displayName: 'Owner'))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Choose business document'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose business document'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(called, isTrue);
    expect(find.text('Choose a file up to 5 MB.'), findsOneWidget);
    expect(find.text('Choose business document'), findsOneWidget);
  });

  testWidgets('application requires both documents and sends selected files', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({
      'pg_connect_access_token': 'token',
    });
    final api = ApiClient(TokenStorage());
    FormData? staged;
    FormData? submitted;
    final paths = <String>[];
    api.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          paths.add(request.path);
          if (request.path == '/owner-applications/business-document') {
            staged = request.data as FormData;
            handler.resolve(Response(requestOptions: request, statusCode: 200, data: {'id': 'draft'}));
          } else if (request.path == '/owner-applications') {
            submitted = request.data as FormData;
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {'id': 'app'},
              ),
            );
          } else if (request.path == '/me') {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {
                  'id': 'user',
                  'fullName': 'Owner',
                  'ownerVerificationStatus': 'PENDING',
                },
              ),
            );
          } else {
            handler.reject(DioException(requestOptions: request));
          }
        },
      ),
    );
    final picker = TestPicker();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          ownerDocumentPickerProvider.overrideWithValue(picker.pickFile),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const OwnerVerificationForm(displayName: 'Owner'),
                  ),
                ),
                child: const Text('Open verification'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open verification'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'PG name'),
      'Test PG',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'PG address'),
      'Test Road',
    );
    await tester.ensureVisible(find.text('Submit for review'));
    await tester.tap(find.text('Submit for review'));
    await tester.pumpAndSettle();
    expect(find.text('Choose both required documents.'), findsOneWidget);
    expect(submitted, isNull);
    await tester.ensureVisible(find.text('Choose business document'));
    await tester.tap(find.text('Choose business document'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Choose authority document'));
    await tester.tap(find.text('Choose authority document'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Submit for review'));
    await tester.tap(find.text('Submit for review'));
    await tester.pumpAndSettle();
    expect(staged?.files.map((entry) => entry.key), ['businessDocument']);
    expect(submitted?.files.map((entry) => entry.key), ['authorityDocument']);
    expect(submitted?.fields.firstWhere((entry) => entry.key == 'stagedBusinessDocumentId').value, 'draft');
    expect(paths.indexOf('/owner-applications/business-document'), lessThan(paths.indexOf('/owner-applications')));
    expect(
      submitted?.fields
          .firstWhere((entry) => entry.key == 'propertyName')
          .value,
      'Test PG',
    );
    expect(find.text('Open verification'), findsOneWidget);
  });

  testWidgets('does not submit the application when staging fails', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(TokenStorage());
    final paths = <String>[];
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      paths.add(request.path);
      handler.reject(DioException(requestOptions: request,
        response: Response(requestOptions: request, statusCode: 503, data: {'detail': 'Scanner unavailable.'}),
        type: DioExceptionType.badResponse));
    }));
    final picker = TestPicker();
    await tester.pumpWidget(ProviderScope(overrides: [
      apiClientProvider.overrideWithValue(api),
      ownerDocumentPickerProvider.overrideWithValue(picker.pickFile),
    ], child: const MaterialApp(home: OwnerVerificationForm(displayName: 'Owner'))));
    await tester.enterText(find.widgetWithText(TextFormField, 'PG name'), 'Test PG');
    await tester.enterText(find.widgetWithText(TextFormField, 'PG address'), 'Test Road');
    await tester.ensureVisible(find.text('Choose business document'));
    await tester.tap(find.text('Choose business document'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Choose authority document'));
    await tester.tap(find.text('Choose authority document'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Submit for review'));
    await tester.tap(find.text('Submit for review'));
    await tester.pumpAndSettle();
    expect(paths, ['/owner-applications/business-document']);
    expect(find.text('Scanner unavailable.'), findsOneWidget);
  });

  testWidgets('admin sees property and documents before approving', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'pg_connect_access_token': 'token',
    });
    final api = ApiClient(TokenStorage());
    String? approval;
    api.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.path.endsWith('/documents')) {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: [
                  {
                    'id': 'doc1',
                    'category': 'BUSINESS',
                    'documentType': 'UDYAM',
                    'contentType': 'image/png',
                  },
                  {
                    'id': 'doc2',
                    'category': 'AUTHORITY',
                    'documentType': 'LEASE',
                    'contentType': 'application/pdf',
                  },
                ],
              ),
            );
          } else if (request.path.endsWith('/approve')) {
            approval = request.path;
            handler.resolve(Response(requestOptions: request, statusCode: 200));
          } else {
            handler.reject(DioException(requestOptions: request));
          }
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(api)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const OwnerApplicationReviewScreen(
                      item: {
                        'id': 'app',
                        'displayName': 'Owner',
                        'fullName': 'Person',
                        'phone': '123',
                        'propertyName': 'Test PG',
                        'propertyAddress': 'Test Road',
                      },
                    ),
                  ),
                ),
                child: const Text('Open review'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open review'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Test PG'), findsOneWidget);
    expect(find.text('BUSINESS - UDYAM'), findsOneWidget);
    expect(find.text('AUTHORITY - LEASE'), findsOneWidget);
    await tester.tap(find.text('Approve owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(approval, '/admin/owner-applications/app/approve');
  });

  testWidgets('document list retries and shows document access failures', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(TokenStorage());
    var listRequests = 0;
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      if (request.path.endsWith('/documents') && ++listRequests == 2) {
        handler.resolve(Response(requestOptions: request, statusCode: 200, data: [
          {'id': 'doc', 'category': 'BUSINESS', 'documentType': 'UDYAM',
            'contentType': 'image/png', 'scanStatus': 'UNSCANNED'},
        ]));
      } else {
        handler.reject(DioException(requestOptions: request,
          response: Response(requestOptions: request, statusCode: 403),
          type: DioExceptionType.badResponse));
      }
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: Scaffold(body: OwnerVerificationDocuments(applicationId: 'app')))));
    await tester.pumpAndSettle();
    expect(find.text('You do not have permission for this action.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Open each unscanned document to scan it before approval.'), findsOneWidget);
    expect(find.text('Needs malware scan'), findsOneWidget);
    await tester.tap(find.text('BUSINESS - UDYAM'));
    await tester.pumpAndSettle();
    expect(find.text('Verification document'), findsOneWidget);
    expect(find.text('You do not have permission for this action.'), findsOneWidget);
    expect(listRequests, 2);
  });

  testWidgets('document list reports when no documents are available', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(TokenStorage());
    api.dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      handler.resolve(Response(requestOptions: request, statusCode: 200, data: <dynamic>[]));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: Scaffold(body: OwnerVerificationDocuments(applicationId: 'app')))));
    await tester.pumpAndSettle();
    expect(find.text('No documents available.'), findsOneWidget);
  });
}
