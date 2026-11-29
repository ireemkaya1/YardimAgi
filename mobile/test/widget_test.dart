import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/main.dart';

const _key = 'yardimagi.access_token';

class _Api implements HttpClientAdapter {
  _Api(this.token);

  final String token;
  bool rejectLogin = false;
  bool rejectProfile = false;
  int loginCount = 0;
  int profileCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ResponseBody json(int status, Map<String, Object> data) =>
        ResponseBody.fromString(
          jsonEncode(data),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );

    if (options.path == '/auth/login') {
      loginCount++;
      expectSync(options.method, 'POST');
      expectSync(options.headers['Authorization'], isNull);
      expectSync(options.data, containsPair('email', 'ornek@eposta.com'));
      return rejectLogin
          ? json(401, {'detail': 'Unauthorized'})
          : json(200, {
              'access_token': token,
              'token_type': 'bearer',
              'user_id': 1,
              'full_name': 'Ayşe Yılmaz',
              'role': 'ATTENDANT',
              'center_id': 2,
            });
    }
    expectSync(options.path, '/auth/me');
    expectSync(options.method, 'GET');
    profileCount++;
    expectSync(options.headers['Authorization'] == 'Bearer $token', isTrue);
    return rejectProfile
        ? json(401, {'detail': 'Unauthorized'})
        : json(200, {
            'id': 1,
            'full_name': 'Ayşe Yılmaz',
            'role': 'ATTENDANT',
            'center_id': 2,
            'center_name': 'Dayanışma Merkezi',
          });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Api api;
  const storage = FlutterSecureStorage();

  Future<ProviderContainer> start(
    WidgetTester tester, {
    bool stored = false,
  }) async {
    FlutterSecureStorage.setMockInitialValues(stored ? {_key: api.token} : {});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(apiClientProvider).httpClientAdapter = api;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const YardimAgiApp(),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> submit(WidgetTester tester) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'ornek@eposta.com');
    await tester.enterText(fields.last, String.fromCharCodes([97, 98, 99]));
    await tester.tap(find.text('Giriş Yap'));
    await tester.pumpAndSettle();
  }

  setUp(() => api = _Api(UniqueKey().toString()));

  testWidgets('giriş, profil bilgilerini gösterir ve token saklanır', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('YardımAğı'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    await submit(tester);
    expect(find.text('Ayşe Yılmaz'), findsOneWidget);
    expect(find.textContaining('ATTENDANT'), findsOneWidget);
    expect(find.text('Merkez: Dayanışma Merkezi'), findsOneWidget);
    expect(await storage.read(key: _key), api.token);
    expect(api.loginCount, 1);
  });

  testWidgets('geçersiz bilgiler giriş ekranında gösterilir', (tester) async {
    api.rejectLogin = true;
    await start(tester);
    await submit(tester);
    expect(find.text('E-posta veya şifre hatalı.'), findsOneWidget);
    expect(api.profileCount, 0);
    expect(await storage.read(key: _key), isNull);
  });

  testWidgets('kayıtlı oturum açılışta doğrulanır', (tester) async {
    await start(tester, stored: true);
    expect(find.text('Ayşe Yılmaz'), findsOneWidget);
    expect(api.profileCount, 1);
    expect(api.loginCount, 0);
  });

  testWidgets('açılışta 401 kayıtlı tokenı siler', (tester) async {
    api.rejectProfile = true;
    await start(tester, stored: true);
    expect(find.text('Giriş Yap'), findsOneWidget);
    expect(await storage.read(key: _key), isNull);
  });

  testWidgets('aktif oturumda 401 giriş ekranına yönlendirir', (tester) async {
    final container = await start(tester, stored: true);
    api.rejectProfile = true;
    final request = expectLater(
      container.read(apiClientProvider).get('/auth/me'),
      throwsA(
        isA<DioException>().having(
          (error) => error.response?.statusCode,
          'HTTP status',
          401,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await request;
    expect(
      container.read(authControllerProvider).status,
      AuthStatus.unauthenticated,
    );
    await tester.pumpAndSettle();
    expect(find.text('Giriş Yap'), findsOneWidget);
    expect(await storage.read(key: _key), isNull);
  });

  testWidgets('çıkış tokenı siler ve giriş ekranına döner', (tester) async {
    await start(tester, stored: true);
    await tester.tap(find.text('Çıkış Yap'));
    await tester.pumpAndSettle();
    expect(find.text('Giriş Yap'), findsOneWidget);
    expect(await storage.read(key: _key), isNull);
  });
}
