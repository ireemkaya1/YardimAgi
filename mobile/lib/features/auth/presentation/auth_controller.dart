import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';
import '../data/auth_repository.dart';
import '../domain/auth_user.dart';

enum AuthStatus { restoring, loading, authenticated, unauthenticated, error }

class AuthState {
  const AuthState(this.status, {this.user, this.message});

  final AuthStatus status;
  final AuthUser? user;
  final String? message;

  AuthUser? get authenticatedUser =>
      status == AuthStatus.authenticated ? user : null;
}

final secureStorageProvider = Provider((ref) => const FlutterSecureStorage());

final Provider<Dio> apiClientProvider = Provider((ref) {
  final container = ref.container;
  final dio = createApiClient(
    currentSession: () => container.read(authRepositoryProvider).session,
    onUnauthorized: (session) async {
      if (ref.mounted) {
        await container.read(authControllerProvider.notifier).expire(session);
      }
    },
  );
  ref.onDispose(() => dio.close(force: true));
  return dio;
});

final Provider<AuthRepository> authRepositoryProvider = Provider(
  (ref) => AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(secureStorageProvider),
  ),
);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

final authenticatedUserProvider = Provider<AuthUser?>(
  (ref) => ref.watch(
    authControllerProvider.select((auth) => auth.authenticatedUser),
  ),
);

final authenticatedApiSessionProvider = Provider<ApiSession?>((ref) {
  if (ref.watch(authenticatedUserProvider) == null) return null;
  return ref.watch(authRepositoryProvider).session;
});

bool isCurrentApiSession(Ref ref, ApiSession session) =>
    ref.mounted &&
    identical(ref.read(authenticatedApiSessionProvider), session);

class AuthController extends Notifier<AuthState> {
  AuthRepository get _repository => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    unawaited(Future.microtask(_restore));
    return const AuthState(AuthStatus.restoring);
  }

  Future<void> _restore() async {
    if (!ref.mounted) return;
    try {
      final user = await _repository.restore();
      if (ref.mounted) _setUser(user);
    } catch (error) {
      if (!ref.mounted) return;
      if (error is DioException && error.response?.statusCode == 401) {
        _setUser(null);
      } else {
        state = AuthState(AuthStatus.error, message: _message(error));
      }
    }
  }

  Future<void> login(String email, String password) async {
    if (state.status != AuthStatus.unauthenticated &&
        state.status != AuthStatus.error) {
      return;
    }
    state = const AuthState(AuthStatus.loading);
    try {
      final user = await _repository.login(email, password);
      if (ref.mounted) _setUser(user);
    } catch (error) {
      if (ref.mounted) {
        state = AuthState(AuthStatus.error, message: _message(error));
      }
    }
  }

  Future<void> logout() async {
    if (state.status != AuthStatus.authenticated) return;
    await _clearSession();
  }

  Future<void> expire(ApiSession session) async {
    if (state.authenticatedUser == null ||
        !identical(_repository.session, session)) {
      return;
    }
    await _clearSession();
  }

  Future<void> _clearSession() async {
    state = const AuthState(AuthStatus.loading);
    try {
      await _repository.logout();
      if (ref.mounted) _setUser(null);
    } catch (error) {
      if (ref.mounted) {
        state = AuthState(AuthStatus.error, message: _message(error));
      }
    }
  }

  void _setUser(AuthUser? user) {
    state = user == null
        ? const AuthState(AuthStatus.unauthenticated)
        : AuthState(AuthStatus.authenticated, user: user);
  }

  String _message(Object error) {
    if (error is ProviderException) return _message(error.exception);
    if (error is ApiConfigurationException) {
      return 'Uygulamanın güvenli sunucu adresi yapılandırılmamış.';
    }
    if (error is AuthStorageCleanupFailure) {
      return 'Kayıtlı oturum silinemedi. Lütfen tekrar giriş yapın.';
    }
    if (error is DioException) {
      if (error.response?.statusCode == 401) {
        return error.requestOptions.path == '/auth/login'
            ? 'E-posta veya şifre hatalı.'
            : 'Oturum doğrulanamadı. Lütfen tekrar giriş yapın.';
      }
      if (error.response == null) {
        return 'Sunucuya bağlanılamadı. Bağlantınızı kontrol edip tekrar deneyin.';
      }
    }
    return 'İşlem tamamlanamadı. Lütfen tekrar deneyin.';
  }
}
