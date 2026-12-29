import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  static const _key = 'pg_connect_access_token';
  static const _adminKey = 'pg_connect_admin_session';
  static const _ownerKey = 'pg_connect_owner_session';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  Future<void> saveAccessToken(String token) => _storage.write(key: _key, value: token);
  Future<String?> readAccessToken() => _storage.read(key: _key);
  Future<void> saveAdminSession(String token) => _storage.write(key: _adminKey, value: token);
  Future<String?> readAdminSession() => _storage.read(key: _adminKey);
  Future<void> clearAdminSession() => _storage.delete(key: _adminKey);
  Future<void> saveOwnerSession(String token) => _storage.write(key: _ownerKey, value: token);
  Future<String?> readOwnerSession() => _storage.read(key: _ownerKey);
  Future<void> clearOwnerSession() => _storage.delete(key: _ownerKey);
  Future<void> clear() async {
    await _storage.delete(key: _key);
    await clearAdminSession();
    await clearOwnerSession();
  }
}
