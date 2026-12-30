import 'package:dio/dio.dart';

import 'token_storage.dart';

enum MfaAccount { admin, owner }

Future<void> verifyMfaSession(
  Dio dio, {
  required MfaAccount account,
  required bool enrollment,
  required String code,
}) async {
  final role = account.name;
  final path = '/$role-mfa/${enrollment ? 'enrollment/confirm' : 'verify'}';
  final response = await dio.post<Map<String, dynamic>>(path, data: {'code': code});
  final token = response.data?['${role}Session'];
  if (token is! String || !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token)) {
    final label = account == MfaAccount.admin ? 'administrator' : 'owner';
    throw FormatException('Invalid $label session.');
  }
  final storage = TokenStorage();
  if (account == MfaAccount.admin) {
    await storage.saveAdminSession(token);
  } else {
    await storage.saveOwnerSession(token);
  }
}
