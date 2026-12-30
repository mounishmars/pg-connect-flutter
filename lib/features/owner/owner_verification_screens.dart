import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/api/api_client.dart';
import '../../core/api/data_providers.dart' show Json;
import '../../core/auth/auth_controller.dart';

final ownerDocumentPickerProvider = Provider<Future<PlatformFile?> Function()>(
  (ref) => () => FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
  ),
);

class OwnerVerificationForm extends ConsumerStatefulWidget {
  const OwnerVerificationForm({super.key, required this.displayName});
  final String displayName;

  @override
  ConsumerState<OwnerVerificationForm> createState() =>
      _OwnerVerificationFormState();
}

class _OwnerVerificationFormState extends ConsumerState<OwnerVerificationForm> {
  final formKey = GlobalKey<FormState>();
  final name = TextEditingController();
  final address = TextEditingController();
  String businessType = 'TRADE_LICENCE';
  String authorityType = 'TITLE';
  ({String name, Uint8List bytes})? business;
  ({String name, Uint8List bytes})? authority;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    address.dispose();
    super.dispose();
  }

  Future<void> choose(bool isBusiness) async {
    try {
      final file = await ref.read(ownerDocumentPickerProvider)();
      if (file == null || !mounted) return;
      const maxBytes = 5 * 1024 * 1024;
      final size = await file.length();
      if (size != null && (size == 0 || size > maxBytes)) {
        throw const FormatException('Choose a file up to 5 MB.');
      }
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in file.readAsByteStream()) {
        if (buffer.length + chunk.length > maxBytes) {
          throw const FormatException('Choose a file up to 5 MB.');
        }
        buffer.add(chunk);
      }
      if (buffer.isEmpty) throw const FormatException('Choose a file up to 5 MB.');
      if (!mounted) return;
      final selected = (name: file.name, bytes: buffer.takeBytes());
      setState(() {
        if (isBusiness) {
          business = selected;
        } else {
          authority = selected;
        }
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(apiError(error))));
      }
    }
  }

  Future<void> submit() async {
    if (!formKey.currentState!.validate()) return;
    if (business == null || authority == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose both required documents.')),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final dio = ref.read(apiClientProvider).dio;
      final staged = await dio.post<Json>(
        '/owner-applications/business-document',
        data: FormData.fromMap({
          'businessType': businessType,
          'businessDocument': MultipartFile.fromBytes(
            business!.bytes,
            filename: business!.name,
          ),
        }),
        options: Options(receiveTimeout: const Duration(seconds: 90)),
      );
      final draftId = staged.data?['id'];
      if (draftId is! String || draftId.isEmpty) {
        throw const FormatException('The server did not return a document reference.');
      }
      final data = FormData.fromMap({
        'displayName': widget.displayName,
        'propertyName': name.text.trim(),
        'propertyAddress': address.text.trim(),
        'businessType': businessType,
        'authorityType': authorityType,
        'stagedBusinessDocumentId': draftId,
        'authorityDocument': MultipartFile.fromBytes(
          authority!.bytes,
          filename: authority!.name,
        ),
      });
      await dio.post<Json>(
        '/owner-applications',
        data: data,
        options: Options(receiveTimeout: const Duration(seconds: 90)),
      );
      await ref.read(authControllerProvider.notifier).refreshProfile();
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Application submitted for admin review.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(apiError(error))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Owner verification')),
    body: Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Local testing only: upload fictional documents, not real personal or business records.',
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: name,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'PG name'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter the PG name.'
                : null,
          ),
          TextFormField(
            controller: address,
            maxLength: 1000,
            decoration: const InputDecoration(labelText: 'PG address'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter the PG address.'
                : null,
          ),
          const SizedBox(height: 16),
          const Text('Business evidence (required)'),
          DropdownButtonFormField<String>(
            initialValue: businessType,
            items: const [
              DropdownMenuItem(
                value: 'TRADE_LICENCE',
                child: Text('Trade licence'),
              ),
              DropdownMenuItem(
                value: 'UDYAM',
                child: Text('Udyam certificate'),
              ),
              DropdownMenuItem(
                value: 'OTHER_REGISTRATION',
                child: Text('Other business registration'),
              ),
            ],
            onChanged: busy
                ? null
                : (value) => setState(() => businessType = value!),
          ),
          TextButton(
            onPressed: busy ? null : () => choose(true),
            child: Text(
              business == null
                  ? 'Choose business document'
                  : 'Selected: ${business!.name}',
            ),
          ),
          const SizedBox(height: 16),
          const Text('Authority over the property (required)'),
          DropdownButtonFormField<String>(
            initialValue: authorityType,
            items: const [
              DropdownMenuItem(value: 'TITLE', child: Text('Property title')),
              DropdownMenuItem(value: 'LEASE', child: Text('Lease agreement')),
              DropdownMenuItem(
                value: 'OWNER_AUTHORIZATION',
                child: Text('Owner authorization'),
              ),
            ],
            onChanged: busy
                ? null
                : (value) => setState(() => authorityType = value!),
          ),
          TextButton(
            onPressed: busy ? null : () => choose(false),
            child: Text(
              authority == null
                  ? 'Choose authority document'
                  : 'Selected: ${authority!.name}',
            ),
          ),
          const Text(
            'JPEG, PNG or PDF; maximum 5 MB per document. Documents are retained until account deletion or a retention policy is introduced.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : submit,
            child: const Text('Submit for review'),
          ),
        ],
      ),
    ),
  );
}

