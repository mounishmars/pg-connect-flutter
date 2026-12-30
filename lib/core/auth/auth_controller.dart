import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_client.dart';
import 'token_storage.dart';

enum UserRole { customer, owner }

class AuthState {
  const AuthState({this.loading = false, this.isAuthenticated = false,
    this.role = UserRole.customer, this.displayName = '', this.ownerId,
    this.ownerApplicationStatus, this.ownerVerificationStatus, this.error, this.userId, this.isAdmin = false,
    this.canApplyForOwner = false});
  final bool loading;
  final bool isAuthenticated;
  final UserRole role;
  final String displayName;
  final String? ownerId;
  final String? ownerApplicationStatus;
  final String? ownerVerificationStatus;
  final String? error;
  final String? userId;
  final bool isAdmin;
  final bool canApplyForOwner;
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(TokenStorage(), ref.read(apiClientProvider));
});

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._storage, this._api) : super(const AuthState(loading: true)) {
    restore();
  }
  final TokenStorage _storage;
  final ApiClient _api;

  Future<void> restore() async {
    try {
      final hasSession = firebaseAuthEnabled
          ? await FirebaseAuth.instance.authStateChanges().first != null
          : (kDebugMode && developmentOtp && (await _storage.readAccessToken())?.isNotEmpty == true);
      if (!hasSession) {
        await _storage.clearAdminSession();
        await _storage.clearOwnerSession();
        state = const AuthState();
        return;
      }
      await refreshProfile();
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        if (firebaseAuthEnabled) {
          await FirebaseAuth.instance.signOut();
          await _storage.clearAdminSession();
          await _storage.clearOwnerSession();
        } else {
          await _storage.clear();
        }
        state = const AuthState(error: 'Session expired. Please sign in again.');
      } else {
        state = const AuthState(error: 'Unable to restore session. Check your connection and retry.');
      }
    } catch (error) {
      state = const AuthState(error: 'Unable to read the saved session.');
    }
  }

  Future<String> requestOtp(String phone) async {
    if (!kDebugMode || !developmentOtp || firebaseAuthEnabled) {
      throw StateError('Development sign-in is disabled.');
    }
    final response = await _api.dio.post<Map<String, dynamic>>('/auth/dev/otp', data: {'phone': phone});
    final code = response.data?['code'];
    if (code is! String || code.isEmpty) throw const FormatException('The server did not return a development code.');
    return code;
  }

  Future<void> verifyOtp(String phone, String code, String fullName) async {
    if (!kDebugMode || !developmentOtp || firebaseAuthEnabled) {
      throw StateError('Development sign-in is disabled.');
    }
    final response = await _api.dio.post<Map<String, dynamic>>('/auth/dev/verify',
      data: {'phone': phone, 'code': code, 'fullName': fullName});
    final token = response.data?['accessToken'];
    if (token is! String || token.isEmpty) throw const FormatException('The server did not return a session token.');
    await _storage.saveAccessToken(token);
    try {
      await refreshProfile();
    } catch (_) {
      await _storage.clear();
      rethrow;
    }
  }

  Future<void> completeFirebaseSignIn(PhoneAuthCredential credential, String fullName) async {
    if (!firebaseAuthEnabled) throw StateError('Firebase sign-in is disabled.');
    await _storage.clearAdminSession();
    await _storage.clearOwnerSession();
    await FirebaseAuth.instance.signInWithCredential(credential);
    try {
      if (!adminApp) await _api.dio.post<void>('/auth/firebase/register', data: {'fullName': fullName});
      await refreshProfile();
    } catch (_) {
      await FirebaseAuth.instance.signOut();
      rethrow;
    }
  }

  Future<void> refreshProfile() async {
    final response = await _api.dio.get<Map<String, dynamic>>('/me');
    final profile = response.data;
    if (profile == null || profile['fullName'] is! String) throw const FormatException('Invalid profile response.');
    final ownerId = profile['ownerId'] as String?;
    state = AuthState(isAuthenticated: true, displayName: profile['fullName'] as String,
      userId: profile['id'] as String?, isAdmin: profile['isAdmin'] == true, canApplyForOwner: profile['canApplyForOwner'] == true,
      ownerId: ownerId, ownerApplicationStatus: profile['ownerApplicationStatus'] as String?,
      ownerVerificationStatus: profile['ownerVerificationStatus'] as String?,
      role: ownerApp && ownerId != null ? UserRole.owner : UserRole.customer);
  }

  Future<void> signOut() async {
    await _api.dio.post<void>('/auth/logout');
    if (firebaseAuthEnabled) {
      await FirebaseAuth.instance.signOut();
      await _storage.clearAdminSession();
      await _storage.clearOwnerSession();
    } else {
      await _storage.clear();
    }
    state = const AuthState();
  }
}
