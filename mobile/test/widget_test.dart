import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/main.dart';
import 'package:yardim_agi/routing/app_router.dart';

const _key = 'yardimagi.access_token';

class _Api implements HttpClientAdapter {
  _Api(this.token);

  final String token;
  bool rejectLogin = false;
  bool rejectProfile = false;
  int loginCount = 0;
  int profileCount = 0;
  String role = 'ATTENDANT';
  final feeds = <String, Object>{};
  final feedCalls = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ResponseBody json(int status, Object data) => ResponseBody.fromString(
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
    expectSync(options.method, 'GET');
    expectSync(options.headers['Authorization'] == 'Bearer $token', isTrue);
    if (options.path != '/auth/me') {
      feedCalls.add(options.path);
      final fixture = feeds[options.path] ?? [];
      final response = fixture is Future<Object> ? await fixture : fixture;
      return response is int
          ? json(response, {'detail': 'Test error'})
          : json(200, response);
    }
    profileCount++;
    return rejectProfile
        ? json(401, {'detail': 'Unauthorized'})
        : json(200, {
            'id': 1,
            'full_name': 'Ayşe Yılmaz',
            'email': 'ornek@eposta.com',
            'role': role,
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

  Future<void> tapTab(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(NavigationDestination, label));
    await tester.pumpAndSettle();
  }

  testWidgets('giriş, profil bilgilerini gösterir ve token saklanır', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('YardımAğı'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    await submit(tester);
    expect(find.text('Ayşe Yılmaz'), findsOneWidget);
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
    await tapTab(tester, 'Profil');
    expect(find.text('ornek@eposta.com'), findsOneWidget);
    expect(find.text('Rol: Saha görevlisi'), findsOneWidget);
    await tester.tap(find.text('Çıkış Yap'));
    await tester.pumpAndSettle();
    expect(find.text('Giriş Yap'), findsOneWidget);
    expect(await storage.read(key: _key), isNull);
  });

  testWidgets('görevli açık talepleri ve kendi taleplerini görüntüler', (
    tester,
  ) async {
    api.feeds['/requests/open'] = [
      {
        'urgency': 'HIGH',
        'status': 'OPEN',
        'address': 'Atatürk Caddesi',
        'created_at': '2026-01-10T09:15:00Z',
        'items': [
          {'name': 'Su', 'quantity': 4, 'unit': 'litre'},
        ],
      },
    ];
    final container = await start(tester, stored: true);
    expect(find.text('1 listelenen talep'), findsOneWidget);
    expect(
      find.widgetWithText(NavigationDestination, 'Görevler'),
      findsNothing,
    );
    await tapTab(tester, 'Yeni Talep');
    expect(find.textContaining('yakında kullanıma'), findsOneWidget);
    await tapTab(tester, 'Talepler');
    expect(find.text('Atatürk Caddesi'), findsOneWidget);
    expect(find.text('Aciliyet: Yüksek'), findsOneWidget);
    expect(find.text('Su · 4 litre'), findsOneWidget);
    expect(find.textContaining('Oluşturulma:'), findsOneWidget);
    await tester.tap(find.text('Benim Taleplerim'));
    await tester.pumpAndSettle();
    expect(find.text('Gösterilecek talep yok.'), findsOneWidget);
    expect(api.feedCalls, contains('/requests/mine'));
    container.read(appRouterProvider).go('/tasks');
    await tester.pumpAndSettle();
    expect(find.text('Talepleri Gör'), findsOneWidget);
    expect(api.feedCalls, everyElement(startsWith('/requests/')));
  });

  testWidgets('gönüllü görevleri görür ve talep rotasına giremez', (
    tester,
  ) async {
    api.role = 'VOLUNTEER';
    api.feeds['/tasks/available'] = [
      {
        'urgency': 'CRITICAL',
        'center_name': 'Alım Merkezi',
        'address': 'Teslimat Mahallesi',
        'contact_name': 'Gizli kişi',
        'contact_phone': 'Gizli telefon',
      },
    ];
    api.feeds['/tasks/mine'] = 500;
    final container = await start(tester, stored: true);
    expect(find.text('1 görev'), findsOneWidget);
    await tapTab(tester, 'Görevler');
    expect(find.text('Merkez: Alım Merkezi'), findsOneWidget);
    expect(find.text('Teslimat noktası: Teslimat Mahallesi'), findsOneWidget);
    expect(find.textContaining('Gizli'), findsNothing);
    await tester.tap(find.text('Görevlerim'));
    await tester.pumpAndSettle();
    expect(find.text('Liste yüklenemedi.'), findsOneWidget);
    api.feeds['/tasks/mine'] = [];
    await tester.tap(find.text('Tekrar Dene'));
    await tester.pumpAndSettle();
    expect(find.text('Gösterilecek görev yok.'), findsOneWidget);
    container.read(appRouterProvider).go('/requests');
    await tester.pumpAndSettle();
    expect(find.text('Görevleri Gör'), findsOneWidget);
    expect(api.feedCalls, everyElement(startsWith('/tasks/')));
  });

  testWidgets('yönetici web paneli ekranını görür ve çıkabilir', (
    tester,
  ) async {
    api.role = 'ADMIN';
    await start(tester, stored: true);
    expect(find.textContaining('web panelinden'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(api.feedCalls, isEmpty);
    await tester.tap(find.text('Çıkış Yap'));
    await tester.pumpAndSettle();
    expect(find.text('Giriş Yap'), findsOneWidget);
  });

  testWidgets(
    'liste beklerken yükleniyor görünür ve yenileme veriyi günceller',
    (tester) async {
      final response = Completer<Object>();
      api.feeds['/requests/mine'] = response.future;
      await start(tester, stored: true);
      await tapTab(tester, 'Talepler');
      await tester.tap(find.text('Benim Taleplerim'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      response.complete([]);
      await tester.pumpAndSettle();
      expect(find.text('Gösterilecek talep yok.'), findsOneWidget);

      api.feeds['/requests/mine'] = [
        {'urgency': 'LOW', 'status': 'DELIVERED', 'address': 'Yeni adres'},
      ];
      await tester.drag(find.byType(ListView), const Offset(0, 320));
      await tester.pumpAndSettle();
      expect(find.text('Yeni adres'), findsOneWidget);
      expect(find.text('Teslim edildi'), findsOneWidget);
    },
  );
}
