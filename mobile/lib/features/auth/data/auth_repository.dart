import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';
import '../domain/auth_user.dart';

class AuthStorageCleanupFailure implements Exception {
  const AuthStorageCleanupFailure();
}

class AuthRepository {
  AuthRepository(this._api, this._storage);

  static const _tokenKey = 'yardimagi.access_token';
  static const _signedOutMarker = 'signed_out';
  final Dio _api;
  final FlutterSecureStorage _storage;
  ApiSession? _session;
  ApiSession? get session => _session;

  Future<AuthUser?> restore() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty || token == _signedOutMarker) {
      return null;
    }
    final pending = ApiSession(token);
    _session = pending;
    try {
      return await _profile(pending);
    } catch (error) {
      _session = null;
      if (error is DioException && error.response?.statusCode == 401) {
        await logout();
      }
      rethrow;
    }
  }

  Future<AuthUser> login(String email, String password) async {
    final response = await _api.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email, 'password': password},
      options: Options(extra: {publicRequest: true}),
    );
    final token = response.data?['access_token'];
    if (token is! String || token.isEmpty) {
      throw const FormatException('Missing access token');
    }
    final pending = ApiSession(token);
    _session = pending;
    try {
      final user = await _profile(pending);
      await _storage.write(key: _tokenKey, value: token);
      return user;
    } catch (_) {
      _session = null;
      rethrow;
    }
  }

  Future<AuthUser> _profile(ApiSession pending) async {
    final response = await _api.get<Map<String, dynamic>>(
      '/auth/me',
      options: Options(extra: {expectedApiSession: pending}),
    );
    final data = response.data!;
    return AuthUser(
      name: data['full_name'] as String,
      email: data['email'] as String,
      role: UserRole.values.byName((data['role'] as String).toLowerCase()),
      center: data['center_name'] as String? ?? data['center_id']?.toString(),
    );
  }

  Future<void> logout() async {
    _session = null;
    try {
      await _storage.write(key: _tokenKey, value: _signedOutMarker);
    } catch (_) {
      // Deletion can still clear the credential if the overwrite fails.
    }
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {
      throw const AuthStorageCleanupFailure();
    }
  }
}
