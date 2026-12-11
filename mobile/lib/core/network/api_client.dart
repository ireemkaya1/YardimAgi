import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

const publicRequest = 'publicRequest';
const expectedApiSession = 'expectedApiSession';
const _requestSession = 'requestSession';

class ApiSession {
  ApiSession(this.token);

  final String token;
}

class ApiConfigurationException implements Exception {
  const ApiConfigurationException();
}

String resolveApiBaseUrl({
  required String configuredUrl,
  required bool release,
  required TargetPlatform platform,
  bool web = false,
}) {
  final value = configuredUrl.trim();
  if (value.isEmpty && !release) {
    return platform == TargetPlatform.android && !web
        ? 'http://10.0.2.2:8000'
        : 'http://127.0.0.1:8000';
  }

  final uri = Uri.tryParse(value);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      (uri.scheme != 'https' && (release || uri.scheme != 'http')) ||
      uri.authority.contains('@') ||
      uri.host.contains('%') ||
      uri.authority.endsWith(':') ||
      uri.port < 1 ||
      uri.port > 65535 ||
      uri.hasQuery ||
      uri.hasFragment ||
      RegExp(r'[\s\\]').hasMatch(value)) {
    throw const ApiConfigurationException();
  }
  return uri.toString();
}

Dio createApiClient({
  required ApiSession? Function() currentSession,
  required Future<void> Function(ApiSession) onUnauthorized,
}) {
  const configuredUrl = String.fromEnvironment('API_BASE_URL');
  final baseUrl = resolveApiBaseUrl(
    configuredUrl: configuredUrl,
    release: kReleaseMode,
    platform: defaultTargetPlatform,
    web: kIsWeb,
  );
  final origin = Uri.parse(baseUrl).origin;
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      followRedirects: false,
    ),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (options.uri.origin != origin) {
          handler.reject(
            DioException.requestCancelled(
              requestOptions: options,
              reason: 'Request origin does not match the configured API',
            ),
          );
          return;
        }
        options.followRedirects = false;
        options.headers.removeWhere(
          (key, _) => key.toLowerCase() == 'authorization',
        );
        options.extra.remove(_requestSession);
        final session = currentSession();
        final expected = options.extra[expectedApiSession];
        if (expected is ApiSession && !identical(expected, session)) {
          handler.reject(
            DioException.requestCancelled(
              requestOptions: options,
              reason: 'Session changed before sending request',
            ),
          );
          return;
        }
        if (session != null && options.extra[publicRequest] != true) {
          options.headers['Authorization'] = 'Bearer ${session.token}';
          options.extra[_requestSession] = session;
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final session = error.requestOptions.extra[_requestSession];
        if (error.response?.statusCode == 401 && session is ApiSession) {
          await onUnauthorized(session);
        }
        handler.next(error);
      },
    ),
  );
  return dio;
}
