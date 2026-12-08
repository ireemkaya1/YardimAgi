import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

const publicRequest = 'publicRequest';
const expectedApiSession = 'expectedApiSession';
const _requestSession = 'requestSession';

class ApiSession {
  ApiSession(this.token);

  final String token;
}

Dio createApiClient({
  required ApiSession? Function() currentSession,
  required Future<void> Function(ApiSession) onUnauthorized,
}) {
  const configuredUrl = String.fromEnvironment('API_BASE_URL');
  final baseUrl = configuredUrl.isNotEmpty
      ? configuredUrl
      : defaultTargetPlatform == TargetPlatform.android && !kIsWeb
      ? 'http://10.0.2.2:8000'
      : 'http://127.0.0.1:8000';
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
        if (session != null &&
            options.extra[publicRequest] != true &&
            options.uri.origin == Uri.parse(baseUrl).origin) {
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