class OwnerVerificationDocuments extends ConsumerStatefulWidget {
  const OwnerVerificationDocuments({super.key, required this.applicationId});
  final String applicationId;
  @override
  ConsumerState<OwnerVerificationDocuments> createState() =>
      _OwnerVerificationDocumentsState();
}

class _OwnerVerificationDocumentsState
    extends ConsumerState<OwnerVerificationDocuments> {
  late Future<List<Json>> future;

  @override
  void initState() {
    super.initState();
    future = load();
  }

  Future<List<Json>> load() async {
    final response = await ref
        .read(apiClientProvider)
        .dio
        .get<List<dynamic>>(
          '/admin/owner-applications/${widget.applicationId}/documents',
        );
    final data = response.data;
    if (data == null) throw const FormatException('Missing document list.');
    return data.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Json>>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Column(
          children: [
            Text(apiError(snapshot.error!)),
            TextButton(
              onPressed: () => setState(() { future = load(); }),
              child: const Text('Retry'),
            ),
          ],
        );
      }
      if (!snapshot.hasData) return const CircularProgressIndicator();
      if (snapshot.data!.isEmpty) return const Text('No documents available.');
      return Column(
        children: [
          if (snapshot.data!.any(
            (document) => document['scanStatus'] == 'UNSCANNED',
          ))
            const Text(
              'Open each unscanned document to scan it before approval.',
            ),
          for (final document in snapshot.data!)
            ListTile(
              title: Text(
                '${document['category']} - ${document['documentType']}',
              ),
              subtitle: document['scanStatus'] == 'UNSCANNED'
                  ? const Text('Needs malware scan')
                  : null,
              trailing: const Icon(Icons.visibility_outlined),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => OwnerVerificationDocumentViewer(
                    applicationId: widget.applicationId,
                    documentId: document['id'] as String,
                    contentType: document['contentType'] as String,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class OwnerVerificationDocumentViewer extends ConsumerStatefulWidget {
  const OwnerVerificationDocumentViewer({
    super.key,
    required this.applicationId,
    required this.documentId,
    required this.contentType,
  });
  final String applicationId;
  final String documentId;
  final String contentType;
  @override
  ConsumerState<OwnerVerificationDocumentViewer> createState() =>
      _OwnerVerificationDocumentViewerState();
}

class _OwnerVerificationDocumentViewerState
    extends ConsumerState<OwnerVerificationDocumentViewer> {
  late Future<Uint8List> future;

  @override
  void initState() {
    super.initState();
    future = load();
  }

  Future<Uint8List> load() async {
    final response = await ref
        .read(apiClientProvider)
        .dio
        .get<List<int>>(
          '/admin/owner-applications/${widget.applicationId}/documents/${widget.documentId}',
          options: Options(
            responseType: ResponseType.bytes,
            receiveTimeout: const Duration(seconds: 45),
          ),
        );
    if (response.data == null) throw const FormatException('Missing document.');
    return Uint8List.fromList(response.data!);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verification document')),
    body: FutureBuilder<Uint8List>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text(apiError(snapshot.error!)));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final bytes = snapshot.data!;
        if (widget.contentType == 'application/pdf') {
          return PdfPreview(
            build: (_) async => bytes,
            allowPrinting: false,
            allowSharing: false,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
          );
        }
        return InteractiveViewer(child: Center(child: Image.memory(bytes)));
      },
    ),
  );
}
