import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';
import '../domain/auth_user.dart';

class AuthRepository {
  AuthRepository(this._api, this._storage);

  static const _tokenKey = 'yardimagi.access_token';
  final Dio _api;
  final FlutterSecureStorage _storage;
  ApiSession? session;

  Future<AuthUser?> restore() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;
    session = ApiSession(token);
    try {
      return await _profile();
    } catch (_) {
      session = null;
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
    session = ApiSession(token);
    try {
      final user = await _profile();
      await _storage.write(key: _tokenKey, value: token);
      return user;
    } catch (_) {
      session = null;
      rethrow;
    }
  }

  Future<AuthUser> _profile() async {
    final response = await _api.get<Map<String, dynamic>>('/auth/me');
    final data = response.data!;
    return AuthUser(
      name: data['full_name'] as String,
      email: data['email'] as String,
      role: UserRole.values.byName((data['role'] as String).toLowerCase()),
      center: data['center_name'] as String? ?? data['center_id']?.toString(),
    );
  }

  Future<void> logout() async {
    session = null;
    await _storage.delete(key: _tokenKey);
  }
}
