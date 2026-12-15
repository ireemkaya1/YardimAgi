import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/core/network/api_client.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/main.dart';

void main() {
  test('debug Android ve iOS yerel adresleri korunur', () {
    expect(
      resolveApiBaseUrl(
        configuredUrl: '',
        release: false,
        platform: TargetPlatform.android,
      ),
      'http://10.0.2.2:8000',
    );
    expect(
      resolveApiBaseUrl(
        configuredUrl: '',
        release: false,
        platform: TargetPlatform.iOS,
      ),
      'http://127.0.0.1:8000',
    );
    expect(
      resolveApiBaseUrl(
        configuredUrl: 'http://localhost:8080/api',
        release: false,
        platform: TargetPlatform.iOS,
      ),
      'http://localhost:8080/api',
    );
  });

  test('release açıkça yapılandırılmış HTTPS API adresini kabul eder', () {
    const url = 'https://api.example.test:8443/api';
    expect(
      resolveApiBaseUrl(
        configuredUrl: url,
        release: true,
        platform: TargetPlatform.android,
      ),
      url,
    );
  });

  test('release eksik veya geçersiz API adreslerini reddeder', () {
    for (final url in [
      '',
      ' ',
      'http://api.example.test',
      'https:/missing-authority',
      'api.example.test',
      'https://',
      'https://api.example.test:99999',
      'https://api.example.test:abc',
      'https://bad host.example.test',
      'https://user@api.example.test',
      'https://api.example.test?mode=debug',
      'https://api.example.test#path',
    ]) {
      expect(
        () => resolveApiBaseUrl(
          configuredUrl: url,
          release: true,
          platform: TargetPlatform.iOS,
        ),
        throwsA(isA<ApiConfigurationException>()),
        reason: url,
      );
    }
  });

  testWidgets('API yapılandırma hatası güvenli bir uygulama mesajı gösterir', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWith(
            (_) => throw const ApiConfigurationException(),
          ),
        ],
        child: const YardimAgiApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Uygulamanın güvenli sunucu adresi yapılandırılmamış.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test(
    'API istemcisi farklı origin isteğini taşıma katmanına iletmez',
    () async {
      final session = ApiSession('synthetic_session');
      final dio = createApiClient(
        currentSession: () => session,
        onUnauthorized: (_) async {},
      );
      addTearDown(dio.close);
      var dispatched = false;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            dispatched = true;
            handler.resolve(Response(requestOptions: options, statusCode: 200));
          },
        ),
      );
      await expectLater(
        dio.get<void>('https://other.example.test/resource'),
        throwsA(
          isA<DioException>().having(
            (error) => error.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      expect(dispatched, isFalse);
    },
  );

  test(
    'API aynı origin için oturumu ekler, açık isteğe eklemez ve yönlendirme izlemez',
    () async {
      final session = ApiSession('synthetic_session');
      final dio = createApiClient(
        currentSession: () => session,
        onUnauthorized: (_) async {},
      );
      addTearDown(dio.close);
      final sent = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            sent.add(options);
            handler.resolve(Response(requestOptions: options, statusCode: 200));
          },
        ),
      );
      await dio.get<void>('/auth/me', options: Options(followRedirects: true));
      await dio.post<void>(
        '/auth/login',
        options: Options(
          extra: {publicRequest: true},
          headers: {'aUtHoRiZaTiOn': 'synthetic_stale_header'},
        ),
      );
      expect(sent.first.headers['Authorization'], 'Bearer ${session.token}');
      expect(sent.first.followRedirects, isFalse);
      expect(
        sent.last.headers.keys.any(
          (key) => key.toLowerCase() == 'authorization',
        ),
        isFalse,
      );
    },
  );
}
