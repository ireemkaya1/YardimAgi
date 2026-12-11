import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:yardim_agi/core/theme/app_theme.dart';
import 'package:yardim_agi/features/coordination/data/delivery_locations.dart';
import 'package:yardim_agi/features/coordination/data/delivery_address.dart';
import 'package:yardim_agi/features/coordination/data/request_creation.dart';
import 'package:yardim_agi/features/coordination/data/request_detail.dart';
import 'package:yardim_agi/features/coordination/presentation/request_creation_providers.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/attendant_home_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_confirmation_scanner_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_map_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_qr_screens.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/request_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/request_list_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_home_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_personal_task_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_task_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_claim_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_leave_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/nearby_tasks_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/pickup_qr_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/request_list_filters.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/request_filters_sheet.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/delivery_qr_camera.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/dashboard_request_group.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/quantity_selector.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/volunteer_dashboard_cards.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/volunteer_task_card.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/work_list_controls.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/auth/presentation/widgets/profile_content.dart';
import 'package:yardim_agi/features/auth/presentation/widgets/profile_settings_sheet.dart';
import 'package:yardim_agi/main.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/work_providers.dart';
import 'package:yardim_agi/routing/app_router.dart';

const _key = 'yardimagi.access_token';

Map<String, dynamic> _availableTask(int id, String urgency) => {
  'request_id': id,
  'match_id': id + 100,
  'center_id': 9,
  'center_name': 'Kuzey Dayanışma Merkezi',
  'address': 'Güney Mahallesi',
  'urgency': urgency,
  'people_number': 8,
  'latitude': 36.2,
  'longitude': 36.16,
  'distance_km': 4.1,
  'items': [
    {
      'category_id': 1,
      'code': 'WATER',
      'name': 'Su',
      'unit': 'litre',
      'quantity': 5,
    },
    {
      'category_id': 2,
      'code': 'BLANKET',
      'name': 'Battaniye',
      'unit': 'adet',
      'quantity': 2,
    },
  ],
};

Map<String, dynamic> _personalTask(
  int requestId,
  String status, {
  DateTime? deliveredAt,
}) => {
  ..._availableTask(requestId, 'HIGH'),
  'id': requestId + 1000,
  'address': 'Kişisel görev teslimat adresi',
  'status': status,
  'assigned_at': '2026-03-08T08:10:00Z',
  'delivered_at': deliveredAt?.toIso8601String(),
};

class _DeliveryLocations extends DeliveryLocations {
  String? queriedAddress;
  LatLng? reverseGeocodedPoint;
  LatLng devicePoint = const LatLng(36.2025, 36.1606);
  String reverseAddress = 'Teslimat noktası';
  String? reverseNumber;
  String? reverseThoroughfare;
  List<LatLng> lookupCandidates = [];
  bool lookupFails = false;
  bool reverseFails = false;
  Future<LatLng> Function()? readDevicePoint;
  int locationCalls = 0;
  int appSettingsCalls = 0;
  int locationSettingsCalls = 0;

  @override
  Future<List<LatLng>> lookup(String address) async {
    queriedAddress = address;
    if (lookupFails) throw StateError('Forward geocoding unavailable');
    return lookupCandidates;
  }

  @override
  Future<LatLng> currentPoint() async {
    locationCalls++;
    final read = readDevicePoint;
    return read == null ? devicePoint : await read();
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsCalls++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsCalls++;
    return true;
  }

  @override
  Future<ResolvedDeliveryAddress?> reverseLookup(LatLng point) async {
    reverseGeocodedPoint = point;
    if (reverseFails) throw StateError('Reverse geocoding unavailable');
    return ResolvedDeliveryAddress(
      street: reverseAddress,
      buildingNumber: reverseNumber,
      thoroughfare: reverseThoroughfare,
    );
  }
}

class _Api implements HttpClientAdapter {
  _Api(this.token);

  final String token;
  bool rejectLogin = false;
  Completer<void>? pendingLogin;
  bool rejectProfile = false;
  int loginCount = 0;
  int profileCount = 0;
  String role = 'ATTENDANT';
  String profileName = 'Ayşe Yılmaz';
  String profileEmail = 'ornek@eposta.com';
  String profileCenter = 'Dayanışma Merkezi';
  bool centerless = false;
  final submissions = <Object?>[];
  Object creationResponse = {'request_id': 42};
  final feeds = <String, Object>{};
  final feedCalls = <String>[];
  final taskCalls = <String>[];
  final claimRequests = <int>[];
  FutureOr<Object> Function(RequestOptions)? onClaim;
  final leaveRequests = <(int, Object?)>[];
  FutureOr<Object> Function(RequestOptions)? onLeave;
  final pickupRequests = <Object?>[];
  FutureOr<Object> Function(RequestOptions)? onPickup;
  final reissueRequests = <(int, Object?)>[];
  FutureOr<Object> Function(RequestOptions)? onReissue;
  final deliveryQrRequests = <(String, Object?)>[];
  FutureOr<Object> Function(RequestOptions)? onDeliveryQrRequest;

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
      expectSync(options.data, containsPair('email', profileEmail));
      if (pendingLogin case final pending?) await pending.future;
      return rejectLogin
          ? json(401, {'detail': 'Unauthorized'})
          : json(200, {
              'access_token': token,
              'token_type': 'bearer',
              'user_id': 1,
              'full_name': profileName,
              'role': role,
              'center_id': 2,
            });
    }
    expectSync(options.headers['Authorization'] == 'Bearer $token', isTrue);
    if (options.path == '/requests' && options.method == 'POST') {
      submissions.add(options.data);
      final fixture = creationResponse;
      final response = fixture is Future<Object> ? await fixture : fixture;
      return response is int ? json(response, {}) : json(200, response);
    }
    if (RegExp(r'^/tasks/\d+/claim$').hasMatch(options.path)) {
      expectSync(options.method, 'POST');
      expectSync(options.data, isNull);
      claimRequests.add(int.parse(options.uri.pathSegments[1]));
      final callback = onClaim;
      if (callback == null) throw StateError('Unexpected claim');
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    if (RegExp(r'^/deliveries/\d+/cancel$').hasMatch(options.path)) {
      expectSync(options.method, 'POST');
      leaveRequests.add((int.parse(options.uri.pathSegments[1]), options.data));
      final callback = onLeave;
      if (callback == null) throw StateError('Unexpected leave');
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    if (options.path == '/deliveries/scan-pickup') {
      expectSync(options.method, 'POST');
      pickupRequests.add(options.data);
      final callback = onPickup;
      if (callback == null) throw StateError('Unexpected pickup');
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    if (RegExp(r'^/deliveries/\d+/reissue-token$').hasMatch(options.path)) {
      expectSync(options.method, 'POST');
      expectSync(options.data, isNull);
      reissueRequests.add((
        int.parse(options.uri.pathSegments[1]),
        options.data,
      ));
      final callback = onReissue;
      if (callback == null) throw StateError('Unexpected QR reissue');
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    if (const {
      '/deliveries/inspect-token',
      '/deliveries/confirm',
    }.contains(options.path)) {
      expectSync(options.method, 'POST');
      deliveryQrRequests.add((options.path, options.data));
      final callback = onDeliveryQrRequest;
      if (callback == null) {
        throw StateError('Unexpected delivery confirmation request');
      }
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    expectSync(options.method, 'GET');
    if (options.path != '/auth/me') {
      feedCalls.add(options.path);
      final path =
          options.path == '/tasks/mine' &&
              options.queryParameters['active_only'] == false
          ? '/tasks/mine?active_only=false'
          : options.path;
      if (path.startsWith('/tasks/')) taskCalls.add(path);
      final fixture = feeds[path] ?? [];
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
            'full_name': profileName,
            'email': profileEmail,
            'role': role,
            if (!centerless) ...{'center_id': 2, 'center_name': profileCenter},
          });
  }

  @override
  void close({bool force = false}) {}
}

class _ControlledStorage extends FlutterSecureStorage {
  _ControlledStorage(this.beforeDelete, {this.beforeWrite});

  final Future<void> Function() beforeDelete;
  final Future<void> Function()? beforeWrite;

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    await beforeWrite?.call();
    await super.write(key: key, value: value);
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    await beforeDelete();
    await super.delete(key: key);
  }
}

void main() {
  late _Api api;
  late _DeliveryLocations locations;
  const storage = FlutterSecureStorage();
  final loginButton = find.widgetWithText(FilledButton, 'Giriş Yap');
  final openRequestsTab = find.byKey(const ValueKey(WorkFeed.openRequests));
  final myRequestsTab = find.byKey(const ValueKey(WorkFeed.myRequests));
  final availableTaskTab = find.byKey(const ValueKey('task-tab-available'));
  final personalTaskTab = find.byKey(const ValueKey('task-tab-personal'));
  final taskSearch = find.byKey(const ValueKey('task-search'));
  final requestSearch = find.byKey(const ValueKey('request-search'));
  Finder summaryCard(RequestListShortcut shortcut) =>
      find.byKey(ValueKey(shortcut));
  final requestScroll = find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;

  Future<ProviderContainer> start(
    WidgetTester tester, {
    bool stored = false,
    bool reuseStorage = false,
    bool settle = true,
    Widget Function(ValueChanged<String>)? qrCamera,
    FlutterSecureStorage? secureStorage,
  }) async {
    if (!reuseStorage) {
      FlutterSecureStorage.setMockInitialValues(
        stored ? {_key: api.token} : {},
      );
    }
    final container = ProviderContainer(
      overrides: [
        deliveryLocationsProvider.overrideWithValue(locations),
        if (secureStorage != null)
          secureStorageProvider.overrideWithValue(secureStorage),
        if (qrCamera != null)
          deliveryQrCameraProvider.overrideWithValue(qrCamera),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).httpClientAdapter = api;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const YardimAgiApp(),
      ),
    );
    if (settle) await tester.pumpAndSettle();
    return container;
  }

  Future<void> submit(WidgetTester tester) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, api.profileEmail);
    await tester.enterText(fields.last, String.fromCharCodes([97, 98, 99]));
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    await tester.pumpAndSettle();
  }

  setUp(() {
    api = _Api(UniqueKey().toString());
    locations = _DeliveryLocations();
  });

  Future<void> tapTab(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(NavigationDestination, label));
    await tester.pumpAndSettle();
  }

  Finder inProfileSheet(Finder matching) => find.descendant(
    of: find.byType(ProfileSettingsSheet),
    matching: matching,
  );

  Future<void> openProfileOption(WidgetTester tester, String label) async {
    final tile = find.widgetWithText(ListTile, label);
    await tester.scrollUntilVisible(
      tile,
      140,
      scrollable: find.descendant(
        of: find.byType(ProfileContent),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(tile.hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSettingsSheet), findsOneWidget);
  }

  Future<void> closeProfileOption(WidgetTester tester) async {
    final close = inProfileSheet(find.widgetWithText(FilledButton, 'Kapat'));
    await tester.ensureVisible(close);
    await tester.pumpAndSettle();
    await tester.tap(close.hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSettingsSheet), findsNothing);
  }

  testWidgets('giriş, profil bilgilerini gösterir ve token saklanır', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('YardımAğı'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    await submit(tester);
    await tapTab(tester, 'Profil');
    expect(find.text('Ayşe Yılmaz'), findsOneWidget);
    expect(find.text('Saha görevlisi'), findsOneWidget);
    expect(find.text('Dayanışma Merkezi'), findsOneWidget);
    expect(find.text('ornek@eposta.com'), findsNothing);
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

  testWidgets('Tasarım 3 giriş oranlarını ve tam genişlikte yüzeyi korur', (
    tester,
  ) async {
    const screenHeight = 1000.0;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, screenHeight);
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 24);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.reset);
    await start(tester);

    final surface = find.byKey(const ValueKey('login-surface'));
    final bounds = tester.getRect(surface);
    expect(bounds.top, closeTo(screenHeight * 0.28, 1));
    expect(bounds.size.width, 400);
    expect(bounds.bottom, closeTo(screenHeight, 1));
    expect(tester.getCenter(find.text('YardımAğı')).dx, 200);
    expect(find.text('Afet ve yardım koordinasyon platformu'), findsOneWidget);
    expect(
      find.text(
        'Hesabınıza erişerek talepleri yönetin ve görevlerinizi takip edin.',
      ),
      findsOneWidget,
    );
    expect(find.byType(Card), findsNothing);
    expect(find.text('Şifremi Unuttum'), findsNothing);

    final fields = find.byType(TextFormField);
    expect(tester.getSize(fields.first), const Size(352, 56));
    expect(tester.getSize(fields.last), const Size(352, 56));
    expect(tester.getSize(loginButton), const Size(352, 54));
    final notice = find.text('Güvenli ve yetkili erişim');
    expect(tester.getTopLeft(notice).dy, greaterThan(screenHeight * 0.72));
    expect(notice.hitTestable(), findsOneWidget);
  });

  testWidgets(
    'dar giriş ekranında doğrulama ve düğme klavyeyle erişilebilir',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await start(tester);
      expect(find.text('Giriş Yap'), findsNWidgets(2));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'gecersiz');
      final button = find.widgetWithText(FilledButton, 'Giriş Yap');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Geçerli bir e-posta adresi girin.'), findsOneWidget);
      expect(find.text('Şifrenizi girin.'), findsOneWidget);
      expect(api.loginCount, 0);

      await tester.showKeyboard(fields.last);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      final password = find.byType(EditableText).last;
      expect(tester.widget<EditableText>(password).obscureText, isTrue);
      final toggle = find.byTooltip('Şifreyi göster');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(password).obscureText, isFalse);
      expect(find.byTooltip('Şifreyi gizle'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'giriş isteği sürerken düğme ilerlemeyi gösterir ve devre dışıdır',
    (tester) async {
      final pending = Completer<void>();
      api.pendingLogin = pending;
      api.rejectLogin = true;
      await start(tester);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'ornek@eposta.com');
      await tester.enterText(fields.last, 'test-sifre');
      await tester.ensureVisible(loginButton);
      await tester.tap(loginButton);
      await tester.pump();
      final button = find.widgetWithText(FilledButton, 'Giriş yapılıyor…');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(
        find.descendant(
          of: button,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      pending.complete();
      await tester.pumpAndSettle();
      expect(api.loginCount, 1);
      expect(find.text('E-posta veya şifre hatalı.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Giriş Yap'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('kayıtlı oturum açılışta doğrulanır', (tester) async {
    await start(tester, stored: true);
    expect(find.byType(AttendantHomeScreen), findsOneWidget);
    expect(api.profileCount, 1);
    expect(api.loginCount, 0);
  });

  testWidgets('açılışta 401 kayıtlı tokenı siler', (tester) async {
    api.rejectProfile = true;
    await start(tester, stored: true);
    expect(loginButton, findsOneWidget);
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
    expect(loginButton, findsOneWidget);
    expect(await storage.read(key: _key), isNull);
  });

  testWidgets('çıkış tokenı siler ve giriş ekranına döner', (tester) async {
    await start(tester, stored: true);
    await tapTab(tester, 'Profil');
    expect(find.text('Saha görevlisi'), findsOneWidget);
    final logout = find.text('Çıkış Yap');
    await tester.scrollUntilVisible(
      logout,
      160,
      scrollable: find.descendant(
        of: find.byType(ProfileContent),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    final button = tester.widget<OutlinedButton>(
      find.ancestor(
        of: logout,
        matching: find.byWidgetPredicate((widget) => widget is OutlinedButton),
      ),
    );
    expect(button.style?.foregroundColor?.resolve({}), AppPalette.emerald);
    expect(button.style?.side?.resolve({})?.color, AppPalette.emerald);
    await tester.tap(logout);
    await tester.pumpAndSettle();
    expect(loginButton, findsOneWidget);
    expect(await storage.read(key: _key), isNull);
  });

  for (final expired in [false, true]) {
    testWidgets(
      'oturum kapanırken depolama beklese de hesap paneli kapanır (401: $expired)',
      (tester) async {
        final deletion = Completer<void>();
        var deletionStarted = false;
        final container = await start(
          tester,
          stored: true,
          secureStorage: _ControlledStorage(() {
            deletionStarted = true;
            return deletion.future;
          }),
        );
        await tapTab(tester, 'Profil');
        await openProfileOption(tester, 'Hesap Bilgileri');
        final controller = container.read(authControllerProvider.notifier);
        api.rejectProfile = expired;
        final closing = expired
            ? expectLater(
                container.read(apiClientProvider).get('/auth/me'),
                throwsA(isA<DioException>()),
              )
            : controller.logout();
        try {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 650));
          await tester.pump();
          expect(deletionStarted, isTrue);
          expect(find.byType(ProfileSettingsSheet), findsNothing);
          expect(find.byType(ProfileContent), findsNothing);
          expect(find.text(api.profileEmail), findsNothing);
          expect(container.read(authRepositoryProvider).session, isNull);
          expect(
            await container.read(
              workFeedProvider(WorkFeed.openRequests).future,
            ),
            isEmpty,
          );
        } finally {
          deletion.complete();
          await tester.pumpAndSettle();
          await closing;
        }
        expect(loginButton, findsOneWidget);
        expect(await storage.read(key: _key), isNull);
      },
    );
  }

  for (final restoring in [false, true]) {
    testWidgets(
      'güvenli depolama hatası görünür ve oturum kapalı kalır (geri yükleme: $restoring)',
      (tester) async {
        api.rejectProfile = restoring;
        final container = await start(
          tester,
          stored: true,
          secureStorage: _ControlledStorage(
            () async => throw StateError('synthetic storage failure'),
          ),
        );
        if (!restoring) {
          await container.read(authControllerProvider.notifier).logout();
          await tester.pumpAndSettle();
        }
        expect(loginButton, findsOneWidget);
        expect(
          find.text('Kayıtlı oturum silinemedi. Lütfen tekrar giriş yapın.'),
          findsOneWidget,
        );
        expect(find.text('synthetic storage failure'), findsNothing);
        expect(container.read(authControllerProvider).status, AuthStatus.error);
        expect(container.read(authRepositoryProvider).session, isNull);
      },
    );
  }

  testWidgets('silme hatasından sonra yeniden başlatma eski oturumu açmaz', (
    tester,
  ) async {
    final deviceStorage = _ControlledStorage(
      () async => throw StateError('synthetic storage deletion failure'),
    );
    final first = await start(
      tester,
      stored: true,
      secureStorage: deviceStorage,
    );
    expect(first.read(authControllerProvider).status, AuthStatus.authenticated);
    await first.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    expect(first.read(authControllerProvider).status, AuthStatus.error);
    expect(
      await deviceStorage.read(key: _key),
      isNot(anyOf(isNull, api.token)),
    );

    final profilesBeforeRestart = api.profileCount;
    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    final restarted = await start(
      tester,
      reuseStorage: true,
      secureStorage: deviceStorage,
    );
    expect(
      restarted.read(authControllerProvider).status,
      AuthStatus.unauthenticated,
    );
    expect(restarted.read(authRepositoryProvider).session, isNull);
    expect(find.byType(AttendantHomeScreen), findsNothing);
    expect(loginButton, findsOneWidget);
    expect(api.profileCount, profilesBeforeRestart);
  });

  testWidgets('silme beklerken yeniden başlatma eski oturumu açmaz', (
    tester,
  ) async {
    final deleting = Completer<void>();
    final deletion = Completer<void>();
    final deviceStorage = _ControlledStorage(() {
      deleting.complete();
      return deletion.future;
    });
    final first = await start(
      tester,
      stored: true,
      secureStorage: deviceStorage,
    );
    final closing = first.read(authControllerProvider.notifier).logout();
    await tester.pump();
    expect(deleting.isCompleted, isTrue);
    expect(
      await deviceStorage.read(key: _key),
      isNot(anyOf(isNull, api.token)),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    final profilesBeforeRestart = api.profileCount;
    final restarted = await start(
      tester,
      reuseStorage: true,
      secureStorage: deviceStorage,
    );
    expect(
      restarted.read(authControllerProvider).status,
      AuthStatus.unauthenticated,
    );
    expect(api.profileCount, profilesBeforeRestart);
    deletion.complete();
    await closing;
  });

  testWidgets(
    'başarılı manuel giriş kapatma işaretini değiştirir ve yeni oturum geri yüklenir',
    (tester) async {
      final deviceStorage = _ControlledStorage(
        () async => throw StateError('synthetic storage deletion failure'),
      );
      final first = await start(
        tester,
        stored: true,
        secureStorage: deviceStorage,
      );
      await first.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(
        await deviceStorage.read(key: _key),
        isNot(anyOf(isNull, api.token)),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();
      final restarted = await start(
        tester,
        reuseStorage: true,
        secureStorage: deviceStorage,
      );
      expect(
        restarted.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );

      api = _Api(UniqueKey().toString())..profileName = 'Yeni Oturum';
      restarted.read(apiClientProvider).httpClientAdapter = api;
      await submit(tester);
      expect(
        restarted.read(authControllerProvider).authenticatedUser?.name,
        'Yeni Oturum',
      );
      expect(await deviceStorage.read(key: _key), api.token);

      await tester.pumpWidget(const SizedBox.shrink());
      restarted.dispose();
      final third = await start(
        tester,
        reuseStorage: true,
        secureStorage: deviceStorage,
      );
      expect(
        third.read(authControllerProvider).authenticatedUser?.name,
        'Yeni Oturum',
      );
      expect(api.loginCount, 1);
      expect(api.profileCount, 2);
    },
  );

  for (final deleteFails in [false, true]) {
    testWidgets(
      'işaret yazılamadığında token silme denenir (silme hatası: $deleteFails)',
      (tester) async {
        var deletionAttempts = 0;
        final deviceStorage = _ControlledStorage(
          () async {
            deletionAttempts++;
            if (deleteFails) {
              throw StateError('synthetic storage deletion failure');
            }
          },
          beforeWrite: () async =>
              throw StateError('synthetic storage write failure'),
        );
        final first = await start(
          tester,
          stored: true,
          secureStorage: deviceStorage,
        );
        await first.read(authControllerProvider.notifier).logout();
        await tester.pumpAndSettle();
        expect(deletionAttempts, 1);
        expect(first.read(authRepositoryProvider).session, isNull);
        expect(loginButton, findsOneWidget);
        if (deleteFails) {
          expect(first.read(authControllerProvider).status, AuthStatus.error);
          expect(
            find.text('Kayıtlı oturum silinemedi. Lütfen tekrar giriş yapın.'),
            findsOneWidget,
          );
          expect(await deviceStorage.read(key: _key), api.token);
        } else {
          expect(
            first.read(authControllerProvider).status,
            AuthStatus.unauthenticated,
          );
          expect(await deviceStorage.read(key: _key), isNull);
          final profilesBeforeRestart = api.profileCount;
          await tester.pumpWidget(const SizedBox.shrink());
          first.dispose();
          final restarted = await start(
            tester,
            reuseStorage: true,
            secureStorage: deviceStorage,
          );
          expect(
            restarted.read(authControllerProvider).status,
            AuthStatus.unauthenticated,
          );
          expect(api.profileCount, profilesBeforeRestart);
        }
      },
    );
  }

  testWidgets('eski oturumun gecikmiş 401 yanıtı sonraki hesabı kapatmaz', (
    tester,
  ) async {
    final container = await start(tester, stored: true);
    final pending = Completer<Object>();
    api.feeds['/requests/open'] = pending.future;
    final dio = container.read(apiClientProvider);
    final oldRequest = expectLater(
      dio.get('/requests/open'),
      throwsA(isA<DioException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    api = _Api(UniqueKey().toString())..profileName = 'İkinci Hesap';
    dio.httpClientAdapter = api;
    await submit(tester);
    pending.complete(401);
    await tester.pumpAndSettle();
    await oldRequest;
    expect(find.text('İkinci Hesap'), findsOneWidget);
    expect(loginButton, findsNothing);
    expect(
      container.read(authControllerProvider).status,
      AuthStatus.authenticated,
    );
    expect(await storage.read(key: _key), api.token);
  });

  testWidgets(
    'merkezi olmayan görevli dar ekranda profil seçeneklerine ulaşır',
    (tester) async {
      api.centerless = true;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await start(tester, stored: true);
      await tapTab(tester, 'Profil');
      expect(find.text('Ayşe Yılmaz'), findsOneWidget);
      expect(find.byIcon(Icons.account_balance_outlined), findsNothing);
      final scrollable = find.descendant(
        of: find.byType(ProfileContent),
        matching: find.byType(Scrollable),
      );
      final support = find.widgetWithText(ListTile, 'Yardım ve Destek');
      await tester.scrollUntilVisible(support, 180, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(support.hitTestable(), findsOneWidget);
      final account = find.widgetWithText(ListTile, 'Hesap Bilgileri');
      await tester.ensureVisible(account);
      await tester.pumpAndSettle();
      expect(account.hitTestable(), findsOneWidget);
      await tester.tap(account.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('ornek@eposta.com'), findsOneWidget);
      expect(find.text('Bağlı Merkez'), findsNothing);
      await closeProfileOption(tester);
      await openProfileOption(tester, 'Yardım ve Destek');
      expect(
        inProfileSheet(find.text('Sıkça Sorulan Sorular')),
        findsOneWidget,
      );
      await closeProfileOption(tester);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('profil ayarları yerel panelleri API çağrısı yapmadan açar', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'YardımAğı',
      packageName: 'yardim_agi',
      version: '4.2.7',
      buildNumber: '32',
      buildSignature: '',
    );
    await start(tester, stored: true);
    await tapTab(tester, 'Profil');
    final feeds = [...api.feedCalls];
    final profileCount = api.profileCount;
    final profile = find.byType(ProfileContent);
    final avatar = find.byType(CircleAvatar);
    final name = find.text('Ayşe Yılmaz');
    expect(tester.getSize(avatar), const Size(88, 88));
    expect(tester.getCenter(avatar).dx, tester.getCenter(name).dx);
    expect(
      tester.getBottomLeft(avatar).dy,
      lessThan(tester.getTopLeft(name).dy),
    );
    expect(
      find.descendant(of: profile, matching: find.text('Profil')),
      findsNothing,
    );
    expect(
      find.descendant(of: profile, matching: find.text('Ayarlar')),
      findsNothing,
    );
    expect(
      find.descendant(of: profile, matching: find.byType(Card)),
      findsOneWidget,
    );
    expect(
      tester
          .widgetList<ListTile>(
            find.descendant(of: profile, matching: find.byType(ListTile)),
          )
          .map((tile) => (tile.title! as Text).data),
      [
        'Hesap Bilgileri',
        'Bildirim Ayarları',
        'Dil',
        'Hakkında',
        'Yardım ve Destek',
      ],
    );
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Dil'),
        matching: find.text('Türkçe'),
      ),
      findsOneWidget,
    );
    for (final (label, expected) in [
      ('Hesap Bilgileri', 'ornek@eposta.com'),
      (
        'Bildirim Ayarları',
        'Uygulama içi bildirim hizmeti şu anda etkin değil.',
      ),
      ('Dil', 'Türkçe'),
      ('Hakkında', 'Afet ve Yardım Koordinasyon Platformu'),
      ('Yardım ve Destek', 'Sıkça Sorulan Sorular'),
    ]) {
      await openProfileOption(tester, label);
      expect(inProfileSheet(find.text(expected)), findsOneWidget);
      expect(
        inProfileSheet(find.text('Bu özellik yakında eklenecek.')),
        findsNothing,
      );
      expect(inProfileSheet(find.text('Yakında')), findsNothing);
      expect(inProfileSheet(find.text('Yakında.')), findsNothing);
      if (label == 'Hesap Bilgileri') {
        for (final value in [
          'Ayşe Yılmaz',
          'Saha görevlisi',
          'Ad Soyad',
          'Bağlı Merkez',
          'Dayanışma Merkezi',
        ]) {
          expect(inProfileSheet(find.text(value)), findsOneWidget);
        }
      }
      if (label == 'Dil') {
        expect(inProfileSheet(find.text('Uygulama Dili')), findsOneWidget);
        expect(
          inProfileSheet(
            find.text('Uygulama şu anda Türkçe dil desteği sunmaktadır.'),
          ),
          findsOneWidget,
        );
        final english = tester.widget<ListTile>(
          find.widgetWithText(ListTile, 'English'),
        );
        expect(english.enabled, isFalse);
        final selected = inProfileSheet(
          find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.selected == true,
          ),
        );
        expect(
          find.descendant(of: selected, matching: find.text('Türkçe')),
          findsOneWidget,
        );
      }
      if (label == 'Hakkında') {
        for (final value in [
          'YardımAğı',
          'Manisa Celal Bayar Üniversitesi',
          'Yazılım Mühendisliği',
          'Profesyonel Yazılım Mühendisliği Uygulamaları Projesi',
          'Sürüm 4.2.7',
        ]) {
          expect(inProfileSheet(find.text(value)), findsOneWidget);
        }
        expect(
          inProfileSheet(
            find.textContaining(
              'afet bölgelerindeki ihtiyaçların belirlenmesi',
            ),
          ),
          findsOneWidget,
        );
      }
      await closeProfileOption(tester);
    }
    expect(api.feedCalls, feeds);
    expect(api.profileCount, profileCount);
    expect(api.loginCount, 0);
    expect(await storage.read(key: _key), api.token);
  });

  testWidgets(
    'açık hesap paneli çıkışta kapanır ve sonraki hesabın verileri gösterilir',
    (tester) async {
      final container = await start(tester, stored: true);
      await tapTab(tester, 'Profil');
      await openProfileOption(tester, 'Hesap Bilgileri');
      for (final value in [
        'Ayşe Yılmaz',
        'ornek@eposta.com',
        'Saha görevlisi',
        'Dayanışma Merkezi',
      ]) {
        expect(inProfileSheet(find.text(value)), findsOneWidget);
      }

      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(loginButton, findsOneWidget);
      expect(find.byType(ProfileSettingsSheet), findsNothing);
      expect(find.text('ornek@eposta.com'), findsNothing);
      expect(await storage.read(key: _key), isNull);

      api = _Api(UniqueKey().toString())
        ..profileName = 'Deniz Yıldız'
        ..profileEmail = 'deniz@eposta.com'
        ..profileCenter = 'Kıyı Koordinasyon Merkezi'
        ..role = 'VOLUNTEER';
      container.read(apiClientProvider).httpClientAdapter = api;
      await submit(tester);
      await tapTab(tester, 'Profil');
      expect(find.text('Deniz Yıldız'), findsOneWidget);
      await openProfileOption(tester, 'Hesap Bilgileri');
      for (final value in [
        'Deniz Yıldız',
        'deniz@eposta.com',
        'Gönüllü',
        'Kıyı Koordinasyon Merkezi',
      ]) {
        expect(inProfileSheet(find.text(value)), findsOneWidget);
      }
      for (final value in [
        'Ayşe Yılmaz',
        'ornek@eposta.com',
        'Saha görevlisi',
        'Dayanışma Merkezi',
      ]) {
        expect(find.text(value), findsNothing);
      }
      expect(await storage.read(key: _key), api.token);
    },
  );

  for (final role in ['ATTENDANT', 'VOLUNTEER']) {
    testWidgets('$role bildirim ve açılır yardım içeriği rolüne uygundur', (
      tester,
    ) async {
      api.role = role;
      await start(tester, stored: true);
      await tapTab(tester, 'Profil');
      final feeds = [...api.feedCalls];
      final isAttendant = role == 'ATTENDANT';
      await openProfileOption(tester, 'Bildirim Ayarları');
      expect(
        inProfileSheet(
          find.text('Uygulama içi bildirim hizmeti şu anda etkin değil.'),
        ),
        findsOneWidget,
      );
      final controls = tester.widgetList<SwitchListTile>(
        inProfileSheet(find.byType(SwitchListTile)),
      );
      expect(controls.map((tile) => (tile.title! as Text).data), [
        isAttendant ? 'Talep durumu bildirimleri' : 'Görev bildirimleri',
        'Teslimat bildirimleri',
      ]);
      expect(
        controls.every(
          (control) => !control.value && control.onChanged == null,
        ),
        isTrue,
      );
      await closeProfileOption(tester);

      await openProfileOption(tester, 'Yardım ve Destek');
      const createRequest = 'Nasıl yardım talebi oluşturabilirim?';
      const availableTasks = 'Uygun görevleri nereden görebilirim?';
      expect(
        inProfileSheet(find.text(isAttendant ? availableTasks : createRequest)),
        findsNothing,
      );
      expect(
        inProfileSheet(find.text('Taleplerimin durumunu nasıl takip ederim?')),
        isAttendant ? findsOneWidget : findsNothing,
      );
      expect(
        inProfileSheet(find.text('Teslimat konumu nasıl belirlenir?')),
        isAttendant ? findsOneWidget : findsNothing,
      );
      expect(
        inProfileSheet(
          find.text('Bana atanan görevleri nereden takip ederim?'),
        ),
        isAttendant ? findsNothing : findsOneWidget,
      );
      expect(
        inProfileSheet(find.text('Hesap bilgilerimi nasıl güncellerim?')),
        findsOneWidget,
      );
      final question = inProfileSheet(
        find.text(isAttendant ? createRequest : availableTasks),
      );
      final answer = inProfileSheet(
        find.text(
          isAttendant
              ? 'Yeni Talep sekmesinden ihtiyaçları, teslimat konumunu ve talep detaylarını girerek yardım talebi oluşturabilirsiniz.'
              : 'Görevler ekranındaki Uygun Görevler sekmesinde listelenen görevleri inceleyebilirsiniz.',
        ),
      );
      expect(answer, findsNothing);
      await tester.tap(question);
      await tester.pumpAndSettle();
      expect(answer, findsOneWidget);
      await tester.tap(question);
      await tester.pumpAndSettle();
      expect(answer, findsNothing);
      await closeProfileOption(tester);
      expect(api.feedCalls, feeds);
    });
  }

  testWidgets('görevli açık talepleri ve kendi taleplerini görüntüler', (
    tester,
  ) async {
    api.feeds['/requests/open'] = [
      {
        'id': 16,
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
    expect(
      find.descendant(
        of: summaryCard(RequestListShortcut.open),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(NavigationDestination, 'Görevler'),
      findsNothing,
    );
    await tapTab(tester, 'Yeni Talep');
    expect(find.text('Hangi yardımlara ihtiyaç var?'), findsOneWidget);
    await tapTab(tester, 'Talepler');
    expect(find.text('Atatürk Caddesi'), findsOneWidget);
    expect(find.text('Yüksek'), findsOneWidget);
    expect(find.text('Su · 4 litre'), findsOneWidget);
    expect(find.textContaining('Oluşturulma:'), findsOneWidget);
    await tester.tap(myRequestsTab);
    await tester.pumpAndSettle();
    expect(find.text('Gösterilecek talep yok.'), findsOneWidget);
    expect(api.feedCalls, contains('/requests/mine'));
    container.read(appRouterProvider).go('/tasks');
    await tester.pumpAndSettle();
    expect(find.byType(AttendantHomeScreen), findsOneWidget);
    expect(
      api.feedCalls,
      everyElement(anyOf('/categories', startsWith('/requests/'))),
    );
  });

  testWidgets('gönüllü görevleri görür ve talep rotasına giremez', (
    tester,
  ) async {
    api.role = 'VOLUNTEER';
    api.feeds['/tasks/available'] = [
      {
        ..._availableTask(17, 'CRITICAL'),
        'center_name': 'Alım Merkezi',
        'address': 'Teslimat Mahallesi',
        'contact_name': 'Gizli kişi',
        'contact_phone': 'Gizli telefon',
      },
    ];
    api.feeds['/tasks/mine'] = 500;
    final container = await start(tester, stored: true);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('Uygun Görevler')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    await tapTab(tester, 'Görevler');
    expect(find.text('Merkez: Alım Merkezi'), findsOneWidget);
    expect(find.text('Teslimat Mahallesi'), findsOneWidget);
    expect(find.textContaining('Gizli'), findsNothing);
    await tester.tap(personalTaskTab);
    await tester.pumpAndSettle();
    expect(find.text('Liste yüklenemedi.'), findsOneWidget);
    api.feeds['/tasks/mine'] = [];
    await tester.tap(find.text('Tekrar Dene'));
    await tester.pumpAndSettle();
    expect(find.text('Gösterilecek görev yok.'), findsOneWidget);
    container.read(appRouterProvider).go('/requests');
    await tester.pumpAndSettle();
    expect(find.byType(VolunteerHomeScreen), findsOneWidget);
    container.read(appRouterProvider).go('/requests/17');
    await tester.pumpAndSettle();
    expect(find.byType(VolunteerHomeScreen), findsOneWidget);
    expect(find.byType(RequestDetailScreen), findsNothing);
    container.read(appRouterProvider).go('/delivery-confirmation');
    await tester.pumpAndSettle();
    expect(find.byType(VolunteerHomeScreen), findsOneWidget);
    expect(find.byType(DeliveryConfirmationScannerScreen), findsNothing);
    container.read(appRouterProvider).go('/new-request');
    await tester.pumpAndSettle();
    expect(find.text('Görevleri Gör'), findsOneWidget);
    expect(find.text('Talebi Oluştur'), findsNothing);
    await tapTab(tester, 'Profil');
    expect(find.text('Gönüllü'), findsOneWidget);
    expect(find.byType(ProfileContent), findsOneWidget);
    expect(api.feedCalls, everyElement(startsWith('/tasks/')));
  });

  testWidgets(
    'genel QR akışı JWT ile inceler, yalnız açık onaydan sonra teslimat kimliğini gönderir',
    (tester) async {
      const token = 'synthetic_integration_dropoff';
      const requestId = 17;
      const deliveryId = 724;
      const detailPath = '/requests/$requestId';
      final detail = {
        'id': requestId,
        'delivery_id': deliveryId,
        'status': 'IN_TRANSIT',
        'delivery_status': 'IN_TRANSIT',
        'urgency': 'HIGH',
      };
      api.feeds[detailPath] = detail;
      api.onDeliveryQrRequest = (options) {
        if (options.path == '/deliveries/inspect-token') {
          return {
            'request_id': requestId,
            'delivery_id': deliveryId,
            'purpose': 'DROPOFF',
            'is_usable': true,
            'delivery_status': 'IN_TRANSIT',
            'address': 'Test teslimat adresi',
          };
        }
        api.feeds[detailPath] = {
          ...detail,
          'status': 'DELIVERED',
          'delivery_status': 'DELIVERED',
        };
        return {
          'delivery_id': deliveryId,
          'capa': 'atilamadi',
          'block_index': 7,
          'block_hash': 'ab' * 32,
          'tx_hash': null,
        };
      };
      ValueChanged<String>? scan;
      final container = await start(
        tester,
        stored: true,
        qrCamera: (callback) {
          scan = callback;
          return const SizedBox();
        },
      );
      for (final feed in [WorkFeed.openRequests, WorkFeed.myRequests]) {
        final subscription = container.listen(
          workFeedProvider(feed),
          (_, _) {},
        );
        addTearDown(subscription.close);
      }
      final open = find.text('Teslimat QR Kodunu Okut');
      await tester.scrollUntilVisible(open, 140);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byType(DeliveryConfirmationScannerScreen), findsOneWidget);
      scan!(token);
      scan!(token);
      await tester.pumpAndSettle();
      expect(find.text('Teslimat Önizlemesi'), findsOneWidget);
      expect(api.deliveryQrRequests, hasLength(1));
      expect(api.deliveryQrRequests.single.$1, '/deliveries/inspect-token');
      expect(api.deliveryQrRequests.single.$2, {'token': token});
      final feedCounts = {
        for (final path in ['/requests/open', '/requests/mine'])
          path: api.feedCalls.where((call) => call == path).length,
      };
      final router = container.read(appRouterProvider);
      expect(
        router.routeInformationProvider.value.uri.toString(),
        isNot(contains(token)),
      );
      await tester.tap(find.text('Teslimatı Onayla'));
      await tester.pumpAndSettle();
      expect(api.deliveryQrRequests, hasLength(2));
      expect(api.deliveryQrRequests.last.$1, '/deliveries/confirm');
      expect(api.deliveryQrRequests.last.$2, {
        'token': token,
        'delivery_id': deliveryId,
      });
      for (final entry in feedCounts.entries) {
        expect(
          api.feedCalls.where((path) => path == entry.key).length,
          greaterThan(entry.value),
        );
      }
      expect(find.text('Teslimat Tamamlandı'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(
          'Ethereum çapası kaydedilemedi. Sunucu yerel blok kaydı bildirdi.',
        ),
        130,
      );
      expect(
        find.text(
          'Ethereum çapası kaydedilemedi. Sunucu yerel blok kaydı bildirdi.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Talep Detayına Dön'));
      await tester.pumpAndSettle();
      expect(find.text('Talep #$requestId'), findsOneWidget);
      expect(find.text('Teslimatı Doğrula'), findsNothing);
      expect(api.feedCalls, contains(detailPath));
    },
  );

  testWidgets(
    'QR incelemesindeki 401 mevcut oturumu temizler ve girişe döner',
    (tester) async {
      api.onDeliveryQrRequest = (_) => (401, 'Expired session');
      ValueChanged<String>? scan;
      final container = await start(
        tester,
        stored: true,
        qrCamera: (callback) {
          scan = callback;
          return const SizedBox();
        },
      );
      container.read(appRouterProvider).go('/delivery-confirmation');
      await tester.pumpAndSettle();
      scan!('synthetic_integration_dropoff');
      await tester.pumpAndSettle();
      expect(find.byType(DeliveryConfirmationScannerScreen), findsNothing);
      expect(loginButton, findsOneWidget);
      expect(await storage.read(key: _key), isNull);
      expect(api.deliveryQrRequests.map((request) => request.$1), [
        '/deliveries/inspect-token',
      ]);
    },
  );

  testWidgets(
    'QR önizlemesinden sonra talep durumu değişirse eski onay callback’i POST göndermez',
    (tester) async {
      const requestId = 24;
      const path = '/requests/$requestId';
      const token = 'synthetic_state_change_dropoff';
      final current = {
        'id': requestId,
        'urgency': 'HIGH',
        'status': 'IN_TRANSIT',
        'delivery_id': 724,
        'delivery_status': 'IN_TRANSIT',
      };
      api.feeds[path] = current;
      api.onDeliveryQrRequest = (options) {
        expectSync(options.path, '/deliveries/inspect-token');
        return {
          'delivery_id': 724,
          'request_id': requestId,
          'purpose': 'DROPOFF',
          'is_usable': true,
          'delivery_status': 'IN_TRANSIT',
        };
      };
      ValueChanged<String>? scan;
      final container = await start(
        tester,
        stored: true,
        qrCamera: (callback) {
          scan = callback;
          return const SizedBox();
        },
      );
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      final open = find.widgetWithText(FilledButton, 'Teslimatı Doğrula');
      await tester.scrollUntilVisible(open, 140);
      await tester.tap(open);
      await tester.pumpAndSettle();
      scan!(token);
      await tester.pumpAndSettle();
      expect(find.text('Teslimat Önizlemesi'), findsOneWidget);
      final staleConfirm = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Teslimatı Onayla'),
          )
          .onPressed!;
      api.feeds[path] = {
        ...current,
        'status': 'DELIVERED',
        'delivery_status': 'DELIVERED',
      };
      final updated = container.refresh(
        requestDetailProvider(requestId).future,
      );
      await tester.pumpAndSettle();
      expect((await updated)?.status, RequestStatus.delivered);
      expect(find.text('Teslimatı Onayla'), findsNothing);
      staleConfirm();
      await tester.pumpAndSettle();
      expect(api.deliveryQrRequests.map((request) => request.$1), [
        '/deliveries/inspect-token',
      ]);
      expect(find.text('Teslimat Tamamlandı'), findsNothing);
    },
  );

  testWidgets(
    'talep detayındaki onay zaman aşımında talep yenilenir ve POST tekrarlanmaz',
    (tester) async {
      const token = 'synthetic_timeout_dropoff';
      const detailPath = '/requests/17';
      final detail = {
        'id': 17,
        'delivery_id': 724,
        'status': 'IN_TRANSIT',
        'delivery_status': 'IN_TRANSIT',
        'urgency': 'HIGH',
      };
      api.feeds[detailPath] = detail;
      api.onDeliveryQrRequest = (options) {
        if (options.path == '/deliveries/inspect-token') {
          return {
            'request_id': 17,
            'delivery_id': 724,
            'purpose': 'DROPOFF',
            'is_usable': true,
            'delivery_status': 'IN_TRANSIT',
          };
        }
        api.feeds[detailPath] = {
          ...detail,
          'status': 'DELIVERED',
          'delivery_status': 'DELIVERED',
        };
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      ValueChanged<String>? scan;
      final container = await start(
        tester,
        stored: true,
        qrCamera: (callback) {
          scan = callback;
          return const SizedBox();
        },
      );
      container.read(appRouterProvider).go(detailPath);
      await tester.pumpAndSettle();
      final action = find.widgetWithText(FilledButton, 'Teslimatı Doğrula');
      await tester.tap(action);
      await tester.pumpAndSettle();
      scan!(token);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Teslimatı Onayla'));
      await tester.pumpAndSettle();
      expect(find.text('Teslimat Tamamlandı'), findsNothing);
      expect(
        find.textContaining('Teslimat sonucu doğrulanamadı.'),
        findsOneWidget,
      );
      expect(api.deliveryQrRequests.map((request) => request.$1), [
        '/deliveries/inspect-token',
        '/deliveries/confirm',
      ]);
      expect(api.deliveryQrRequests.last.$2, {
        'token': token,
        'delivery_id': 724,
      });
      await tester.tap(find.text('Teslimat Durumunu Kontrol Et'));
      await tester.pumpAndSettle();
      expect(find.text('Talep #17'), findsOneWidget);
      expect(action, findsNothing);
      expect(api.feedCalls.where((path) => path == detailPath), hasLength(2));
      expect(api.deliveryQrRequests, hasLength(2));
    },
  );

  testWidgets('görevli gönüllü listesi bağlantısıyla görev verisi alamaz', (
    tester,
  ) async {
    final container = await start(tester, stored: true);
    container.read(appRouterProvider).go('/tasks?view=mine');
    await tester.pumpAndSettle();
    expect(find.byType(AttendantHomeScreen), findsOneWidget);
    expect(availableTaskTab, findsNothing);
    expect(personalTaskTab, findsNothing);
    expect(api.taskCalls, isEmpty);
  });

  final volunteerDetail = find.byType(VolunteerTaskDetailScreen);
  final pageClaimButton = find.descendant(
    of: volunteerDetail,
    matching: find.byType(FilledButton),
  );
  final dialogClaim = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(FilledButton, 'Görevi Üstlen'),
  );

  void claimFixture({bool coordinates = false}) {
    api.role = 'VOLUNTEER';
    api.feeds['/tasks/available'] = [
      {
        ..._availableTask(14, 'HIGH'),
        'distance_km': 1.365,
        if (!coordinates) ...{'latitude': null, 'longitude': null},
      },
    ];
  }

  Future<void> openVolunteerDetail(WidgetTester tester) async {
    await tapTab(tester, 'Görevler');
    final card = find.byType(VolunteerTaskCard).first;
    final id = tester.widget<VolunteerTaskCard>(card).task.requestId;
    await tester.tap(find.descendant(of: card, matching: find.text('#TA-$id')));
    await tester.pumpAndSettle();
    expect(volunteerDetail, findsOneWidget);
  }

  Future<void> showClaimDialog(WidgetTester tester) async {
    await tester.tap(pageClaimButton);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  testWidgets(
    'görev detayı merkez kimliğini, iki harita noktasını ve yardım kalemlerini kullanır',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 1150);
      addTearDown(tester.view.reset);
      claimFixture(coordinates: true);
      api.feeds['/centers'] = [
        {
          'id': 114,
          'name': 'Farklı merkez',
          'address': 'Yanlış merkez adresi',
          'latitude': 39.0,
          'longitude': 27.0,
        },
        {
          'id': 9,
          'name': 'Kuzey Dayanışma Merkezi',
          'address': 'Atatürk Caddesi No: 8',
          'latitude': 36.21,
          'longitude': 36.17,
        },
      ];
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      for (final label in [
        'Görev Detayı',
        '#TA-14',
        '8 kişi',
        'Yüksek',
        'Atatürk Caddesi No: 8',
        '1,365\u00a0km · Kuş uçuşu',
        'Yardım İhtiyaçları',
        'Su',
        '5 litre',
        'Battaniye',
        '2 adet',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      expect(map.options.initialCameraFit, isNotNull);
      expect(map.options.onTap, isNull);
      expect(
        tester
            .widget<MarkerLayer>(find.byType(MarkerLayer))
            .markers
            .map((marker) => marker.point),
        [const LatLng(36.21, 36.17), const LatLng(36.2, 36.16)],
      );
      expect(find.text('Yanlış merkez adresi'), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      expect(api.feedCalls.where((path) => path == '/centers'), hasLength(1));
      expect(
        api.feedCalls.where((path) => path.startsWith('/requests/')),
        isEmpty,
      );
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      expect(find.byType(VolunteerTaskCard), findsOneWidget);
    },
  );

  testWidgets(
    'merkez ve koordinat yüklenemese de görev ve üstlenme erişilebilir',
    (tester) async {
      claimFixture();
      api.feeds['/centers'] = 500;
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      expect(find.text('Merkez adresi bulunamadı.'), findsOneWidget);
      expect(
        find.text('Haritada gösterilebilecek konum bulunamadı.'),
        findsOneWidget,
      );
      expect(find.byType(FlutterMap), findsNothing);
      expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNotNull);
      final retry = find.text('Merkez bilgilerini tekrar yükle');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(api.feedCalls.where((path) => path == '/centers'), hasLength(2));
    },
  );

  testWidgets(
    'onaydan sonra tek POST gerçek talep kimliğini kullanır ve güncel teslimatı açar',
    (tester) async {
      claimFixture();
      final response = Completer<Object>();
      api.onClaim = (_) => response.future;
      final container = await start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      expect(
        find.textContaining('Yardım paketini belirtilen merkezden'),
        findsOneWidget,
      );
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(api.claimRequests, isEmpty);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Görev üstleniliyor…'), findsOneWidget);
      expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
      expect(
        await container.read(volunteerClaimProvider.notifier).claim(14),
        isNull,
      );
      expect(api.claimRequests, [14]);
      final beforeRefresh = api.taskCalls.length;
      api.feeds['/tasks/available'] = [];
      api.feeds['/tasks/mine'] = [
        {..._personalTask(14, 'ASSIGNED'), 'id': 123},
      ];
      response.complete({'delivery_id': 123});
      await tester.pumpAndSettle();
      expect(find.text('Görev başarıyla üstlenildi.'), findsOneWidget);
      expect(tester.widget<WorkListTab>(personalTaskTab).selected, isTrue);
      expect(find.text('Uygun Görevler (0)'), findsOneWidget);
      expect(find.text('Görev üstlenildi'), findsOneWidget);
      final card = tester.widget<VolunteerTaskCard>(
        find.byType(VolunteerTaskCard),
      );
      expect(card.task.requestId, 14);
      expect(card.task.deliveryId, 123);
      expect(card.onTap, isNotNull);
      expect(container.read(volunteerClaimProvider).deliveryId, 123);
      expect(
        api.taskCalls.skip(beforeRefresh),
        containsAll(['/tasks/available', '/tasks/mine']),
      );
      await tapTab(tester, 'Ana Sayfa');
      expect(find.text('Aktif Görevim'), findsOneWidget);
      expect(find.byType(VolunteerTaskPreview), findsNothing);
    },
  );

  testWidgets('aktif görev bilgisi doğrulanmadan yeni görev üstlenilemez', (
    tester,
  ) async {
    claimFixture();
    api.feeds['/tasks/mine'] = 500;
    await start(tester, stored: true);
    await openVolunteerDetail(tester);
    expect(find.text('Aktif görev bilgisi yüklenemedi.'), findsOneWidget);
    expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
    api.feeds['/tasks/mine'] = [_personalTask(18, 'PREPARING')];
    await tester.tap(find.text('Aktif görevleri tekrar yükle'));
    await tester.pumpAndSettle();
    expect(find.text(activeVolunteerTaskMessage), findsOneWidget);
    expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
    expect(api.claimRequests, isEmpty);
  });

  testWidgets(
    'çakışma iki görev akışını yeniler ve artık uygun olmayan görevi kilitler',
    (tester) async {
      claimFixture();
      api.onClaim = (_) {
        api.feeds['/tasks/available'] = [];
        return (
          409,
          'Görev üstlenilemez: talep ASSIGNED durumunda (başka gönüllü almış olabilir)',
        );
      };
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      final before = api.taskCalls.length;
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(find.text(VolunteerClaimIssue.conflict.message), findsOneWidget);
      expect(
        find.text('Bu görev artık uygun görevler arasında değil.'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
      expect(
        api.taskCalls.skip(before),
        unorderedEquals(['/tasks/available', '/tasks/mine']),
      );
    },
  );

  testWidgets(
    'zaman aşımında POST tekrarı engellenir ve doğrulama mevcut teslimatı bulur',
    (tester) async {
      claimFixture();
      api.onClaim = (options) {
        api.feeds['/tasks/mine'] = 500;
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(find.text(VolunteerClaimIssue.timeout.message), findsOneWidget);
      expect(find.text('Güncel görev durumu doğrulanamadı.'), findsOneWidget);
      expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
      api.feeds['/tasks/available'] = [];
      api.feeds['/tasks/mine'] = [
        {..._personalTask(14, 'ASSIGNED'), 'id': 98},
      ];
      await tester.tap(find.text('Görev durumunu yeniden kontrol et'));
      await tester.pumpAndSettle();
      expect(api.claimRequests, [14]);
      expect(tester.widget<WorkListTab>(personalTaskTab).selected, isTrue);
      expect(
        tester
            .widget<VolunteerTaskCard>(find.byType(VolunteerTaskCard))
            .task
            .deliveryId,
        98,
      );
    },
  );

  testWidgets(
    'üstlenme zaman aşımında uygun liste 503 olsa da teslimat doğrulanır',
    (tester) async {
      claimFixture();
      api.onClaim = (options) {
        api.feeds['/tasks/available'] = 503;
        api.feeds['/tasks/mine'] = [
          {..._personalTask(14, 'ASSIGNED'), 'id': 98},
        ];
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      final before = api.taskCalls.length;
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(
        api.taskCalls.skip(before),
        containsAll(['/tasks/available', '/tasks/mine']),
      );
      expect(api.claimRequests, [14]);
      expect(tester.widget<WorkListTab>(personalTaskTab).selected, isTrue);
      final task = tester
          .widget<VolunteerTaskCard>(find.byType(VolunteerTaskCard))
          .task;
      expect((task.requestId, task.deliveryId), (14, 98));
    },
  );

  for (final (label, records) in [
    ('farklı talep', [_personalTask(15, 'ASSIGNED')]),
    (
      'geçersiz teslimat',
      [
        {..._personalTask(14, 'ASSIGNED'), 'id': 0},
      ],
    ),
    (
      'çelişkili teslimatlar',
      [
        {..._personalTask(14, 'ASSIGNED'), 'id': 98},
        {..._personalTask(14, 'ASSIGNED'), 'id': 99},
      ],
    ),
  ]) {
    testWidgets('üstlenme zaman aşımında $label başarı sayılmaz', (
      tester,
    ) async {
      claimFixture();
      api.onClaim = (options) {
        api.feeds['/tasks/mine'] = records;
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(volunteerDetail, findsOneWidget);
      expect(find.text('Görev başarıyla üstlenildi.'), findsNothing);
      expect(api.claimRequests, [14]);
    });
  }

  testWidgets('üstlenme doğrulamasının eski yanıtı yeni oturuma taşınmaz', (
    tester,
  ) async {
    claimFixture();
    final pending = Completer<Object>();
    final oldApi = api;
    api.onClaim = (options) {
      oldApi.feeds['/tasks/mine'] = pending.future;
      return DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
      );
    };
    final container = await start(tester, stored: true);
    await openVolunteerDetail(tester);
    await showClaimDialog(tester);
    final reads = oldApi.taskCalls.length;
    await tester.tap(dialogClaim);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(oldApi.taskCalls.skip(reads), contains('/tasks/mine'));
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    api = _Api(UniqueKey().toString())..role = 'VOLUNTEER';
    container.read(apiClientProvider).httpClientAdapter = api;
    await submit(tester);
    pending.complete([
      {..._personalTask(14, 'ASSIGNED'), 'id': 98},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Görev başarıyla üstlenildi.'), findsNothing);
    expect(volunteerDetail, findsNothing);
    expect(oldApi.claimRequests, [14]);
    expect(api.claimRequests, isEmpty);
  });

  for (final (label, activeRecords) in <(String, List<Object?>)>[
    ('bireysel durum bilinmiyor', [_personalTask(16, 'UNRECOGNIZED')]),
    (
      'bireysel durum eksik',
      [
        {..._personalTask(16, 'ASSIGNED'), 'status': null},
      ],
    ),
    ('aktif listede terminal durum var', [_personalTask(16, 'DELIVERED')]),
    (
      'geçerli ve bozuk kayıt birlikte',
      [
        _personalTask(16, 'ASSIGNED'),
        {..._personalTask(17, 'IN_TRANSIT'), 'id': '107'},
      ],
    ),
  ]) {
    testWidgets('üstlenme öncesi $label ise aktif liste güvenilir sayılmaz', (
      tester,
    ) async {
      claimFixture();
      api.feeds['/tasks/mine'] = activeRecords;
      final container = await start(tester, stored: true);
      await openVolunteerDetail(tester);
      expect(
        container
            .read(volunteerTasksProvider(VolunteerTaskFeed.active))
            .hasError,
        isTrue,
      );
      expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
      expect(
        await container.read(volunteerClaimProvider.notifier).claim(14),
        isNull,
      );
      expect(api.claimRequests, isEmpty);
    });
  }

  testWidgets(
    'üstlenme zaman aşımında doğru kayıt yanındaki ikinci aktif teslimat başarı sayılmaz',
    (tester) async {
      claimFixture();
      api.onClaim = (options) {
        api.feeds['/tasks/mine'] = [
          {..._personalTask(14, 'ASSIGNED'), 'id': 98},
          _personalTask(15, 'IN_TRANSIT'),
        ];
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(volunteerDetail, findsOneWidget);
      expect(find.text('Güncel görev durumu doğrulanamadı.'), findsOneWidget);
      expect(find.text('Görev başarıyla üstlenildi.'), findsNothing);
      expect(api.claimRequests, [14]);
    },
  );

  testWidgets('bozuk kalem içeren uygun görev listesi üstlenmeye izin vermez', (
    tester,
  ) async {
    claimFixture();
    final container = await start(tester, stored: true);
    await openVolunteerDetail(tester);
    final provider = volunteerTasksProvider(VolunteerTaskFeed.available);
    api.feeds['/tasks/available'] = [
      _availableTask(14, 'HIGH'),
      {
        ..._availableTask(15, 'LOW'),
        'items': [
          {'name': 'Su', 'quantity': '2'},
        ],
      },
    ];
    final rejection = expectLater(
      container.refresh(provider.future),
      throwsFormatException,
    );
    await tester.pumpAndSettle();
    await rejection;
    expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
    expect(
      await container.read(volunteerClaimProvider.notifier).claim(14),
      isNull,
    );
    expect(api.claimRequests, isEmpty);
  });

  for (final (status, detail, issue) in [
    (403, 'private server data', VolunteerClaimIssue.forbidden),
    (409, 'Stok yetersiz: private server data', VolunteerClaimIssue.stock),
    (500, 'private server data', VolunteerClaimIssue.server),
    (0, 'private server data', VolunteerClaimIssue.connection),
  ]) {
    testWidgets('üstlenme hatası Türkçe ve güvenli gösterilir ($issue)', (
      tester,
    ) async {
      claimFixture();
      api.onClaim = (options) => status == 0
          ? DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              message: detail,
            )
          : (status, detail);
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(find.text(issue.message), findsOneWidget);
      expect(find.textContaining('private server data'), findsNothing);
      expect(api.claimRequests, [14]);
    });
  }

  testWidgets('üstlenme sırasında 401 mevcut oturumu kapatır', (tester) async {
    claimFixture();
    api.onClaim = (_) => (401, 'Geçersiz oturum');
    await start(tester, stored: true);
    await openVolunteerDetail(tester);
    await showClaimDialog(tester);
    await tester.tap(dialogClaim);
    await tester.pumpAndSettle();
    expect(volunteerDetail, findsNothing);
    expect(loginButton, findsOneWidget);
    expect(find.text(VolunteerClaimIssue.session.message), findsOneWidget);
    expect(await storage.read(key: _key), isNull);
  });

  for (final role in ['ATTENDANT', 'ADMIN', 'SIGNED_OUT']) {
    testWidgets('$role gönüllü görev detayına erişemez', (tester) async {
      api.role = role;
      final container = await start(tester, stored: role != 'SIGNED_OUT');
      container.read(appRouterProvider).go('/tasks/14');
      await tester.pumpAndSettle();
      expect(volunteerDetail, findsNothing);
      expect(api.taskCalls, isEmpty);
      expect(api.feedCalls, isNot(contains('/centers')));
    });
  }

  testWidgets(
    'detay açılışta listede görünen eski görev ve aktif görev verisini tazeler',
    (tester) async {
      claimFixture();
      await start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      expect(find.text('Güney Mahallesi'), findsOneWidget);
      api.feeds['/tasks/available'] = [
        {
          ..._availableTask(14, 'HIGH'),
          'address': 'Güncellenen teslimat adresi',
          'latitude': null,
        },
      ];
      api.feeds['/tasks/mine'] = [_personalTask(18, 'IN_TRANSIT')];
      await tester.tap(find.byType(VolunteerTaskCard));
      await tester.pumpAndSettle();
      expect(find.text('Güncellenen teslimat adresi'), findsNWidgets(2));
      expect(find.text('Güney Mahallesi'), findsNothing);
      expect(find.text(activeVolunteerTaskMessage), findsOneWidget);
      expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
    },
  );

  testWidgets(
    'dar görev detayında uzun kalemler kaydırılır ve işlem düğmesi güvenli alanda sabit kalır',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      final inset = defaultTargetPlatform == TargetPlatform.iOS ? 34.0 : 24.0;
      tester.view.padding = FakeViewPadding(top: 44, bottom: inset);
      tester.view.viewPadding = tester.view.padding;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      claimFixture();
      api.feeds['/tasks/available'] = [
        {
          ..._availableTask(14, 'HIGH'),
          'latitude': null,
          'longitude': null,
          'items': [
            for (var index = 1; index <= 12; index++)
              {
                'code': 'HYGIENE',
                'name':
                    'Uzun isimli hijyen ve kişisel bakım malzemeleri $index',
                'quantity': index,
                'unit': 'paket',
              },
          ],
        },
      ];
      await start(tester, stored: true);
      await openVolunteerDetail(tester);
      final initialButton = tester.getRect(pageClaimButton);
      expect(initialButton.bottom, lessThanOrEqualTo(700 - inset));
      final lastItem = find.text(
        'Uzun isimli hijyen ve kişisel bakım malzemeleri 12',
      );
      await tester.ensureVisible(lastItem);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(lastItem).dy, lessThan(initialButton.top));
      expect(tester.getRect(pageClaimButton), initialButton);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  Future<void> pickTaskFilters(
    WidgetTester tester,
    List<String> options, {
    bool active = false,
  }) async {
    await tester.tap(
      find.byTooltip(
        active ? 'Görev filtreleri, etkin filtreler var' : 'Görev filtreleri',
      ),
    );
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.textContaining('50 talep')),
      findsNothing,
    );
    for (final label in [...options, 'Filtreleri Uygula']) {
      final control = find.descendant(of: sheet, matching: find.text(label));
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }
  }

  final personalDetail = find.byType(VolunteerPersonalTaskDetailScreen);
  final scanPickup = find.widgetWithText(FilledButton, 'Paket QR Kodunu Okut');
  final showDropoff = find.widgetWithText(
    FilledButton,
    'Teslimat QR Kodunu Göster',
  );
  final leaveAction = find.descendant(
    of: personalDetail,
    matching: find.widgetWithText(OutlinedButton, 'Görevi Bırak'),
  );
  final leaveDialog = find.byType(AlertDialog);
  final leaveConfirm = find.descendant(
    of: leaveDialog,
    matching: find.widgetWithText(OutlinedButton, 'Görevi Bırak'),
  );
  final leaveReason = find.descendant(
    of: leaveDialog,
    matching: find.byType(TextFormField),
  );

  Map<String, dynamic> personalDelivery(String status) => {
    ..._personalTask(
      24,
      status,
      deliveredAt: status == 'DELIVERED' ? DateTime.utc(2026, 3, 8, 12) : null,
    ),
    'id': 724,
    if (status != 'ASSIGNED') 'prepared_at': '2026-03-08T10:00:00Z',
    if (status == 'DELIVERED' || status == 'IN_TRANSIT')
      'picked_up_at': '2026-03-08T11:00:00Z',
    if (status == 'CANCELLED') ...{
      'cancelled_at': '2026-03-08T10:30:00Z',
      'cancel_reason': 'Araç arızalandı',
    },
  };

  void personalFixture(String status) {
    api.role = 'VOLUNTEER';
    api.feeds['/tasks/mine'] = status == 'DELIVERED' || status == 'CANCELLED'
        ? []
        : [personalDelivery(status)];
    api.feeds['/tasks/mine?active_only=false'] = [personalDelivery(status)];
  }

  for (final (path, prepare, perform, writes, onSuccess)
      in <
        (
          String,
          VoidCallback,
          Future<Object?> Function(ProviderContainer),
          int Function(_Api),
          Map<String, Object>,
        )
      >[
        (
          '/requests',
          () => api.role = 'ATTENDANT',
          (container) => container
              .read(requestSubmissionProvider.notifier)
              .submit(
                const RequestDraft(
                  latitude: 36.2,
                  longitude: 36.16,
                  quantities: {'WATER': 1},
                  people: 1,
                  urgency: RequestUrgency.high,
                  address: 'Test adresi',
                  description: null,
                ),
              ),
          (client) => client.submissions.length,
          {'request_id': 42},
        ),
        (
          '/tasks/24/claim',
          () {
            api.role = 'VOLUNTEER';
            api.feeds['/tasks/available'] = [_availableTask(24, 'HIGH')];
            api.feeds['/tasks/mine'] = [];
          },
          (container) =>
              container.read(volunteerClaimProvider.notifier).claim(24),
          (client) => client.claimRequests.length,
          {'delivery_id': 724},
        ),
        (
          '/deliveries/724/cancel',
          () => personalFixture('ASSIGNED'),
          (container) => container
              .read(volunteerLeaveProvider.notifier)
              .leave(724, 'Test nedeni'),
          (client) => client.leaveRequests.length,
          {'ok': true},
        ),
      ]) {
    void respond(_Api client, [Future<Object>? pending]) {
      final reply = pending ?? Future<Object>.value(onSuccess);
      client.creationResponse = reply;
      client.onClaim = (_) => reply;
      client.onLeave = (_) => reply;
    }

    testWidgets('oturum değişince bekleyen $path POST isteği gönderilmez', (
      tester,
    ) async {
      prepare();
      final container = await start(tester, stored: true);
      final dio = container.read(apiClientProvider);
      final reached = Completer<void>();
      final release = Completer<void>();
      dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.method == 'POST' && options.path == path) {
              reached.complete();
              await release.future;
            }
            handler.next(options);
          },
        ),
      );
      final previous = api;
      final old = perform(container);
      await tester.pumpAndSettle();
      expect(reached.isCompleted, isTrue);
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      api = _Api(UniqueKey().toString())..profileName = 'Sonraki Hesap';
      prepare();
      respond(api);
      dio.httpClientAdapter = api;
      await submit(tester);
      release.complete();
      await tester.pumpAndSettle();
      expect(writes(previous), 0);
      expect(writes(api), 0);
      expect(await old, isNull);
      expect(
        container.read(authControllerProvider).user?.name,
        'Sonraki Hesap',
      );
    });

    for (final unauthorized in [false, true]) {
      testWidgets(
        'gönderilmiş $path POST yanıtı çıkıştan sonra yeni oturumu güncellemez (401: $unauthorized)',
        (tester) async {
          prepare();
          final pending = Completer<Object>();
          final previous = api;
          respond(previous, pending.future);
          final container = await start(tester, stored: true);
          final old = perform(container);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(writes(previous), 1);
          await container.read(authControllerProvider.notifier).logout();
          await tester.pumpAndSettle();
          api = _Api(UniqueKey().toString())..profileName = 'Sonraki Hesap';
          prepare();
          container.read(apiClientProvider).httpClientAdapter = api;
          await submit(tester);
          final newReads = api.feedCalls.length;
          expect(container.read(requestSubmissionProvider), isFalse);
          pending.complete(
            unauthorized
                ? path == '/requests'
                      ? 401
                      : (401, 'Synthetic expired session')
                : onSuccess,
          );
          await tester.pumpAndSettle();
          expect(await old, isNull);
          expect(api.feedCalls, hasLength(newReads));
          expect(writes(api), 0);
          expect(
            container.read(authControllerProvider).user?.name,
            'Sonraki Hesap',
          );
        },
      );
    }
  }

  Future<void> openMyDelivery(
    WidgetTester tester, {
    String? historyFilter,
  }) async {
    await tapTab(tester, 'Görevler');
    await tester.tap(personalTaskTab);
    await tester.pumpAndSettle();
    if (historyFilter != null) await pickTaskFilters(tester, [historyFilter]);
    await tester.tap(find.text('#TA-24'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<VolunteerPersonalTaskDetailScreen>(personalDetail)
          .deliveryId,
      724,
    );
  }

  Future<void> confirmLeave(WidgetTester tester, String reason) async {
    await tester.tap(leaveAction);
    await tester.pumpAndSettle();
    expect(
      find.text('Bu görevi bırakmak istediğinize emin misiniz?'),
      findsOneWidget,
    );
    await tester.enterText(leaveReason, reason);
    await tester.tap(leaveConfirm);
    await tester.pumpAndSettle();
  }

  const pickupFixtureToken = '  synthetic_pickup_qr_token  ';
  const dropoffFixtureToken = 'synthetic_dropoff_qr_token';
  const reissuedToken = 'synthetic_reissued_dropoff_token';
  const renewedToken = 'synthetic_renewed_dropoff_token';
  final createDropoff = find.widgetWithText(
    FilledButton,
    'Yeni QR Kodu Oluştur',
  );
  final renewDropoff = find.widgetWithText(OutlinedButton, 'QR Kodunu Yenile');

  Map<String, Object> reissueFixture([String token = reissuedToken]) => {
    'token': token,
    'purpose': 'DROPOFF',
    'delivery_status': 'IN_TRANSIT',
  };

  Future<({ProviderContainer container, void Function(String) scan})>
  openPickup(WidgetTester tester) async {
    personalFixture('PREPARING');
    ValueChanged<String>? cameraScan;
    final container = await start(
      tester,
      stored: true,
      qrCamera: (onCode) {
        cameraScan = onCode;
        return const SizedBox(key: ValueKey('test-qr-camera'));
      },
    );
    await openMyDelivery(tester);
    await tester.tap(scanPickup);
    await tester.pumpAndSettle();
    expect(find.byType(PickupQrScreen), findsOneWidget);
    return (container: container, scan: (token) => cameraScan!(token));
  }

  Object successfulPickup(RequestOptions _) {
    personalFixture('IN_TRANSIT');
    return {'delivery_id': 724, 'dropoff_token': dropoffFixtureToken};
  }

  testWidgets(
    'paket QR yalnız teslimat kimliğiyle ve tek kez gönderilir, Yolda doğrulanınca gösterilir',
    (tester) async {
      final pendingPost = Completer<Object>();
      final pendingStatus = Completer<Object>();
      api.onPickup = (_) {
        api.feeds['/tasks/mine'] = pendingStatus.future;
        return pendingPost.future;
      };
      final opened = await openPickup(tester);
      final callsBeforeScan = api.taskCalls.length;
      opened.scan(pickupFixtureToken);
      opened.scan(pickupFixtureToken);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.pickupRequests, [
        {'delivery_id': 724, 'token': pickupFixtureToken},
      ]);
      expect(find.byKey(const ValueKey('test-qr-camera')), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
      pendingPost.complete({
        'delivery_id': 724,
        'dropoff_token': dropoffFixtureToken,
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.taskCalls.skip(callsBeforeScan), contains('/tasks/mine'));
      expect(opened.container.read(dropoffQrTokenProvider(724)), isNull);
      expect(find.byType(QrImageView), findsNothing);
      pendingStatus.complete([personalDelivery('IN_TRANSIT')]);
      await tester.pumpAndSettle();
      expect(find.byType(DropoffQrScreen), findsOneWidget);
      final qr = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(qr.semanticsLabel, 'Teslimat doğrulama QR kodu');
      expect(
        opened.container.read(dropoffQrTokenProvider(724)),
        dropoffFixtureToken,
      );
      expect(opened.container.read(dropoffQrTokenProvider(24)), isNull);
      expect(find.text(dropoffFixtureToken), findsNothing);
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      expect(personalDetail, findsOneWidget);
      expect(scanPickup, findsNothing);
      expect(leaveAction, findsNothing);
      await tester.tap(showDropoff);
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(api.pickupRequests, hasLength(1));
    },
  );

  for (final response in <Object>[
    (409, 'Bu QR başka bir teslimata ait (beklenen=724, okunan=725)'),
    {'delivery_id': 725, 'dropoff_token': dropoffFixtureToken},
  ]) {
    testWidgets(
      'başka teslimatın QR kodu gösterilmez (${response is Record ? '409' : 'yanıt kimliği'})',
      (tester) async {
        api.onPickup = (_) => response;
        final opened = await openPickup(tester);
        opened.scan(pickupFixtureToken);
        await tester.pumpAndSettle();
        expect(find.text(PickupQrIssue.wrongDelivery.message), findsOneWidget);
        expect(find.byType(QrImageView), findsNothing);
        expect(opened.container.read(dropoffQrTokenProvider(724)), isNull);
        expect(opened.container.read(dropoffQrTokenProvider(725)), isNull);
        opened.scan(pickupFixtureToken);
        await tester.pumpAndSettle();
        expect(api.pickupRequests, hasLength(1));
      },
    );
  }

  testWidgets(
    'zaman aşımından sonra yalnızca durum okunur ve kayıp QR için yol gösterilir',
    (tester) async {
      api.onPickup = (options) {
        api.feeds['/tasks/mine'] = 503;
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      final opened = await openPickup(tester);
      opened.scan(pickupFixtureToken);
      await tester.pumpAndSettle();
      expect(find.text(PickupQrIssue.timeout.message), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('Yeniden Okut'), findsNothing);
      final check = find.text('Teslimat Durumunu Kontrol Et');
      final reads = api.taskCalls.length;
      personalFixture('IN_TRANSIT');
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(api.taskCalls.skip(reads), contains('/tasks/mine'));
      expect(find.text(dropoffQrUnavailable), findsOneWidget);
      expect(api.pickupRequests, hasLength(1));
      expect(find.byType(QrImageView), findsNothing);
      await tester.tap(find.text('Teslimat QR Ekranına Geç'));
      await tester.pumpAndSettle();
      expect(find.byType(DropoffQrScreen), findsOneWidget);
      expect(createDropoff, findsOneWidget);
      expect(api.reissueRequests, isEmpty);
    },
  );

  testWidgets(
    'sunucu yanıtı geldiğinde Hazırlanıyor durumu QR kodunu henüz açmaz',
    (tester) async {
      api.onPickup = (_) => {
        'delivery_id': 724,
        'dropoff_token': dropoffFixtureToken,
      };
      final opened = await openPickup(tester);
      opened.scan(pickupFixtureToken);
      await tester.pumpAndSettle();
      expect(find.byType(PickupQrScreen), findsOneWidget);
      expect(opened.container.read(dropoffQrTokenProvider(724)), isNull);
      expect(find.text('Yeniden Okut'), findsNothing);
      personalFixture('IN_TRANSIT');
      await tester.tap(find.text('Teslimat Durumunu Kontrol Et'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(api.pickupRequests, hasLength(1));
    },
  );

  testWidgets('oturum süresi biterse tarayıcı kapanır ve QR saklanmaz', (
    tester,
  ) async {
    api.onPickup = (_) => (401, 'Geçersiz oturum');
    final opened = await openPickup(tester);
    opened.scan(pickupFixtureToken);
    await tester.pumpAndSettle();
    expect(loginButton, findsOneWidget);
    expect(find.byType(PickupQrScreen), findsNothing);
    expect(opened.container.read(dropoffQrTokenProvider(724)), isNull);
    expect(
      find.text('Oturum süreniz doldu. Lütfen tekrar giriş yapın.'),
      findsOneWidget,
    );
  });

  for (final terminal in ['DELIVERED', 'CANCELLED']) {
    testWidgets('teslimat $terminal olduğunda QR kodu bellekten silinir', (
      tester,
    ) async {
      api.onPickup = successfulPickup;
      final opened = await openPickup(tester);
      opened.scan(pickupFixtureToken);
      await tester.pumpAndSettle();
      final container = opened.container;
      expect(find.byType(QrImageView), findsOneWidget);
      personalFixture(terminal);
      await tester.tap(find.byTooltip('Teslimat durumunu yenile'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsNothing);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(container.read(pickupQrProvider).deliveryId, isNull);
      expect(renewDropoff, findsNothing);
      expect(
        find.text(
          terminal == 'DELIVERED'
              ? 'Teslimat tamamlandı.'
              : 'Teslimat iptal edildi.',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('hesap değişince önceki kullanıcının teslimat QR kodu okunamaz', (
    tester,
  ) async {
    api.onPickup = successfulPickup;
    final opened = await openPickup(tester);
    opened.scan(pickupFixtureToken);
    await tester.pumpAndSettle();
    final container = opened.container;
    expect(container.read(dropoffQrTokenProvider(724)), dropoffFixtureToken);
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    expect(container.read(dropoffQrTokenProvider(724)), isNull);
    api = _Api(UniqueKey().toString())..profileName = 'İkinci Gönüllü';
    container.read(apiClientProvider).httpClientAdapter = api;
    personalFixture('IN_TRANSIT');
    await submit(tester);
    container.read(appRouterProvider).go('/tasks/mine/724/dropoff-qr');
    await tester.pumpAndSettle();
    expect(find.text(dropoffQrUnavailable), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    expect(createDropoff, findsOneWidget);
    expect(api.reissueRequests, isEmpty);
  });

  testWidgets(
    'oturum geri yüklenince yoldaki görev QR oluşturmayı sunar; açılış POST göndermez',
    (tester) async {
      personalFixture('IN_TRANSIT');
      final container = await start(tester, stored: true);
      await openMyDelivery(tester);
      expect(createDropoff, findsOneWidget);
      expect(showDropoff, findsNothing);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(api.reissueRequests, isEmpty);
      final controller = container.read(pickupQrProvider.notifier);
      expect(await controller.reissue(24), isFalse);
      expect(await controller.reissue(725), isFalse);
      expect(api.reissueRequests, isEmpty);
    },
  );

  testWidgets(
    'QR kodu doğru teslimat için tek kez oluşturulur ve görüntüleme ekranından yenilenebilir',
    (tester) async {
      personalFixture('IN_TRANSIT');
      final pending = Completer<Object>();
      api.onReissue = (_) => pending.future;
      final container = await start(tester, stored: true);
      await openMyDelivery(tester);
      await tester.tap(createDropoff);
      await tester.tap(createDropoff);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final loading = find.widgetWithText(
        FilledButton,
        'QR kodu oluşturuluyor…',
      );
      expect(tester.widget<FilledButton>(loading).onPressed, isNull);
      expect(api.reissueRequests, [(724, null)]);
      pending.complete(reissueFixture());
      await tester.pumpAndSettle();
      expect(find.byType(DropoffQrScreen), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(container.read(dropoffQrTokenProvider(724)), reissuedToken);
      expect(container.read(dropoffQrTokenProvider(24)), isNull);
      expect(find.text(reissuedToken), findsNothing);
      expect(renewDropoff, findsOneWidget);
      api.onReissue = (_) => reissueFixture(renewedToken);
      await tester.tap(renewDropoff);
      await tester.pumpAndSettle();
      expect(api.reissueRequests, [(724, null), (724, null)]);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(container.read(dropoffQrTokenProvider(724)), renewedToken);
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      await tester.tap(showDropoff);
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(container.read(dropoffQrTokenProvider(724)), renewedToken);
      expect(api.reissueRequests, hasLength(2));
    },
  );

  for (final (key, value) in [
    ('purpose', 'PICKUP'),
    ('delivery_status', 'DELIVERED'),
    ('token', ''),
  ]) {
    testWidgets('QR oluşturma geçersiz $key alanını reddeder', (tester) async {
      personalFixture('IN_TRANSIT');
      api.onReissue = (_) => {...reissueFixture(), key: value};
      final container = await start(tester, stored: true);
      await openMyDelivery(tester);
      await tester.tap(createDropoff);
      await tester.pumpAndSettle();
      expect(api.reissueRequests, [(724, null)]);
      expect(find.text(DropoffQrIssue.uncertain.message), findsOneWidget);
      expect(find.byType(DropoffQrScreen), findsNothing);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(createDropoff, findsOneWidget);
    });
  }

  testWidgets(
    'QR oluşturma yetki reddini açıklar ve otomatik tekrar göndermez',
    (tester) async {
      personalFixture('IN_TRANSIT');
      api.onReissue = (_) => (403, 'Sunucunun iç yetki ayrıntısı');
      await start(tester, stored: true);
      await openMyDelivery(tester);
      await tester.tap(createDropoff);
      await tester.pumpAndSettle();
      expect(find.text(DropoffQrIssue.forbidden.message), findsOneWidget);
      expect(find.text('Sunucunun iç yetki ayrıntısı'), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
      expect(api.reissueRequests, [(724, null)]);
    },
  );

  for (final error in [
    DioExceptionType.connectionError,
    DioExceptionType.receiveTimeout,
  ]) {
    testWidgets(
      'QR yenilemede $error sonucu eski kod kaldırılır ve yeni POST otomatik gönderilmez',
      (tester) async {
        personalFixture('IN_TRANSIT');
        api.onReissue = (_) => reissueFixture();
        final container = await start(tester, stored: true);
        await openMyDelivery(tester);
        await tester.tap(createDropoff);
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsOneWidget);
        api.onReissue = (options) =>
            DioException(requestOptions: options, type: error);
        await tester.tap(renewDropoff);
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsNothing);
        expect(container.read(dropoffQrTokenProvider(724)), isNull);
        expect(find.text(DropoffQrIssue.uncertain.message), findsOneWidget);
        expect(createDropoff, findsOneWidget);
        expect(api.reissueRequests, hasLength(2));
      },
    );
  }

  testWidgets('yenilemede 401 oturumu kapatır ve mevcut QR kodunu temizler', (
    tester,
  ) async {
    personalFixture('IN_TRANSIT');
    api.onReissue = (_) => reissueFixture();
    final container = await start(tester, stored: true);
    await openMyDelivery(tester);
    await tester.tap(createDropoff);
    await tester.pumpAndSettle();
    expect(container.read(dropoffQrTokenProvider(724)), reissuedToken);
    api.onReissue = (_) => (401, 'Oturum geçersiz');
    await tester.tap(renewDropoff);
    await tester.pumpAndSettle();
    expect(loginButton, findsOneWidget);
    expect(container.read(dropoffQrTokenProvider(724)), isNull);
    expect(find.byType(QrImageView), findsNothing);
    expect(api.reissueRequests, hasLength(2));
  });

  testWidgets('önceki oturumun bekleyen QR yanıtı sonraki hesaba aktarılmaz', (
    tester,
  ) async {
    personalFixture('IN_TRANSIT');
    final pending = Completer<Object>();
    final firstApi = api;
    api.onReissue = (_) => pending.future;
    final container = await start(tester, stored: true);
    await openMyDelivery(tester);
    await tester.tap(createDropoff);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(firstApi.reissueRequests, [(724, null)]);
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    api = _Api(UniqueKey().toString())..profileName = 'İkinci Gönüllü';
    container.read(apiClientProvider).httpClientAdapter = api;
    personalFixture('IN_TRANSIT');
    await submit(tester);
    pending.complete(reissueFixture());
    await tester.pumpAndSettle();
    await openMyDelivery(tester);
    expect(createDropoff, findsOneWidget);
    expect(container.read(dropoffQrTokenProvider(724)), isNull);
    expect(find.byType(QrImageView), findsNothing);
    expect(api.reissueRequests, isEmpty);
  });

  testWidgets(
    'tamamlanan teslimatta yenilenen kod temizlenir ve yeni QR oluşturulamaz',
    (tester) async {
      personalFixture('IN_TRANSIT');
      api.onReissue = (_) => reissueFixture();
      final container = await start(tester, stored: true);
      await openMyDelivery(tester);
      await tester.tap(createDropoff);
      await tester.pumpAndSettle();
      expect(container.read(dropoffQrTokenProvider(724)), reissuedToken);
      personalFixture('DELIVERED');
      await tester.tap(find.byTooltip('Teslimat durumunu yenile'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsNothing);
      expect(createDropoff, findsNothing);
      expect(renewDropoff, findsNothing);
      expect(
        await container.read(pickupQrProvider.notifier).reissue(724),
        isFalse,
      );
      expect(api.reissueRequests, hasLength(1));
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      expect(personalDetail, findsOneWidget);
      expect(createDropoff, findsNothing);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
    },
  );

  Future<ProviderContainer> openDropoffForStatusCheck(
    WidgetTester tester,
  ) async {
    personalFixture('IN_TRANSIT');
    api.onReissue = (_) => reissueFixture();
    final container = await start(tester, stored: true);
    await openMyDelivery(tester);
    await tester.tap(createDropoff);
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(renewDropoff, findsOneWidget);
    return container;
  }

  testWidgets(
    'QR yenilemesi bitse de bekleyen aktif durum sorgusu terminalse token saklanmaz',
    (tester) async {
      final container = await openDropoffForStatusCheck(tester);
      final reissue = Completer<Object>();
      api.onReissue = (_) => reissue.future;
      final renewing = container.read(pickupQrProvider.notifier).reissue(724);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.reissueRequests, hasLength(2));

      final pendingActive = Completer<Object>();
      final provider = volunteerTasksProvider(VolunteerTaskFeed.active);
      api.feeds['/tasks/mine'] = pendingActive.future;
      final beforeRead = api.taskCalls.length;
      final active = container.refresh(provider.future);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.taskCalls.skip(beforeRead), ['/tasks/mine']);
      final reads = api.taskCalls.length;
      reissue.complete(reissueFixture(renewedToken));
      await tester.pump(const Duration(milliseconds: 350));
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(container.read(pickupQrProvider).busy, isTrue);
      expect(find.byType(QrImageView), findsNothing);
      expect(api.taskCalls, hasLength(reads));

      personalFixture('DELIVERED');
      pendingActive.complete([]);
      await tester.pumpAndSettle();
      expect(await active, isEmpty);
      expect(await renewing, isFalse);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(find.byType(QrImageView), findsNothing);
      expect(renewDropoff, findsNothing);
      expect(api.reissueRequests, hasLength(2));
    },
  );

  testWidgets(
    'paylaşılan aktif görev sağlayıcısı QR durum kontrolüyle hatadan toparlanır',
    (tester) async {
      final container = await openDropoffForStatusCheck(tester);
      final provider = volunteerTasksProvider(VolunteerTaskFeed.active);
      api.feeds['/tasks/mine'] = 503;
      final rejected = expectLater(
        container.refresh(provider.future),
        throwsA(isA<DioException>()),
      );
      await tester.pumpAndSettle();
      await rejected;
      expect(container.read(provider).hasError, isTrue);
      expect(find.text('Teslimat tamamlandı.'), findsNothing);
      final reads = api.taskCalls.length;

      personalFixture('IN_TRANSIT');
      await tester.tap(find.byTooltip('Teslimat durumunu yenile'));
      await tester.pumpAndSettle();
      expect(api.taskCalls.skip(reads), ['/tasks/mine']);
      expect(container.read(provider).requireValue.single.deliveryId, 724);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(api.reissueRequests, hasLength(1));
    },
  );

  Future<void> waitForStatusCheck(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 350));
  }

  for (final terminal in ['DELIVERED', 'CANCELLED']) {
    testWidgets(
      'bekleyen $terminal yanıtı farklı teslimatın QR ekranına taşınmaz',
      (tester) async {
        personalFixture('IN_TRANSIT');
        final container = await start(tester, stored: true);
        final router = container.read(appRouterProvider);
        router.go('/tasks/mine/724/dropoff-qr');
        await tester.pumpAndSettle();
        expect(createDropoff, findsOneWidget);
        final pending = Completer<Object>();
        api.feeds['/tasks/mine'] = pending.future;
        final callsBefore = api.taskCalls.length;
        await waitForStatusCheck(tester);
        expect(api.taskCalls.skip(callsBefore), ['/tasks/mine']);

        final otherDelivery = {
          ...personalDelivery('IN_TRANSIT'),
          'id': 725,
          'request_id': 25,
        };
        api.feeds['/tasks/mine'] = [otherDelivery];
        api.feeds['/tasks/mine?active_only=false'] = [
          personalDelivery(terminal),
          otherDelivery,
        ];
        router.go('/tasks/mine/725/dropoff-qr');
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<DropoffQrScreen>(find.byType(DropoffQrScreen))
              .deliveryId,
          725,
        );
        pending.complete([]);
        await tester.pumpAndSettle();
        expect(find.text('Teslimat tamamlandı.'), findsNothing);
        expect(find.text('Teslimat iptal edildi.'), findsNothing);
        expect(createDropoff, findsOneWidget);
        final afterSwitch = api.taskCalls.length;
        await waitForStatusCheck(tester);
        await tester.pumpAndSettle();
        expect(api.taskCalls.skip(afterSwitch), ['/tasks/mine']);
      },
    );
  }

  for (final (status, message) in [
    ('DELIVERED', 'Teslimat tamamlandı.'),
    ('CANCELLED', 'Teslimat iptal edildi.'),
  ]) {
    testWidgets(
      'periyodik QR kontrolü $status durumunu geçmişten doğrular ve kodu temizler',
      (tester) async {
        final container = await openDropoffForStatusCheck(tester);
        final before = api.taskCalls.length;
        personalFixture(status);
        await waitForStatusCheck(tester);
        await tester.pumpAndSettle();
        expect(
          api.taskCalls.skip(before),
          containsAllInOrder(['/tasks/mine', '/tasks/mine?active_only=false']),
        );
        expect(find.text(message), findsOneWidget);
        expect(find.byType(QrImageView), findsNothing);
        expect(createDropoff, findsNothing);
        expect(renewDropoff, findsNothing);
        expect(find.byTooltip('Teslimat durumunu yenile'), findsNothing);
        expect(container.read(dropoffQrTokenProvider(724)), isNull);
        expect(container.read(pickupQrProvider).deliveryId, isNull);
        final after = api.taskCalls.length;
        await tester.pump(const Duration(seconds: 30));
        expect(api.taskCalls, hasLength(after));
        expect(api.reissueRequests, hasLength(1));
        await tester.tap(find.text('Görev Detayına Dön'));
        await tester.pumpAndSettle();
        expect(personalDetail, findsOneWidget);
        expect(showDropoff, findsNothing);
        expect(createDropoff, findsNothing);
      },
    );
  }

  testWidgets(
    'aktif listeden kaybolmak ve başka teslimatın geçmişte tamamlanması başarı sayılmaz',
    (tester) async {
      await openDropoffForStatusCheck(tester);
      api.feeds['/tasks/mine'] = [];
      api.feeds['/tasks/mine?active_only=false'] = [
        {...personalDelivery('DELIVERED'), 'id': 725},
      ];
      await waitForStatusCheck(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('Bu teslimatın güncel durumu doğrulanamadı.'),
        findsOneWidget,
      );
      expect(find.text('Teslimat tamamlandı.'), findsNothing);
      expect(find.text('Teslimat iptal edildi.'), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
      expect(renewDropoff, findsNothing);
      expect(api.reissueRequests, hasLength(1));
    },
  );

  for (final failingFeed in ['/tasks/mine', '/tasks/mine?active_only=false']) {
    testWidgets(
      'QR kontrolünde $failingFeed hatası yanlış teslimat sonucu göstermez',
      (tester) async {
        await openDropoffForStatusCheck(tester);
        if (failingFeed != '/tasks/mine') api.feeds['/tasks/mine'] = [];
        api.feeds[failingFeed] = 503;
        await waitForStatusCheck(tester);
        await tester.pumpAndSettle();
        expect(
          find.text('Güncel teslimat durumu kontrol edilemedi.'),
          findsOneWidget,
        );
        expect(find.text('Teslimat tamamlandı.'), findsNothing);
        expect(find.text('Teslimat iptal edildi.'), findsNothing);
        expect(find.byTooltip('Teslimat durumunu yenile'), findsOneWidget);
        expect(api.reissueRequests, hasLength(1));
      },
    );
  }

  testWidgets(
    'bekleyen periyodik QR sorgusu elle veya zamanlayıcıyla paralel çalışmaz',
    (tester) async {
      await openDropoffForStatusCheck(tester);
      final pending = Completer<Object>();
      api.feeds['/tasks/mine'] = pending.future;
      final refresh = find.byTooltip('Teslimat durumunu yenile');
      final before = api.taskCalls.length;
      await tester.tap(refresh);
      await tester.tap(refresh);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(QrImageView), findsOneWidget);
      expect(api.taskCalls.skip(before), ['/tasks/mine']);
      await tester.pump(const Duration(seconds: 30));
      expect(api.taskCalls.skip(before), ['/tasks/mine']);
      pending.complete([personalDelivery('IN_TRANSIT')]);
      await tester.pumpAndSettle();
      await waitForStatusCheck(tester);
      await tester.pumpAndSettle();
      expect(api.taskCalls.skip(before), ['/tasks/mine', '/tasks/mine']);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(api.reissueRequests, hasLength(1));
    },
  );

  testWidgets(
    'QR durum sorgusu bağlantı kesilince sonucu değiştirmez ve sonraki kontrolde toparlanır',
    (tester) async {
      await openDropoffForStatusCheck(tester);
      final pending = Completer<Object>();
      api.feeds['/tasks/mine'] = pending.future;
      await waitForStatusCheck(tester);
      pending.completeError(
        DioException(
          requestOptions: RequestOptions(path: '/tasks/mine'),
          type: DioExceptionType.connectionError,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Güncel teslimat durumu kontrol edilemedi.'),
        findsOneWidget,
      );
      expect(find.text('Teslimat tamamlandı.'), findsNothing);
      expect(find.text('Teslimat iptal edildi.'), findsNothing);
      expect(find.byType(QrImageView), findsOneWidget);
      personalFixture('IN_TRANSIT');
      await waitForStatusCheck(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('Güncel teslimat durumu kontrol edilemedi.'),
        findsNothing,
      );
      expect(find.byType(QrImageView), findsOneWidget);
      expect(api.reissueRequests, hasLength(1));
    },
  );

  testWidgets('QR ekranı kapatılınca zamanlayıcı ve bekleyen kontrol durur', (
    tester,
  ) async {
    await openDropoffForStatusCheck(tester);
    final pending = Completer<Object>();
    api.feeds['/tasks/mine'] = pending.future;
    final before = api.taskCalls.length;
    await waitForStatusCheck(tester);
    expect(api.taskCalls.skip(before), ['/tasks/mine']);
    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    expect(personalDetail, findsOneWidget);
    final afterBack = api.taskCalls.length;
    api.feeds['/tasks/mine'] = [personalDelivery('IN_TRANSIT')];
    pending.complete([]);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(api.taskCalls, hasLength(afterBack));
    expect(find.text('Teslimat tamamlandı.'), findsNothing);
  });

  testWidgets(
    'QR durumu arka planda sorgulanmaz ve ön planda hemen yenilenir',
    (tester) async {
      await openDropoffForStatusCheck(tester);
      final before = api.taskCalls.length;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 30));
      expect(api.taskCalls, hasLength(before));
      personalFixture('DELIVERED');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(api.taskCalls.skip(before), contains('/tasks/mine'));
      expect(find.text('Teslimat tamamlandı.'), findsOneWidget);
      expect(api.reissueRequests, hasLength(1));
    },
  );

  testWidgets(
    'QR durumu sorgulanırken oturum kapanırsa kod ve sorgulama temizlenir',
    (tester) async {
      final container = await openDropoffForStatusCheck(tester);
      final pending = Completer<Object>();
      api.feeds['/tasks/mine'] = pending.future;
      final oldApi = api;
      final before = oldApi.taskCalls.length;
      await waitForStatusCheck(tester);
      expect(oldApi.taskCalls.skip(before), ['/tasks/mine']);
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(loginButton, findsOneWidget);
      expect(container.read(pickupQrProvider).deliveryId, isNull);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      api = _Api(UniqueKey().toString())..profileName = 'İkinci Gönüllü';
      container.read(apiClientProvider).httpClientAdapter = api;
      personalFixture('IN_TRANSIT');
      await submit(tester);
      final afterLogin = api.taskCalls.length;
      pending.complete([]);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(oldApi.taskCalls.skip(before), ['/tasks/mine']);
      expect(api.taskCalls, hasLength(afterLogin));
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(find.byType(DropoffQrScreen), findsNothing);
    },
  );

  testWidgets(
    'çıkıştan sonra gelen eski paket teslim alma yanıtı QR kodu saklamaz',
    (tester) async {
      final pending = Completer<Object>();
      api.onPickup = (_) => pending.future;
      final opened = await openPickup(tester);
      opened.scan(pickupFixtureToken);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.pickupRequests, hasLength(1));
      final container = opened.container;
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      personalFixture('IN_TRANSIT');
      await submit(tester);
      pending.complete({
        'delivery_id': 724,
        'dropoff_token': dropoffFixtureToken,
      });
      await tester.pumpAndSettle();
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(find.byType(DropoffQrScreen), findsNothing);
    },
  );

  testWidgets('saha görevlisi QR tarama ve gösterim rotalarına erişemez', (
    tester,
  ) async {
    final container = await start(tester, stored: true);
    final router = container.read(appRouterProvider);
    for (final page in ['pickup-qr', 'dropoff-qr']) {
      router.go('/tasks/mine/724/$page');
      await tester.pumpAndSettle();
      expect(find.byType(AttendantHomeScreen), findsOneWidget);
      expect(find.byType(PickupQrScreen), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
    }
    expect(api.pickupRequests, isEmpty);
  });

  testWidgets(
    'geçersiz kısa QR kodu gönderilmez ve kamera yalnız kullanıcı yeniden başlatınca açılır',
    (tester) async {
      final opened = await openPickup(tester);
      opened.scan('abc');
      await tester.pumpAndSettle();
      expect(find.text(PickupQrIssue.invalid.message), findsOneWidget);
      expect(find.byKey(const ValueKey('test-qr-camera')), findsNothing);
      expect(api.pickupRequests, isEmpty);
      await tester.tap(find.text('Yeniden Okut'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('test-qr-camera')), findsOneWidget);
      expect(api.pickupRequests, isEmpty);
    },
  );

  testWidgets(
    'kişisel görev detayı gerçek merkez, yardım listesi ve ayrı teslimat kimliği gösterir',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 1150);
      addTearDown(tester.view.reset);
      personalFixture('ASSIGNED');
      api.feeds['/centers'] = [
        {
          'id': 9,
          'name': 'Kuzey Dayanışma Merkezi',
          'address': 'Paket alım merkezi',
          'latitude': 36.21,
          'longitude': 36.17,
        },
      ];
      await start(tester, stored: true);
      await openMyDelivery(tester);
      expect(find.text('Görev Detayı'), findsOneWidget);
      expect(find.text('#TA-24'), findsOneWidget);
      expect(find.text('#TA-724'), findsNothing);
      expect(find.text('Paket alım merkezi'), findsOneWidget);
      expect(find.text('8 kişi'), findsOneWidget);
      expect(find.text('5 litre'), findsOneWidget);
      expect(find.textContaining('Atanma:'), findsOneWidget);
      expect(find.text('Merkez–Teslimat Mesafesi'), findsOneWidget);
      expect(find.text('1,429\u00a0km · Kuş uçuşu'), findsOneWidget);
      expect(find.text('4,1\u00a0km · Kuş uçuşu'), findsNothing);
      expect(find.text('Merkeze uzaklığın'), findsNothing);
      final markers = tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers;
      expect(markers.map((marker) => marker.point), [
        const LatLng(36.21, 36.17),
        const LatLng(36.2, 36.16),
      ]);
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        Colors.white,
      );
      expect(find.byType(NavigationBar), findsNothing);
      expect(locations.locationCalls, 0);
      expect(leaveAction, findsOneWidget);
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      expect(tester.widget<WorkListTab>(personalTaskTab).selected, isTrue);
    },
  );

  testWidgets(
    'kişisel görev detayı mevcut konumu kullanır ve merkez hatasında çalışmaya devam eder',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 1150);
      addTearDown(tester.view.reset);
      personalFixture('ASSIGNED');
      api.feeds['/centers'] = 500;
      final container = await start(tester, stored: true);
      await container.read(nearbyTasksProvider.notifier).setEnabled(true);
      locations.devicePoint = const LatLng(0, 0);
      await openMyDelivery(tester);
      expect(find.text('Kuzey Dayanışma Merkezi'), findsOneWidget);
      expect(
        find.text('Yardım merkezi konumu haritada gösterilemiyor.'),
        findsOneWidget,
      );
      expect(find.text('Merkeze uzaklığın'), findsNothing);
      expect(find.text('Merkez–Teslimat Mesafesi'), findsNothing);
      expect(leaveAction, findsOneWidget);
      api.feeds['/centers'] = [
        {
          'id': 9,
          'name': 'Kuzey Dayanışma Merkezi',
          'latitude': 36.209,
          'longitude': 36.1606,
        },
      ];
      final retry = find.text('Merkez bilgilerini tekrar yükle');
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text('Merkeze uzaklığın'), findsOneWidget);
      expect(find.text('0,7\u00a0km · Kuş uçuşu'), findsOneWidget);
      expect(find.text('Merkez–Teslimat Mesafesi'), findsOneWidget);
      expect(find.text('1,002\u00a0km · Kuş uçuşu'), findsOneWidget);
      expect(locations.locationCalls, 1);
    },
  );

  for (final (centerLatitude, deliveryLatitude, mapNote) in [
    (null, 36.2, 'Yardım merkezi konumu haritada gösterilemiyor.'),
    (36.21, 91.0, 'Teslimat noktası haritada gösterilemiyor.'),
  ]) {
    testWidgets('kişisel görev eksik veya geçersiz konumla açılır ($mapNote)', (
      tester,
    ) async {
      personalFixture('ASSIGNED');
      api.feeds['/tasks/mine'] = [
        {...personalDelivery('ASSIGNED'), 'latitude': deliveryLatitude},
      ];
      api.feeds['/centers'] = [
        {
          'id': 9,
          'name': 'Kuzey Dayanışma Merkezi',
          'latitude': centerLatitude,
          'longitude': 36.17,
        },
      ];
      await start(tester, stored: true);
      await openMyDelivery(tester);
      expect(find.text(mapNote), findsOneWidget);
      expect(find.text('Merkez–Teslimat Mesafesi'), findsNothing);
      expect(leaveAction, findsOneWidget);
      expect(locations.locationCalls, 0);
    });
  }

  testWidgets('saha görevlisi kişisel görev rotasına erişemez', (tester) async {
    final container = await start(tester, stored: true);
    container.read(appRouterProvider).go('/tasks/mine/724');
    await tester.pumpAndSettle();
    expect(find.byType(AttendantHomeScreen), findsOneWidget);
    expect(personalDetail, findsNothing);
    expect(api.taskCalls, isEmpty);
  });

  for (final (status, label, stageMessage, finalDate) in [
    (
      'PREPARING',
      'Hazırlanıyor',
      'Paket yardım merkezinde hazırlanıyor.',
      'Hazırlanma:',
    ),
    (
      'IN_TRANSIT',
      'Yolda',
      'Paket merkezden alındı. Teslimat yolda.',
      'Merkezden alım:',
    ),
    ('DELIVERED', 'Teslim edildi', 'Teslimat tamamlandı.', 'Teslim:'),
    (
      'CANCELLED',
      'İptal edildi',
      'Görev iptal edildi. Teslimat süreci sona erdi.',
      'İptal:',
    ),
  ]) {
    testWidgets(
      'kişisel görev aşaması ve bırakma yetkisi backend durumuna uyar ($status)',
      (tester) async {
        personalFixture(status);
        await start(tester, stored: true);
        await openMyDelivery(
          tester,
          historyFilter: status == 'DELIVERED' || status == 'CANCELLED'
              ? label
              : null,
        );
        expect(find.text(label), findsWidgets);
        expect(find.text(stageMessage), findsOneWidget);
        expect(find.textContaining(finalDate), findsOneWidget);
        expect(
          scanPickup,
          status == 'PREPARING' ? findsOneWidget : findsNothing,
        );
        expect(showDropoff, findsNothing);
        expect(
          leaveAction,
          status == 'PREPARING' ? findsOneWidget : findsNothing,
        );
        if (status == 'CANCELLED') {
          expect(find.text('İptal nedeni'), findsOneWidget);
          expect(find.text('Araç arızalandı'), findsOneWidget);
        }
      },
    );
  }

  testWidgets(
    'görev bırakma nedeni doğrulanır ve teslimat bırakılınca üç liste tazelenir',
    (tester) async {
      personalFixture('ASSIGNED');
      final pending = Completer<Object>();
      api.onLeave = (_) => pending.future;
      final container = await start(tester, stored: true);
      await openMyDelivery(tester);
      await confirmLeave(tester, ' ab ');
      expect(
        find.text('Görevi bırakma nedeni en az 3 karakter olmalıdır.'),
        findsOneWidget,
      );
      expect(api.leaveRequests, isEmpty);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(api.leaveRequests, isEmpty);
      await tester.tap(leaveAction);
      await tester.pumpAndSettle();
      await tester.enterText(leaveReason, '  Araç arızalandı  ');
      await tester.tap(leaveConfirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Görev durumu güncelleniyor…'), findsOneWidget);
      expect(
        await container
            .read(volunteerLeaveProvider.notifier)
            .leave(724, 'Başka neden'),
        isNull,
      );
      expect(api.leaveRequests, hasLength(1));
      expect(api.leaveRequests.single.$1, 724);
      expect(api.leaveRequests.single.$2, {'reason': 'Araç arızalandı'});
      final before = api.taskCalls.length;
      api.feeds['/tasks/mine'] = [];
      api.feeds['/tasks/available'] = [_availableTask(24, 'HIGH')];
      api.feeds['/tasks/mine?active_only=false'] = [
        personalDelivery('CANCELLED'),
      ];
      pending.complete({'ok': true});
      await tester.pumpAndSettle();
      expect(find.text('Görev başarıyla bırakıldı.'), findsOneWidget);
      expect(tester.widget<WorkListTab>(personalTaskTab).selected, isTrue);
      expect(find.text('Görevlerim (0)'), findsOneWidget);
      expect(find.text('Uygun Görevler (1)'), findsOneWidget);
      expect(
        api.taskCalls.skip(before),
        containsAll(['/tasks/mine', '/tasks/available']),
      );
      await tapTab(tester, 'Ana Sayfa');
      expect(find.byType(VolunteerActiveTaskCard), findsNothing);
      expect(
        api.taskCalls.skip(before),
        contains('/tasks/mine?active_only=false'),
      );
    },
  );

  testWidgets(
    'bırakma reddedilince yola çıkan görevin güncel durumu gösterilir',
    (tester) async {
      personalFixture('PREPARING');
      api.onLeave = (_) {
        api.feeds['/tasks/mine'] = [personalDelivery('IN_TRANSIT')];
        return (403, 'raw server detail');
      };
      await start(tester, stored: true);
      await openMyDelivery(tester);
      await confirmLeave(tester, 'Ulaşım sorunu');
      expect(personalDetail, findsOneWidget);
      expect(
        find.text('Paket merkezden alındı. Teslimat yolda.'),
        findsOneWidget,
      );
      expect(find.text(VolunteerLeaveIssue.forbidden.message), findsWidgets);
      expect(find.textContaining('raw server detail'), findsNothing);
      expect(leaveAction, findsNothing);
    },
  );

  testWidgets(
    'zaman aşımı sonrasında yeni POST yerine durum doğrulanır ve iptal kaydı gösterilir',
    (tester) async {
      personalFixture('PREPARING');
      api.onLeave = (options) {
        api.feeds['/tasks/mine'] = 500;
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await start(tester, stored: true);
      await openMyDelivery(tester);
      await confirmLeave(tester, 'Ulaşım sorunu');
      expect(find.text(VolunteerLeaveIssue.timeout.message), findsWidgets);
      expect(leaveAction, findsNothing);
      api.feeds['/tasks/mine'] = [];
      api.feeds['/tasks/mine?active_only=false'] = [
        personalDelivery('CANCELLED'),
      ];
      await tester.tap(find.text('Görev durumunu tekrar kontrol et'));
      await tester.pumpAndSettle();
      expect(api.leaveRequests, hasLength(1));
      expect(
        find.text('Görev iptal edildi. Teslimat süreci sona erdi.'),
        findsOneWidget,
      );
      expect(leaveAction, findsNothing);
    },
  );

  testWidgets('bırakma sırasında süresi dolan oturum girişe gider', (
    tester,
  ) async {
    personalFixture('ASSIGNED');
    api.onLeave = (_) => (401, 'Geçersiz oturum');
    await start(tester, stored: true);
    await openMyDelivery(tester);
    await confirmLeave(tester, 'Ulaşım sorunu');
    expect(loginButton, findsOneWidget);
    expect(personalDetail, findsNothing);
    expect(find.text(VolunteerLeaveIssue.session.message), findsOneWidget);
  });

  testWidgets(
    'başkasının teslimat bağlantısı görev bilgisi veya bırakma eylemi açmaz',
    (tester) async {
      personalFixture('ASSIGNED');
      final container = await start(tester, stored: true);
      container.read(appRouterProvider).go('/tasks/mine/24');
      await tester.pumpAndSettle();
      expect(
        find.text('Bu teslimat görevleriniz arasında bulunamadı.'),
        findsOneWidget,
      );
      expect(find.text('#TA-24'), findsNothing);
      expect(leaveAction, findsNothing);
      expect(api.leaveRequests, isEmpty);
    },
  );

  testWidgets('kişisel görev 320 dp ve büyük metinle kaydırılabilir', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    personalFixture('ASSIGNED');
    await start(tester, stored: true);
    await openMyDelivery(tester);
    final button = tester.getRect(leaveAction);
    final scrollable = find
        .descendant(of: personalDetail, matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      find.text('Teslimat Bilgileri'),
      230,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(leaveAction), button);
    await tester.tap(leaveAction);
    await tester.pumpAndSettle();
    expect(leaveReason, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'uygun görev kartları gerçek alanları ve arama sonuç sayılarını gösterir',
    (tester) async {
      api.role = 'VOLUNTEER';
      api.feeds['/tasks/available'] = [
        {
          ..._availableTask(8, 'HIGH'),
          'address': 'IŞIKLI Mahallesi',
          'center_name': 'İZMİR Yardım Merkezi',
        },
        {
          ..._availableTask(81, 'LOW'),
          'items': [
            {'name': 'Hijyen paketi', 'quantity': 2, 'unit': 'paket'},
          ],
        },
      ];
      await start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      expect(find.text('Uygun Görevler (2)'), findsOneWidget);
      expect(find.text('Görevlerim (0)'), findsOneWidget);
      expect(find.text('IŞIKLI Mahallesi'), findsOneWidget);
      expect(find.text('#TA-8'), findsOneWidget);
      expect(find.text('Merkez: İZMİR Yardım Merkezi'), findsOneWidget);
      expect(
        find.text('Merkez–teslimat (kuş uçuşu) · 4,1\u00a0km'),
        findsNWidgets(2),
      );
      expect(find.text('Su · 5 litre'), findsOneWidget);
      expect(find.text('8 kişi'), findsNWidgets(2));
      expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(2));
      for (final query in ['#TA-8', 'ta-8', 'ışıklı', 'izmir', 'BATTANİYE']) {
        await tester.enterText(taskSearch, query);
        await tester.pump();
        expect(find.text('Uygun Görevler (1)'), findsOneWidget, reason: query);
        expect(
          find.descendant(
            of: find.byType(VolunteerTaskCard),
            matching: find.text('#TA-8'),
          ),
          findsOneWidget,
        );
        expect(find.text('#TA-81'), findsNothing);
      }
      await tester.enterText(taskSearch, 'Karşılığı yok');
      await tester.pump();
      expect(find.text('Eşleşen görev bulunamadı.'), findsOneWidget);
      await tester.tap(find.byTooltip('Aramayı temizle'));
      await tester.pumpAndSettle();
      expect(find.text('Uygun Görevler (2)'), findsOneWidget);
    },
  );

  testWidgets(
    'görev durumu geçmişi açar ve iki sekmenin filtreleri bağımsız kalır',
    (tester) async {
      api.role = 'VOLUNTEER';
      api.feeds.addAll({
        '/tasks/available': [
          {..._availableTask(12, 'CRITICAL'), 'distance_km': 10},
          {..._availableTask(14, 'HIGH'), 'distance_km': 1.7},
        ],
        '/tasks/mine': [_personalTask(16, 'IN_TRANSIT')],
        '/tasks/mine?active_only=false': [
          _personalTask(16, 'IN_TRANSIT'),
          {
            ..._personalTask(
              18,
              'DELIVERED',
              deliveredAt: DateTime.utc(2026, 6, 8),
            ),
            'prepared_at': '2026-06-07T10:00:00Z',
            'picked_up_at': '2026-06-07T11:00:00Z',
          },
          {
            ..._personalTask(20, 'CANCELLED'),
            'cancelled_at': '2026-06-10T14:00:00+03:00',
          },
        ],
      });
      await start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      const history = '/tasks/mine?active_only=false';
      final historyBefore = api.taskCalls
          .where((path) => path == history)
          .length;
      await pickTaskFilters(tester, [
        'Merkezden teslimata en kısa kuş uçuşu mesafe',
      ]);
      expect(
        tester.getTopLeft(find.text('#TA-14')).dy,
        lessThan(tester.getTopLeft(find.text('#TA-12')).dy),
      );
      await pickTaskFilters(tester, ['Kritik'], active: true);
      expect(find.text('Uygun Görevler (1)'), findsOneWidget);
      expect(find.text('#TA-12'), findsOneWidget);
      await tester.tap(personalTaskTab);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Görev filtreleri'), findsOneWidget);
      expect(find.text('Görevlerim (1)'), findsOneWidget);
      expect(find.text('Yolda'), findsOneWidget);
      expect(find.text('#TA-18'), findsNothing);
      expect(find.text('#TA-20'), findsNothing);
      expect(
        api.taskCalls.where((path) => path == history),
        hasLength(historyBefore),
      );
      await pickTaskFilters(tester, ['Teslim edildi', 'En yeni önce']);
      expect(find.text('#TA-18'), findsOneWidget);
      expect(find.text('#TA-1018'), findsNothing);
      expect(find.text('#TA-16'), findsNothing);
      expect(find.textContaining('kuş uçuşu'), findsNothing);
      for (final label in [
        'Atanma:',
        'Hazırlanma:',
        'Merkezden alım:',
        'Teslim:',
      ]) {
        expect(find.textContaining(label), findsOneWidget);
      }
      await tester.tap(availableTaskTab);
      await tester.pumpAndSettle();
      expect(find.text('#TA-12'), findsOneWidget);
      expect(find.text('#TA-14'), findsNothing);
      await tester.tap(personalTaskTab);
      await tester.pumpAndSettle();
      expect(find.text('#TA-18'), findsOneWidget);
      await pickTaskFilters(tester, ['İptal edildi'], active: true);
      expect(find.text('#TA-20'), findsOneWidget);
      expect(find.textContaining('İptal:'), findsOneWidget);
      expect(
        api.taskCalls.where((path) => path == history),
        hasLength(historyBefore + 1),
      );
      await pickTaskFilters(tester, ['Temizle'], active: true);
      expect(find.text('#TA-16'), findsOneWidget);
      expect(find.text('#TA-20'), findsNothing);
    },
  );

  testWidgets(
    'görev listesi yükleme ve hatada sayı göstermez, tekrar dener ve yenilenir',
    (tester) async {
      final pending = Completer<Object>();
      api.role = 'VOLUNTEER';
      api.feeds['/tasks/available'] = pending.future;
      await start(tester, stored: true, settle: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(NavigationDestination, 'Görevler'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Yükleniyor'), findsOneWidget);
      expect(find.text('Uygun Görevler'), findsOneWidget);
      expect(find.text('Uygun Görevler (0)'), findsNothing);
      pending.complete(500);
      await tester.pumpAndSettle();
      expect(find.text('Liste yüklenemedi.'), findsOneWidget);
      expect(find.text('Uygun Görevler (0)'), findsNothing);
      api.feeds['/tasks/available'] = [];
      await tester.tap(find.text('Tekrar Dene'));
      await tester.pumpAndSettle();
      expect(find.text('Uygun Görevler (0)'), findsOneWidget);
      expect(find.text('Gösterilecek görev yok.'), findsOneWidget);
      api.feeds['/tasks/available'] = [_availableTask(15, 'HIGH')];
      final callsBefore = api.taskCalls.length;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(api.taskCalls.skip(callsBefore), ['/tasks/available']);
      expect(find.text('Uygun Görevler (1)'), findsOneWidget);
      expect(find.text('#TA-15'), findsOneWidget);
    },
  );

  testWidgets('hesap değişince kişisel görevler önceki oturumdan kalmaz', (
    tester,
  ) async {
    api.role = 'VOLUNTEER';
    api.feeds['/tasks/mine'] = [_personalTask(19, 'PREPARING')];
    final container = await start(tester, stored: true);
    await tapTab(tester, 'Görevler');
    await tester.tap(personalTaskTab);
    await tester.pumpAndSettle();
    expect(find.text('#TA-19'), findsOneWidget);
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    api = _Api(UniqueKey().toString())..role = 'VOLUNTEER';
    api.feeds['/tasks/mine'] = [_personalTask(23, 'ASSIGNED')];
    container.read(apiClientProvider).httpClientAdapter = api;
    await submit(tester);
    await tapTab(tester, 'Görevler');
    await tester.tap(personalTaskTab);
    await tester.pumpAndSettle();
    expect(find.text('#TA-19'), findsNothing);
    expect(find.text('#TA-23'), findsOneWidget);
    expect(find.text('Görev üstlenildi'), findsOneWidget);
  });

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets(
      'görev listesi $width dp, büyük metin ve güvenli alanda sığar',
      (tester) async {
        final inset = defaultTargetPlatform == TargetPlatform.iOS ? 59.0 : 26.0;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 720);
        tester.view.padding = FakeViewPadding(top: inset, bottom: 24);
        tester.view.viewPadding = tester.view.padding;
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        api.role = 'VOLUNTEER';
        api.feeds['/tasks/available'] = [
          {
            ..._availableTask(81, 'CRITICAL'),
            'address':
                'Yıldırım Mahallesi, Turan Sokak, sağlık çadırının yanındaki ikinci giriş',
          },
        ];
        await start(tester, stored: true);
        await tapTab(tester, 'Görevler');
        final top = tester.getTopLeft(availableTaskTab).dy;
        expect(top, inset + AppSpace.lg);
        expect(tester.getTopLeft(taskSearch).dy, greaterThan(top));
        expect(
          tester.getTopLeft(find.byType(VolunteerTaskCard)).dy,
          greaterThan(tester.getBottomLeft(taskSearch).dy),
        );
        final overlay = tester
            .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
              find
                  .ancestor(
                    of: taskSearch,
                    matching: find.byType(
                      AnnotatedRegion<SystemUiOverlayStyle>,
                    ),
                  )
                  .first,
            )
            .value;
        expect(overlay.statusBarIconBrightness, Brightness.dark);
        expect(overlay.statusBarBrightness, Brightness.light);
        expect(overlay.statusBarColor, Colors.transparent);
        expect(find.byType(NavigationDestination), findsNWidgets(3));
        await tester.enterText(taskSearch, 'Yıldırım');
        tester.view.viewInsets = const FakeViewPadding(bottom: 270);
        await tester.pumpAndSettle();
        expect(find.text('Uygun Görevler (1)'), findsOneWidget);
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();
        await pickTaskFilters(tester, [
          'Merkezden teslimata en kısa kuş uçuşu mesafe',
        ]);
        expect(find.text('Filtrele ve sırala'), findsNothing);
        expect(tester.takeException(), isNull);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }

  final nearbySwitch = find.widgetWithText(
    SwitchListTile,
    'Yakınımdaki Görevler',
  );

  void nearbyFixture(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 1500);
    addTearDown(tester.view.reset);
    api.role = 'VOLUNTEER';
    locations.devicePoint = const LatLng(0, 0);
    api.feeds['/tasks/available'] = [
      for (var id = 1; id <= 6; id++)
        {
          ..._availableTask(id, id == 2 ? 'LOW' : 'HIGH'),
          'center_id': id,
          'longitude': null,
          'latitude': null,
          'address': id == 1 ? 'Çınar Mahallesi' : 'Güney Mahallesi',
          'distance_km': 1.365,
        },
    ];
    api.feeds['/centers'] = [
      for (final (index, lat) in [0.0432, 0.132, 0.32, 0.6, 1.1, 91.0].indexed)
        {
          'id': index + 1,
          'name': 'Kuzey Dayanışma Merkezi',
          'latitude': lat,
          'longitude': 0,
          'address': 'Merkez adresi',
        },
    ];
  }

  Future<void> toggleNearby(WidgetTester tester) async {
    await tester.ensureVisible(nearbySwitch);
    await tester.tap(nearbySwitch);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'yakınlık açıkça etkinleşir, dört yarıçap uygulanır ve kapatma ile temizleme listeyi geri getirir',
    (tester) async {
      nearbyFixture(tester);
      await start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      expect(locations.locationCalls, 0);
      expect(api.feedCalls.where((path) => path == '/centers'), isEmpty);
      expect(tester.widget<SwitchListTile>(nearbySwitch).value, isFalse);
      expect(find.text('Uygun Görevler (6)'), findsOneWidget);

      await toggleNearby(tester);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '25 km'))
            .selected,
        isTrue,
      );
      expect(find.text('Uygun Görevler (2)'), findsOneWidget);
      expect(
        find.textContaining('1 görevin yardım merkezi konumu'),
        findsOneWidget,
      );
      for (final (radius, count) in [(10, 1), (50, 3), (100, 4), (25, 2)]) {
        await tester.tap(find.widgetWithText(ChoiceChip, '$radius km'));
        await tester.pumpAndSettle();
        expect(find.text('Uygun Görevler ($count)'), findsOneWidget);
      }
      await pickTaskFilters(tester, ['Yüksek'], active: true);
      await tester.enterText(taskSearch, 'GÜNEY');
      await tester.pumpAndSettle();
      expect(
        find.text('Seçilen mesafede uygun görev bulunamadı.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Aramayı temizle'));
      await tester.pumpAndSettle();
      expect(find.text('Uygun Görevler (1)'), findsOneWidget);
      await toggleNearby(tester);
      expect(find.text('Uygun Görevler (5)'), findsOneWidget);
      expect(find.text('#TA-3'), findsOneWidget);
      await toggleNearby(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, '100 km'));
      await tester.pumpAndSettle();
      await pickTaskFilters(tester, ['Temizle'], active: true);
      expect(tester.widget<SwitchListTile>(nearbySwitch).value, isFalse);
      expect(find.text('Uygun Görevler (6)'), findsOneWidget);
      await toggleNearby(tester);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '25 km'))
            .selected,
        isTrue,
      );
      expect(locations.locationCalls, 1);
      expect(api.feedCalls.where((path) => path == '/centers'), hasLength(1));
      await tester.tap(personalTaskTab);
      await tester.pumpAndSettle();
      expect(nearbySwitch, findsNothing);
    },
  );

  testWidgets(
    'yakın merkez sırası izin istemez, detay iki ayrı mesafeyi gösterir ve görev üstlenilir',
    (tester) async {
      nearbyFixture(tester);
      locations.devicePoint = const LatLng(0.1536, 0);
      api.onClaim = (_) {
        api.feeds['/tasks/available'] = [];
        api.feeds['/tasks/mine'] = [
          {..._personalTask(2, 'ASSIGNED'), 'id': 723},
        ];
        return {'delivery_id': 723};
      };
      await start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      await pickTaskFilters(tester, ['Bana en yakın merkez']);
      expect(locations.locationCalls, 0);
      expect(
        find.textContaining('Yakınlığa göre sıralamak için'),
        findsOneWidget,
      );
      await toggleNearby(tester);
      expect(
        tester.getTopLeft(find.text('#TA-2')).dy,
        lessThan(tester.getTopLeft(find.text('#TA-1')).dy),
      );
      expect(
        find.text('Merkeze uzaklığın: 2,4\u00a0km (kuş uçuşu)'),
        findsOneWidget,
      );
      await tester.tap(find.text('#TA-2'));
      await tester.pumpAndSettle();
      expect(find.text('Merkeze uzaklığın'), findsOneWidget);
      expect(find.text('2,4\u00a0km · Kuş uçuşu'), findsOneWidget);
      expect(find.text('1,365\u00a0km · Kuş uçuşu'), findsOneWidget);
      expect(locations.locationCalls, 1);
      expect(api.feedCalls.where((path) => path == '/centers'), hasLength(1));
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(api.claimRequests, [2]);
      expect(find.text('Görev başarıyla üstlenildi.'), findsOneWidget);
      expect(tester.widget<WorkListTab>(personalTaskTab).selected, isTrue);
      expect(find.textContaining('Merkeze uzaklığın'), findsNothing);
    },
  );

  for (final (name, error, message, settings) in [
    (
      'izin reddi',
      const LocationIssue('fixture', kind: LocationIssueKind.denied),
      'Konum izni verilmedi.',
      'Uygulama ayarları',
    ),
    (
      'kalıcı izin reddi',
      const LocationIssue('fixture', kind: LocationIssueKind.deniedForever),
      'Konum izni kapalı.',
      'Uygulama ayarları',
    ),
    (
      'konum servisi kapalı',
      const LocationIssue('fixture', kind: LocationIssueKind.servicesDisabled),
      'Konum hizmetleri kapalı.',
      'Konum ayarları',
    ),
    (
      'zaman aşımı',
      TimeoutException('fixture'),
      'Konum alınırken zaman aşımı oldu.',
      null,
    ),
    (
      'konum yok',
      const LocationIssue('fixture'),
      'Geçerli bir cihaz konumu alınamadı.',
      null,
    ),
  ]) {
    testWidgets(
      'yakınlık hatasında görevler açık kalır ve yeniden denenebilir ($name)',
      (tester) async {
        nearbyFixture(tester);
        locations.readDevicePoint = () async => throw error;
        await start(tester, stored: true);
        await tapTab(tester, 'Görevler');
        await toggleNearby(tester);
        expect(find.textContaining(message), findsOneWidget);
        expect(find.text('Uygun Görevler (6)'), findsOneWidget);
        expect(find.textContaining('Merkeze uzaklığın:'), findsNothing);
        expect(api.feedCalls.where((path) => path == '/centers'), isEmpty);
        if (settings != null) {
          await tester.tap(find.text(settings));
          await tester.pumpAndSettle();
          expect(
            locations.locationSettingsCalls,
            settings == 'Konum ayarları' ? 1 : 0,
          );
          expect(
            locations.appSettingsCalls,
            settings == 'Uygulama ayarları' ? 1 : 0,
          );
        }
        locations.readDevicePoint = null;
        await tester.tap(find.text('Konumu tekrar dene'));
        await tester.pumpAndSettle();
        expect(find.text('Uygun Görevler (2)'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'merkez API hatasında tüm görevler gösterilir ve GPS tekrarlanmadan merkezler yenilenir',
    (tester) async {
      nearbyFixture(tester);
      final centers = api.feeds['/centers']!;
      api.feeds['/centers'] = 500;
      await start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      await toggleNearby(tester);
      expect(
        find.textContaining('Yardım merkezi konumları yüklenemedi'),
        findsOneWidget,
      );
      expect(find.text('Uygun Görevler (6)'), findsOneWidget);
      api.feeds['/centers'] = centers;
      await tester.tap(find.text('Merkezleri tekrar yükle'));
      await tester.pumpAndSettle();
      expect(find.text('Uygun Görevler (2)'), findsOneWidget);
      expect(locations.locationCalls, 1);
      expect(api.feedCalls.where((path) => path == '/centers'), hasLength(2));
    },
  );

  testWidgets('tek GPS isteği çalışır ve eski sonuç yeni açılışa uygulanmaz', (
    tester,
  ) async {
    nearbyFixture(tester);
    final old = Completer<LatLng>();
    final pending = Completer<LatLng>();
    locations.readDevicePoint = () =>
        locations.locationCalls == 1 ? old.future : pending.future;
    final container = await start(tester, stored: true);
    await tapTab(tester, 'Görevler');
    await toggleNearby(tester);
    final controller = container.read(nearbyTasksProvider.notifier);
    await controller.refresh();
    expect(locations.locationCalls, 1);
    await toggleNearby(tester);
    await toggleNearby(tester);
    expect(locations.locationCalls, 1);
    old.complete(const LatLng(1, 0));
    await tester.pumpAndSettle();
    expect(locations.locationCalls, 2);
    expect(container.read(nearbyTasksProvider).point, isNull);
    pending.complete(const LatLng(0, 0));
    await tester.pumpAndSettle();
    expect(find.text('Uygun Görevler (2)'), findsOneWidget);
    locations.readDevicePoint = null;
    locations.devicePoint = const LatLng(0.6, 0);
    await tester.tap(find.text('Konumu yenile'));
    await tester.pumpAndSettle();
    expect(locations.locationCalls, 3);
    expect(find.text('#TA-4'), findsOneWidget);
    expect(find.text('#TA-1'), findsNothing);
    expect(api.feedCalls.where((path) => path == '/centers'), hasLength(1));
  });

  testWidgets(
    'çıkış cihaz konumunu temizler ve bekleyen GPS yanıtı sonraki hesaba geçmez',
    (tester) async {
      nearbyFixture(tester);
      final container = await start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      await toggleNearby(tester);
      expect(container.read(nearbyTasksProvider).point, const LatLng(0, 0));
      final pending = Completer<LatLng>();
      locations.readDevicePoint = () => pending.future;
      await tester.tap(find.text('Konumu yenile'));
      await tester.pumpAndSettle();
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(container.read(nearbyTasksProvider).point, isNull);
      api = _Api(UniqueKey().toString())..role = 'VOLUNTEER';
      container.read(apiClientProvider).httpClientAdapter = api;
      await submit(tester);
      await tapTab(tester, 'Görevler');
      pending.complete(const LatLng(1, 0));
      await tester.pumpAndSettle();
      final nearby = container.read(nearbyTasksProvider);
      expect(nearby.point, isNull);
      expect(nearby.enabled, isFalse);
      expect(nearby.radiusKm, 25);
      expect(api.feedCalls.where((path) => path == '/centers'), isEmpty);
    },
  );

  testWidgets('yakınlık kontrolleri 320 dp ve büyük yazıyla erişilebilir', (
    tester,
  ) async {
    nearbyFixture(tester);
    tester.view.physicalSize = const Size(320, 730);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, stored: true);
    await tapTab(tester, 'Görevler');
    await toggleNearby(tester);
    final radius = find.widgetWithText(ChoiceChip, '100 km');
    await tester.ensureVisible(radius);
    await tester.tap(radius);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(radius).selected, isTrue);
    final refresh = find.text('Konumu yenile');
    await tester.ensureVisible(refresh);
    expect(refresh.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Finder volunteerCount(String title, String value) => find.descendant(
    of: find.byKey(ValueKey(title)),
    matching: find.text(value),
  );

  testWidgets(
    'gönüllü paneli dört özeti ve ilk iki öncelikli görevi gösterir',
    (tester) async {
      tester.view.physicalSize = const Size(412, 980);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      api
        ..role = 'VOLUNTEER'
        ..centerless = true
        ..profileName = 'Deniz Kaya';
      api.feeds.addAll({
        '/tasks/available': [
          _availableTask(61, 'CRITICAL'),
          _availableTask(12, 'CRITICAL'),
          _availableTask(45, 'MEDIUM'),
        ],
        '/tasks/mine': [_personalTask(39, 'IN_TRANSIT')],
        '/tasks/mine?active_only=false': [
          _personalTask(39, 'IN_TRANSIT'),
          _personalTask(
            31,
            'DELIVERED',
            deliveredAt: DateTime(now.year, now.month, 1, 12).toUtc(),
          ),
          _personalTask(
            29,
            'DELIVERED',
            deliveredAt: DateTime(now.year, now.month, 0, 12).toUtc(),
          ),
          _personalTask(10, 'CANCELLED', deliveredAt: now.toUtc()),
        ],
      });
      await start(tester, stored: true);

      expect(
        find.textContaining('Merhaba Deniz Kaya', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Gönüllü'), findsOneWidget);
      expect(find.text('Aktif Görevim'), findsOneWidget);
      expect(find.text('Yolda'), findsOneWidget);
      expect(find.text('#TA-39'), findsOneWidget);
      expect(find.text('#TA-1039'), findsNothing);
      expect(
        find.text('Kuzey Dayanışma Merkezi – Kişisel görev teslimat adresi'),
        findsOneWidget,
      );
      expect(volunteerCount('Uygun Görevler', '3'), findsOneWidget);
      expect(volunteerCount('Kritik Görevler', '2'), findsOneWidget);
      expect(volunteerCount('Tamamlanan Görevler', '2'), findsOneWidget);
      expect(volunteerCount('Bu Ay Tamamlanan', '1'), findsOneWidget);
      Offset summaryPosition(String title) =>
          tester.getTopLeft(find.byKey(ValueKey(title)));
      final topLeft = summaryPosition('Uygun Görevler');
      final topRight = summaryPosition('Kritik Görevler');
      final bottomLeft = summaryPosition('Tamamlanan Görevler');
      final bottomRight = summaryPosition('Bu Ay Tamamlanan');
      expect(topLeft.dy, topRight.dy);
      expect(bottomLeft.dy, bottomRight.dy);
      expect(bottomLeft.dy, greaterThan(topLeft.dy));
      expect(topLeft.dx, bottomLeft.dx);
      expect(topRight.dx, bottomRight.dx);
      expect(topRight.dx, greaterThan(topLeft.dx));
      expect(
        api.taskCalls,
        unorderedEquals([
          '/tasks/available',
          '/tasks/mine',
          '/tasks/mine?active_only=false',
        ]),
      );
      expect(find.byType(VolunteerTaskPreview), findsNWidgets(2));
      expect(
        tester.getTopLeft(find.text('#TA-61')).dy,
        lessThan(tester.getTopLeft(find.text('#TA-12')).dy),
      );
      expect(find.text('#TA-45'), findsNothing);
      expect(find.text('8 kişi'), findsNWidgets(2));
      expect(find.text('Su · 5 litre, Battaniye · 2 adet'), findsNWidgets(3));

      await tester.tap(find.text('Aktif Görevim'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<VolunteerPersonalTaskDetailScreen>(
              find.byType(VolunteerPersonalTaskDetailScreen),
            )
            .deliveryId,
        1039,
      );
      expect(find.text('Kişisel görev teslimat adresi'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tümünü Gör'));
      await tester.pumpAndSettle();
      expect(tester.widget<WorkListTab>(availableTaskTab).selected, isTrue);
      expect(find.text('Güney Mahallesi'), findsWidgets);
    },
  );

  testWidgets(
    'gönüllü paneli yükleme, hata, yeniden deneme ve yenilemeyi destekler',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 980);
      addTearDown(tester.view.reset);
      final waiting = Completer<Object>();
      api.role = 'VOLUNTEER';
      api.feeds.addAll({
        '/tasks/available': waiting.future,
        '/tasks/mine': 500,
        '/tasks/mine?active_only=false': 500,
      });
      await start(tester, stored: true, settle: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Görevler yükleniyor…'), findsOneWidget);
      expect(volunteerCount('Uygun Görevler', '0'), findsNothing);
      waiting.complete(500);
      await tester.pumpAndSettle();
      expect(find.text('Aktif görev yüklenemedi.'), findsOneWidget);
      expect(find.text('Görev geçmişi yüklenemedi.'), findsOneWidget);
      expect(volunteerCount('Tamamlanan Görevler', '0'), findsNothing);
      expect(find.text('Görevler yüklenemedi.'), findsOneWidget);

      api.feeds.addAll({
        '/tasks/available': [],
        '/tasks/mine': [],
        '/tasks/mine?active_only=false': [],
      });
      final activeRetry = find.descendant(
        of: find.ancestor(
          of: find.text('Aktif görev yüklenemedi.'),
          matching: find.byType(Card),
        ),
        matching: find.text('Tekrar Dene'),
      );
      await tester.tap(activeRetry);
      await tester.pumpAndSettle();
      expect(find.text('Şu anda aktif göreviniz bulunmuyor.'), findsOneWidget);
      final beforeRefresh = api.taskCalls.length;
      await tester.drag(find.byType(ListView).first, const Offset(0, 340));
      await tester.pumpAndSettle();
      expect(
        api.taskCalls.skip(beforeRefresh),
        unorderedEquals([
          '/tasks/available',
          '/tasks/mine',
          '/tasks/mine?active_only=false',
        ]),
      );
      expect(find.text('Şu anda uygun görev bulunmuyor.'), findsOneWidget);
      expect(volunteerCount('Uygun Görevler', '0'), findsOneWidget);
      expect(volunteerCount('Tamamlanan Görevler', '0'), findsOneWidget);
      expect(find.byType(VolunteerActiveTaskCard), findsNothing);
      await tester.tap(find.text('Görevleri Gör'));
      await tester.pumpAndSettle();
      expect(tester.widget<WorkListTab>(availableTaskTab).selected, isTrue);
    },
  );

  testWidgets('gönüllü hesabı değişince önceki teslimat gösterilmez', (
    tester,
  ) async {
    api.role = 'VOLUNTEER';
    api.feeds['/tasks/mine'] = [_personalTask(19, 'PREPARING')];
    final container = await start(tester, stored: true);
    expect(find.text('#TA-19'), findsOneWidget);
    expect(find.text('Hazırlanıyor'), findsOneWidget);
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    api = _Api(UniqueKey().toString())
      ..role = 'VOLUNTEER'
      ..profileName = 'Selin Uzun'
      ..centerless = true;
    api.feeds['/tasks/mine'] = [_personalTask(20, 'ASSIGNED')];
    container.read(apiClientProvider).httpClientAdapter = api;
    await submit(tester);
    expect(find.text('#TA-19'), findsNothing);
    expect(find.text('#TA-20'), findsOneWidget);
    expect(find.text('Görev üstlenildi'), findsOneWidget);
    expect(
      find.textContaining('Merhaba Selin Uzun', findRichText: true),
      findsOneWidget,
    );
  });

  for (final (width, platform, topInset, bottomInset, scale) in [
    (320.0, TargetPlatform.android, 28.0, 20.0, 2.0),
    (360.0, TargetPlatform.iOS, 54.0, 34.0, 1.5),
    (412.0, TargetPlatform.iOS, 54.0, 34.0, 1.0),
  ]) {
    testWidgets(
      'gönüllü paneli $width dp ve $scale metin ölçeğinde kaydırılır ($platform)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 740);
        tester.view.padding = FakeViewPadding(
          top: topInset,
          bottom: bottomInset,
        );
        tester.view.viewPadding = tester.view.padding;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        api
          ..role = 'VOLUNTEER'
          ..profileName = 'Deniz Kaya Yıldırımoğlu';
        api.feeds.addAll({
          '/tasks/mine': [_personalTask(31, 'ASSIGNED')],
          '/tasks/available': [
            _availableTask(32, 'CRITICAL'),
            _availableTask(33, 'HIGH'),
          ],
        });
        await start(tester, stored: true);
        final welcome = find.textContaining(
          'Merhaba Deniz',
          findRichText: true,
        );
        expect(
          tester.getTopLeft(welcome).dy,
          closeTo(topInset + AppSpace.lg, 0.1),
        );
        final style = tester
            .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
              find
                  .ancestor(
                    of: find.byType(VolunteerHomeScreen),
                    matching: find.byType(
                      AnnotatedRegion<SystemUiOverlayStyle>,
                    ),
                  )
                  .first,
            )
            .value;
        expect(style.statusBarIconBrightness, Brightness.dark);
        expect(style.statusBarBrightness, Brightness.light);
        expect(style.statusBarColor, Colors.transparent);
        expect(find.byType(NavigationDestination), findsNWidgets(3));
        final requestReference = find.text('#TA-33');
        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          requestReference,
          200,
          scrollable: scrollable,
        );
        final position = tester.state<ScrollableState>(scrollable).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        final viewport = tester.getRect(scrollable);
        final reference = tester.getRect(requestReference);
        expect(reference.top, greaterThanOrEqualTo(viewport.top));
        expect(reference.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(tester.takeException(), isNull);
        final preview = find.ancestor(
          of: requestReference,
          matching: find.byType(VolunteerTaskPreview),
        );
        await tester.tap(preview);
        await tester.pumpAndSettle();
        expect(find.byType(VolunteerTaskDetailScreen), findsOneWidget);
        expect(find.text('#TA-33'), findsOneWidget);
      },
      variant: TargetPlatformVariant({platform}),
    );
  }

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
    expect(loginButton, findsOneWidget);
  });

  testWidgets(
    'liste beklerken yükleniyor görünür ve yenileme veriyi günceller',
    (tester) async {
      final response = Completer<Object>();
      api.feeds['/requests/mine'] = response.future;
      await start(tester, stored: true, settle: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(NavigationDestination, 'Talepler'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(myRequestsTab);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      response.complete([]);
      await tester.pumpAndSettle();
      expect(find.text('Gösterilecek talep yok.'), findsOneWidget);

      api.feeds['/requests/mine'] = [
        {
          'id': 15,
          'urgency': 'LOW',
          'status': 'MATCHED',
          'address': 'Yeni adres',
        },
      ];
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 320));
      await tester.pumpAndSettle();
      expect(find.text('Yeni adres'), findsOneWidget);
      expect(find.text('Eşleşti'), findsOneWidget);
    },
  );

  const water = {'code': 'WATER', 'name': 'Su', 'unit': 'litre'};
  const blanket = {'code': 'BLANKET', 'name': 'Battaniye', 'unit': 'adet'};

  for (final role in ['ATTENDANT', 'VOLUNTEER']) {
    testWidgets('$role ana sekmeleri güvenli alana uygun başlar', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);
      api.role = role;
      api.feeds['/categories'] = [water];
      await start(tester, stored: true);

      final tabs = role == 'ATTENDANT'
          ? ['Ana Sayfa', 'Talepler', 'Yeni Talep', 'Profil']
          : ['Ana Sayfa', 'Görevler', 'Profil'];
      for (final tab in tabs) {
        await tapTab(tester, tab);
        expect(find.byType(AppBar), findsNothing, reason: tab);

        final firstContent = switch (tab) {
          'Ana Sayfa' when role == 'ATTENDANT' => find.text('Hoş geldiniz'),
          'Profil' => find.descendant(
            of: find.byType(ProfileContent),
            matching: find.byType(CircleAvatar),
          ),
          'Talepler' => openRequestsTab,
          'Görevler' => availableTaskTab,
          'Yeni Talep' => find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.label == 'Talep adımı 1 / 3: İhtiyaç',
          ),
          'Ana Sayfa' => find.textContaining(
            'Merhaba Ayşe Yılmaz',
            findRichText: true,
          ),
          _ => throw StateError('Bilinmeyen sekme: $tab'),
        };
        final expectedTop = tab == 'Profil' ? 48 : 40;
        expect(tester.getTopLeft(firstContent).dy, expectedTop, reason: tab);
      }
    });
  }

  testWidgets(
    'ana sekmeler geçişlerde Yeni Talep zeminini ve koyu durum simgelerini kullanır',
    (tester) async {
      final inset = defaultTargetPlatform == TargetPlatform.iOS ? 59.0 : 24.0;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(top: inset);
      tester.view.viewPadding = tester.view.padding;
      addTearDown(tester.view.reset);
      await start(tester, stored: true);

      for (final tab in ['Yeni Talep', 'Ana Sayfa', 'Profil', 'Talepler']) {
        await tapTab(tester, tab);
        final scaffoldFinder = find.byType(Scaffold);
        final scaffold = tester.widget<Scaffold>(scaffoldFinder);
        final background =
            scaffold.backgroundColor ??
            Theme.of(tester.element(scaffoldFinder)).scaffoldBackgroundColor;
        final style = tester
            .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
              find.ancestor(
                of: scaffoldFinder,
                matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
              ),
            )
            .value;
        expect(tester.getTopLeft(scaffoldFinder).dy, 0, reason: tab);
        expect(scaffold.body, isA<SafeArea>(), reason: tab);
        expect(background, AppPalette.canvas, reason: tab);
        expect(style.statusBarColor, Colors.transparent, reason: tab);
        expect(style.statusBarIconBrightness, Brightness.dark, reason: tab);
        expect(style.statusBarBrightness, Brightness.light, reason: tab);
      }

      expect(tester.getTopLeft(openRequestsTab).dy, inset + AppSpace.lg);
      expect(find.text('Talepler'), findsOneWidget);
      expect(
        find.text('Yardım taleplerini görüntüleyin ve durumlarını takip edin.'),
        findsNothing,
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  Future<void> field(WidgetTester tester, String label, String value) async {
    final labeled = find.byKey(ValueKey(label));
    final finder = labeled.evaluate().isEmpty
        ? find.widgetWithText(TextField, label)
        : labeled;
    await tester.ensureVisible(finder);
    await tester.enterText(finder, value);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, String label) async {
    final finder = find.text(label);
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
  }

  Future<void> pickCategories(WidgetTester tester, List<String> labels) async {
    await tapVisible(tester, 'İhtiyaç Ekle');
    await tester.pumpAndSettle();
    for (final label in labels) {
      await tapVisible(tester, label);
    }
    await tester.tap(find.textContaining('Seçimleri Uygula'));
    await tester.pumpAndSettle();
  }

  Future<void> nextStep(WidgetTester tester) async {
    await tapVisible(tester, 'Devam Et');
    await tester.pumpAndSettle();
  }

  Future<void> confirmDevice(WidgetTester tester) async {
    await tapVisible(tester, 'Bulunduğum Konumu Kullan');
    await tester.pumpAndSettle();
    expect(find.text('Cihaz konumu onaylansın mı?'), findsOneWidget);
    await tapVisible(tester, 'Konumu Onayla');
    await tester.pumpAndSettle();
  }

  Future<void> startLocation(WidgetTester tester) async {
    api.feeds['/categories'] = [water];
    await start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, ['Su']);
    await nextStep(tester);
    await tapVisible(tester, 'Adresi Gir');
    await tester.pumpAndSettle();
    await field(tester, 'İl', 'Eski İl');
    await field(tester, 'Mahalle / Köy', 'Eski Mahalle');
  }

  Future<void> submitRequest(WidgetTester tester) async {
    await tapVisible(tester, 'Talebi Oluştur');
    await tester.pumpAndSettle();
  }

  const firstPin = LatLng(38.5, 27.7);
  const correctedPin = LatLng(38.51, 27.71);

  Future<void> enterBuildingAddress(WidgetTester tester) async {
    await startLocation(tester);
    await field(tester, 'İl', 'Manisa');
    await field(tester, 'İlçe', 'Turgutlu');
    await field(tester, 'Mahalle / Köy', '');
    await field(tester, 'Cadde / Sokak / Mevki', 'Turan Sokak');
    await field(tester, 'Bina / Kapı No (isteğe bağlı)', '7');
    await field(tester, 'Ek adres tarifi (isteğe bağlı)', 'Okulun yanı');
    locations.lookupCandidates = [firstPin];
    locations.reverseThoroughfare = 'Turan Sokak';
  }

  Future<void> selectPin(
    WidgetTester tester,
    String action,
    LatLng selected,
  ) async {
    await tapVisible(tester, action);
    await tester.pumpAndSettle();
    final map = find.byType(DeliveryMapScreen);
    expect(map, findsOneWidget);
    // Return the explicitly chosen marker without depending on a live tile server.
    Navigator.of(tester.element(map)).pop(selected);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'elle girilen adres, düzeltilen harita noktasıyla değiştirilmeden gönderilir',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await enterBuildingAddress(tester);
      locations.reverseThoroughfare = 'Sakarya Sokak';
      locations.reverseNumber = '47';
      await tapVisible(tester, 'Adresi Ara');
      await tester.pumpAndSettle();
      final map = find.byType(DeliveryMapScreen);
      expect(tester.widget<DeliveryMapScreen>(map).candidates, [firstPin]);
      expect(
        find.textContaining('Adres sonucu yaklaşık olabilir'),
        findsOneWidget,
      );
      expect(
        locations.queriedAddress,
        'Turan Sokak, No: 7, Turgutlu, Manisa, Türkiye',
      );
      expect(api.submissions, isEmpty);

      Navigator.of(tester.element(map)).pop(correctedPin);
      await tester.pumpAndSettle();
      expect(locations.reverseGeocodedPoint, isNull);
      expect(find.text('Turan Sokak, No: 7, Turgutlu, Manisa'), findsOneWidget);
      expect(find.text('Adres uyuşmazlığı'), findsNothing);
      await tapVisible(tester, 'Ek adres bilgileri bu noktaya ait');
      await nextStep(tester);
      await field(tester, 'Açıklama (isteğe bağlı)', 'Yardım gerekli');
      await submitRequest(tester);
      expect(api.submissions.single, {
        'latitude': correctedPin.latitude,
        'longitude': correctedPin.longitude,
        'items': [
          {'category_code': 'WATER', 'quantity': 1},
        ],
        'people_number': 1,
        'urgency': 'MEDIUM',
        'address': 'Turan Sokak, No: 7, Turgutlu, Manisa',
        'description': 'Yardım gerekli\nEk adres tarifi: Okulun yanı',
        'contact_name': null,
        'contact_phone': null,
      });
      expect(find.text('Talep oluşturuldu. Talep no: 42'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('yaklaşık adres sonucu ve iptal edilen harita onay sayılmaz', (
    tester,
  ) async {
    await enterBuildingAddress(tester);
    await tapVisible(tester, 'Adresi Ara');
    await tester.pumpAndSettle();
    final map = find.byType(DeliveryMapScreen);
    expect(tester.widget<DeliveryMapScreen>(map).candidates, [firstPin]);
    Navigator.of(tester.element(map)).pop();
    await tester.pumpAndSettle();
    await nextStep(tester);
    expect(find.textContaining('teslimat noktasını onaylayın'), findsOneWidget);
    expect(find.text('Talebi Oluştur'), findsNothing);
    expect(api.submissions, isEmpty);
    final door = find.byKey(const ValueKey('Bina / Kapı No (isteğe bağlı)'));
    expect(tester.widget<TextFormField>(door).controller?.text, '7');
  });

  for (final lookupFails in [false, true]) {
    testWidgets(
      'adres araması sonuç vermezse haritadan seçim taslağı korur (hata: $lookupFails)',
      (tester) async {
        await enterBuildingAddress(tester);
        locations.lookupCandidates = [];
        locations.lookupFails = lookupFails;
        locations.reverseFails = true;
        await tapVisible(tester, 'Adresi Ara');
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Girdiğiniz adres saklandı'),
          findsOneWidget,
        );
        expect(find.byType(DeliveryMapScreen), findsNothing);
        await nextStep(tester);
        expect(find.text('Talebi Oluştur'), findsNothing);
        await selectPin(tester, 'Haritadan Seç', correctedPin);
        expect(
          find.text('Turan Sokak, No: 7, Turgutlu, Manisa'),
          findsOneWidget,
        );
        expect(locations.reverseGeocodedPoint, isNull);
        await nextStep(tester);
        await submitRequest(tester);
        expect(
          api.submissions.single,
          containsPair('latitude', correctedPin.latitude),
        );
        expect(
          api.submissions.single,
          containsPair('longitude', correctedPin.longitude),
        );
        expect(
          api.submissions.single,
          containsPair('address', 'Turan Sokak, No: 7, Turgutlu, Manisa'),
        );
      },
    );
  }

  testWidgets('adres düzenlenince eski teslimat onayı kullanılamaz', (
    tester,
  ) async {
    await enterBuildingAddress(tester);
    await selectPin(tester, 'Adresi Ara', firstPin);
    await nextStep(tester);
    await field(tester, 'Kişi Sayısı', '4');
    await tapVisible(tester, 'Geri');
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Adresi Düzenle ve Yeniden Doğrula');
    await tester.pumpAndSettle();
    final door = find.byKey(const ValueKey('Bina / Kapı No (isteğe bağlı)'));
    expect(tester.widget<TextFormField>(door).controller?.text, '7');
    expect(find.text('Okulun yanı'), findsOneWidget);
    await field(tester, 'Bina / Kapı No (isteğe bağlı)', '8');
    await nextStep(tester);
    expect(find.textContaining('teslimat noktasını onaylayın'), findsOneWidget);
    expect(find.text('Talebi Oluştur'), findsNothing);
    expect(api.submissions, isEmpty);

    await selectPin(tester, 'Adresi Ara', correctedPin);
    await nextStep(tester);
    await submitRequest(tester);
    expect(api.submissions.single, containsPair('people_number', 4));
    expect(
      api.submissions.single,
      containsPair('latitude', correctedPin.latitude),
    );
    expect(
      api.submissions.single,
      containsPair('longitude', correctedPin.longitude),
    );
    expect(
      api.submissions.single,
      containsPair('address', 'Turan Sokak, No: 8, Turgutlu, Manisa'),
    );
  });

  testWidgets(
    'başka nokta seçimi eski onayı temizler ve tarifi yeni noktaya bağlar',
    (tester) async {
      await enterBuildingAddress(tester);
      await selectPin(tester, 'Adresi Ara', firstPin);
      await tapVisible(tester, 'Konumu Değiştir');
      await tester.pumpAndSettle();
      await nextStep(tester);
      expect(find.text('Talebi Oluştur'), findsNothing);

      locations.reverseFails = true;
      await selectPin(tester, 'Haritadan Seç', correctedPin);
      expect(locations.reverseGeocodedPoint, correctedPin);
      expect(
        find.textContaining('Bu noktanın adresi bulunamadı'),
        findsOneWidget,
      );
      await nextStep(tester);
      expect(find.text('Talebi Oluştur'), findsNothing);
      expect(api.submissions, isEmpty);

      const directions = 'Sağlık çadırının girişi';
      await field(tester, 'Onaylanan Noktanın Adresi veya Tarifi', directions);
      await nextStep(tester);
      await submitRequest(tester);
      expect(
        api.submissions.single,
        containsPair('latitude', correctedPin.latitude),
      );
      expect(
        api.submissions.single,
        containsPair('longitude', correctedPin.longitude),
      );
      expect(api.submissions.single, containsPair('address', directions));
    },
  );

  testWidgets('haritadan dönen nokta önceki adresi geçersiz kılar', (
    tester,
  ) async {
    await startLocation(tester);
    await field(tester, 'Ek adres tarifi (isteğe bağlı)', 'Okulun yanı');
    locations.reverseAddress = 'Haritada seçilen mahalle';
    const mapPoint = LatLng(37.04, 35.32);
    await tapVisible(tester, 'Haritadan Seç');
    await tester.pumpAndSettle();
    final map = find.byType(DeliveryMapScreen);
    expect(
      find.descendant(of: map, matching: find.byType(AppBar)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: map, matching: find.byType(BackButton)),
      findsOneWidget,
    );
    // Exercise the map route's confirmed result without a live tile server.
    Navigator.of(tester.element(map)).pop(mapPoint);
    await tester.pumpAndSettle();
    expect(locations.reverseGeocodedPoint, mapPoint);
    expect(find.text(locations.reverseAddress), findsOneWidget);
    expect(find.text('Eski Mahalle'), findsNothing);
    await tapVisible(tester, 'Ek adres bilgileri bu noktaya ait');
    await nextStep(tester);
    await submitRequest(tester);
    expect(api.submissions.single, containsPair('latitude', mapPoint.latitude));
    expect(
      api.submissions.single,
      containsPair('longitude', mapPoint.longitude),
    );
    expect(
      api.submissions.single,
      containsPair('address', locations.reverseAddress),
    );
    expect(
      api.submissions.single,
      containsPair('description', 'Ek adres tarifi: Okulun yanı'),
    );
  });

  testWidgets(
    'cihazdan onaylanan nokta eski adresi ve ek bilgileri devralmaz',
    (tester) async {
      await startLocation(tester);
      await field(tester, 'Ek adres tarifi (isteğe bağlı)', 'Önceki tarif');
      locations.reverseAddress = 'Cihaz konumunun adresi';
      await confirmDevice(tester);
      expect(locations.reverseGeocodedPoint, locations.devicePoint);
      expect(find.text(locations.reverseAddress), findsOneWidget);
      await nextStep(tester);
      await submitRequest(tester);
      expect(
        api.submissions.single,
        containsPair('latitude', locations.devicePoint.latitude),
      );
      expect(
        api.submissions.single,
        containsPair('longitude', locations.devicePoint.longitude),
      );
      expect(
        api.submissions.single,
        containsPair('address', locations.reverseAddress),
      );
      expect(api.submissions.single, containsPair('description', null));
    },
  );

  testWidgets('adresi düzenlemek yeniden konum onayı gerektirir', (
    tester,
  ) async {
    await startLocation(tester);
    await confirmDevice(tester);
    await nextStep(tester);
    await field(tester, 'Kişi Sayısı', '4');
    await tapVisible(tester, 'Geri');
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Adresi Düzenle ve Yeniden Doğrula');
    await tester.pumpAndSettle();
    expect(find.text('Eski Mahalle'), findsOneWidget);
    await field(tester, 'Mahalle / Köy', 'Yeni Mahalle');
    await nextStep(tester);
    expect(find.textContaining('teslimat noktasını onaylayın'), findsOneWidget);
    expect(find.text('Talebi Oluştur'), findsNothing);
    expect(api.submissions, isEmpty);
    locations.devicePoint = const LatLng(38.02, 36.01);
    locations.reverseAddress = 'Yeni Mahalle, doğrulanan adres';
    await confirmDevice(tester);
    await nextStep(tester);
    await submitRequest(tester);
    expect(api.submissions.single, containsPair('people_number', 4));
    expect(
      api.submissions.single,
      containsPair('latitude', locations.devicePoint.latitude),
    );
    expect(
      api.submissions.single,
      containsPair('longitude', locations.devicePoint.longitude),
    );
    expect(
      api.submissions.single,
      containsPair('address', locations.reverseAddress),
    );
  });

  testWidgets('adres çözümlenemezse onaylanan noktaya ait yeni tarif gerekir', (
    tester,
  ) async {
    await startLocation(tester);
    locations.reverseFails = true;
    await confirmDevice(tester);
    expect(find.text('Teslimat noktası onaylandı'), findsOneWidget);
    expect(find.text('Eski Mahalle'), findsNothing);
    expect(
      find.textContaining('Bu noktanın adresi bulunamadı'),
      findsOneWidget,
    );
    await nextStep(tester);
    expect(
      find.text('Bu noktaya ait adresi veya teslimat tarifini girin.'),
      findsOneWidget,
    );
    expect(api.submissions, isEmpty);
    const directions = 'Köy meydanındaki sağlık çadırı';
    await field(tester, 'Onaylanan Noktanın Adresi veya Tarifi', directions);
    await nextStep(tester);
    await submitRequest(tester);
    expect(
      api.submissions.single,
      containsPair('latitude', locations.devicePoint.latitude),
    );
    expect(
      api.submissions.single,
      containsPair('longitude', locations.devicePoint.longitude),
    );
    expect(api.submissions.single, containsPair('address', directions));
  });

  testWidgets('yardım kalemleri panelden seçilir ve formda kaldırılabilir', (
    tester,
  ) async {
    api.feeds['/categories'] = [water, water, blanket];
    await start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    expect(find.byType(CheckboxListTile), findsNothing);
    await pickCategories(tester, ['Su', 'Battaniye']);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.byKey(const ValueKey('Battaniye Miktarı')), findsOneWidget);
    await field(tester, 'Su Miktarı', '12');
    final waterField = find.byKey(const ValueKey('Su Miktarı'));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('WATER')),
        matching: find.text('litre'),
      ),
      findsOneWidget,
    );
    final remove = find.byTooltip('Battaniye kalemini kaldır');
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Battaniye Miktarı')), findsNothing);
    await pickCategories(tester, []);
    expect(tester.widget<TextField>(waterField).controller?.text, '12');
  });

  testWidgets('miktar okları ve elle giriş aynı değeri günceller', (
    tester,
  ) async {
    api.feeds['/categories'] = [water];
    await start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, ['Su']);

    final quantity = find.byKey(const ValueKey('Su Miktarı'));
    final increase = find.byTooltip('Su miktarını artır');
    final decrease = find.byTooltip('Su miktarını azalt');
    String value() => tester.widget<TextField>(quantity).controller!.text;
    IconButton decreaseButton() => tester.widget(
      find.ancestor(of: decrease, matching: find.byType(IconButton)).first,
    );

    expect(value(), '1');
    expect(decreaseButton().onPressed, isNull);
    expect(tester.getSize(find.byType(QuantitySelector)), const Size(100, 64));
    expect(tester.getSize(increase), const Size(44, 32));
    expect(tester.getSize(decrease), const Size(44, 32));
    expect(
      tester.getRect(increase).bottom,
      lessThanOrEqualTo(tester.getRect(decrease).top),
    );
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(value(), '2');
    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(value(), '1');
    expect(decreaseButton().onPressed, isNull);

    expect(
      tester.widget<TextField>(quantity).keyboardType,
      TextInputType.number,
    );
    await field(tester, 'Su Miktarı', '125000');
    expect(value(), '125000');
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(value(), '125001');

    await nextStep(tester);
    expect(find.text('Yardım nereye ulaştırılacak?'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tapVisible(tester, 'Geri');
    await tester.pumpAndSettle();
    expect(value(), '125001');
    await tester.ensureVisible(decrease);
    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(value(), '125000');
  });

  testWidgets('dar ekranda büyük yazı ile miktar ve kaldırma alt satıra iner', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const name = 'Uzun süre dayanabilen hazır yemek paketi';
    api.feeds['/categories'] = [
      {'code': 'MEAL', 'name': name, 'unit': 'paket'},
    ];
    await start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, [name]);

    final itemName = find.text(name);
    final quantity = find.byKey(const ValueKey('$name Miktarı'));
    final remove = find.byTooltip('$name kalemini kaldır');
    expect(tester.widget<Text>(itemName).maxLines, isNull);
    expect(
      tester.getTopLeft(quantity).dy,
      greaterThan(tester.getBottomLeft(itemName).dy),
    );
    expect(
      tester.getRect(remove).center.dy,
      lessThanOrEqualTo(tester.getBottomLeft(quantity).dy),
    );
    expect(
      tester.getSize(find.byTooltip('$name miktarını artır')),
      const Size(48, 48),
    );
    expect(
      tester.getSize(find.byTooltip('$name miktarını azalt')),
      const Size(48, 48),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('kişi sayısı oklarla düzenlenir ve talebe doğru yazılır', (
    tester,
  ) async {
    api.feeds['/categories'] = [water];
    await start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, ['Su']);
    await nextStep(tester);
    await confirmDevice(tester);
    await nextStep(tester);

    final fieldFinder = find.byKey(const ValueKey('Kişi Sayısı'));
    final increase = find.byTooltip('Kişi sayısını artır');
    final decrease = find.byTooltip('Kişi sayısını azalt');
    String count() => tester.widget<TextField>(fieldFinder).controller!.text;

    expect(count(), '1');
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(count(), '2');
    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(count(), '1');
    await field(tester, 'Kişi Sayısı', '5');
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(count(), '6');

    await tapVisible(tester, 'Geri');
    await tester.pumpAndSettle();
    await nextStep(tester);
    expect(count(), '6');
    await submitRequest(tester);
    expect(api.submissions.single, containsPair('people_number', 6));
  });

  for (final width in [320.0, 360.0, 412.0]) {
    for (final scale in [1.0, 1.4]) {
      testWidgets(
        'Yeni Talep üç adımı ${width.toInt()} dp ve $scale yazı ölçeğinde sığar',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 700);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          const itemName = 'Bebek bakım paketi';
          api.feeds['/categories'] = [
            {'code': 'BABY', 'name': itemName, 'unit': 'paket'},
          ];
          await start(tester, stored: true);
          await tapTab(tester, 'Yeni Talep');
          await pickCategories(tester, [itemName]);

          final selector = find.byType(QuantitySelector);
          final selectorSize = scale == 1.0
              ? const Size(100, 64)
              : const Size(136, 96);
          expect(tester.getSize(selector), selectorSize);
          expect(tester.widget<Text>(find.text(itemName)).maxLines, isNull);
          expect(find.byType(AppBar), findsNothing);
          final action = find.widgetWithText(FilledButton, 'Devam Et');
          expect(tester.getSize(action).width, width - 40);
          expect(tester.getSize(action).height, greaterThanOrEqualTo(52));
          expect(tester.takeException(), isNull);

          await nextStep(tester);
          expect(find.text('Teslimat noktasını belirleyin.'), findsOneWidget);
          for (final label in [
            'Adresi Gir',
            'Haritadan Seç',
            'Bulunduğum Konumu Kullan',
          ]) {
            expect(
              tester.getSize(find.widgetWithText(ListTile, label)).height,
              greaterThanOrEqualTo(72),
            );
          }
          final back = find.widgetWithText(OutlinedButton, 'Geri');
          expect(tester.getSize(back), tester.getSize(action));
          expect(tester.takeException(), isNull);
          await confirmDevice(tester);
          await nextStep(tester);

          expect(
            find.text('Yardımın önceliğini ve kapsamını belirtin.'),
            findsOneWidget,
          );
          expect(tester.getSize(selector), selectorSize);
          final submit = find.widgetWithText(FilledButton, 'Talebi Oluştur');
          expect(tester.getSize(back), tester.getSize(submit));
          tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          await tester.pumpAndSettle();
          await field(tester, 'Afetzede Telefonu (isteğe bağlı)', '5551234567');
          expect(submit.hitTestable(), findsOneWidget);
          expect(tester.getSize(back), tester.getSize(submit));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Android formu kayarken esnemez ve alt gezinme sabit kalır', (
    tester,
  ) async {
    expect(defaultTargetPlatform, TargetPlatform.android);
    api.feeds['/categories'] = [water, blanket];
    await start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');

    final scroll = find.byType(SingleChildScrollView);
    final heading = find.text('Hangi yardımlara ihtiyaç var?');
    expect(find.byType(AppBar), findsNothing);
    final viewport = tester.getRect(scroll);
    final navBar = tester.getRect(find.byType(NavigationBar));
    final startHeading = tester.getRect(heading);
    final submit = find.widgetWithText(FilledButton, 'Devam Et');
    final actionBounds = tester.getRect(submit);
    expect(submit.hitTestable(), findsOneWidget);
    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 90));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    expect(tester.getRect(heading), startHeading);
    await gesture.moveBy(const Offset(0, -180));
    await gesture.up();
    await tester.pumpAndSettle();

    await tester.drag(scroll, const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(submit.hitTestable(), findsOneWidget);
    expect(navBar.top - tester.getRect(submit).bottom, greaterThanOrEqualTo(8));
    expect(tester.getRect(submit), actionBounds);
    expect(tester.getRect(scroll), viewport);
    expect(tester.getRect(find.byType(NavigationBar)), navBar);
  });

  testWidgets('hızlı kaydırma parmak kalktıktan sonra ivmeyle devam eder', (
    tester,
  ) async {
    expect(defaultTargetPlatform, TargetPlatform.android);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    api.feeds['/categories'] = [water, blanket];
    await start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, ['Su']);
    await nextStep(tester);
    await tapVisible(tester, 'Adresi Gir');
    await tester.pumpAndSettle();

    final form = find.byType(SingleChildScrollView);
    final scrollable = find
        .descendant(of: form, matching: find.byType(Scrollable))
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    final formBounds = tester.getRect(form);
    expect(find.byType(AppBar), findsNothing);
    final navBarBounds = tester.getRect(find.byType(NavigationBar));
    final beforeGesture = position.pixels;

    await tester.flingFrom(
      formBounds.topLeft + const Offset(8, 120),
      const Offset(0, -100),
      2200,
    );
    final atRelease = position.pixels;
    final dragDelta = atRelease - beforeGesture;
    expect(dragDelta, greaterThan(0));
    expect(dragDelta, lessThanOrEqualTo(100));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(position.pixels - atRelease, greaterThan(60));
    await tester.pumpAndSettle();
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    expect(tester.getRect(form), formBounds);
    expect(tester.getRect(find.byType(NavigationBar)), navBarBounds);
  });

  testWidgets(
    'dar ekranda klavye açıkken form bilgileri ve gönderim düğmesi erişilebilir',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      api.feeds['/categories'] = [water];
      await start(tester, stored: true);
      await tapTab(tester, 'Yeni Talep');
      await pickCategories(tester, ['Su']);
      await field(tester, 'Su Miktarı', '12');
      await nextStep(tester);
      await confirmDevice(tester);
      await nextStep(tester);
      await field(tester, 'Afetzede Telefonu (isteğe bağlı)', '5551234567');
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);

      final submit = find.widgetWithText(FilledButton, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(submit.hitTestable(), findsOneWidget);
      expect(tester.getRect(submit).bottom, lessThan(400));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, 80),
      );
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text('5551234567'), findsOneWidget);

      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      await tapVisible(tester, 'Geri');
      await tester.pumpAndSettle();
      await tapVisible(tester, 'Geri');
      await tester.pumpAndSettle();
      expect(find.text('12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('kategori, miktar ve konum onayı devam etmeden doğrulanır', (
    tester,
  ) async {
    api.feeds['/categories'] = [water, water, blanket];
    await start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    expect(find.text('Su'), findsNothing);
    await nextStep(tester);
    expect(find.text('En az bir ihtiyaç kalemi ekleyin.'), findsOneWidget);
    await pickCategories(tester, ['Su']);
    await field(tester, 'Su Miktarı', '0');
    await nextStep(tester);
    expect(find.text('En az 1 tam sayı girin.'), findsOneWidget);
    await field(tester, 'Su Miktarı', '4');
    await nextStep(tester);
    expect(find.text('Yardım nereye ulaştırılacak?'), findsOneWidget);
    await nextStep(tester);
    expect(find.textContaining('teslimat noktasını onaylayın'), findsOneWidget);
    await tapVisible(tester, 'Adresi Gir');
    await tester.pumpAndSettle();
    await field(tester, 'İl', 'Hatay');
    await field(tester, 'Mahalle / Köy', 'Örnek Köy');
    await tapVisible(tester, 'Adresi Ara');
    await tester.pumpAndSettle();
    expect(locations.queriedAddress, 'Örnek Köy, Hatay, Türkiye');
    expect(find.textContaining('Adres bulunamadı'), findsOneWidget);
    expect(find.text('Örnek Köy'), findsOneWidget);
    expect(find.text('Haritadan Seç'), findsOneWidget);
    expect(find.text('Enlem'), findsNothing);
    expect(find.text('Boylam'), findsNothing);
    await tapVisible(tester, 'Bulunduğum Konumu Kullan');
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Vazgeç');
    await tester.pumpAndSettle();
    expect(find.text('Teslimat noktası onaylandı'), findsNothing);
    expect(api.submissions, isEmpty);
  });

  testWidgets(
    'merkezsiz görevli gönderir, hata formu korur ve başarı listeleri yeniler',
    (tester) async {
      api.centerless = true;
      api.feeds['/categories'] = [water, water, blanket];
      api.creationResponse = 500;
      final container = await start(tester, stored: true);
      final open = container.listen(
        workFeedProvider(WorkFeed.openRequests),
        (_, _) {},
      );
      final mine = container.listen(
        workFeedProvider(WorkFeed.myRequests),
        (_, _) {},
      );
      addTearDown(open.close);
      addTearDown(mine.close);
      await tapTab(tester, 'Yeni Talep');
      await pickCategories(tester, ['Su', 'Battaniye']);
      await field(tester, 'Su Miktarı', '10');
      await field(tester, 'Battaniye Miktarı', '4');
      await nextStep(tester);
      expect(find.text('Yardım nereye ulaştırılacak?'), findsOneWidget);
      await confirmDevice(tester);
      expect(find.text('Teslimat noktası onaylandı'), findsOneWidget);
      await nextStep(tester);
      expect(find.text('Talep detayları'), findsOneWidget);
      await field(tester, 'Kişi Sayısı', '0');
      await tapVisible(tester, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(find.text('En az 1 tam sayı girin.'), findsOneWidget);
      expect(api.submissions, isEmpty);
      await field(tester, 'Kişi Sayısı', '3');
      await field(tester, 'Açıklama (isteğe bağlı)', 'Yardım gerekli');
      await field(tester, 'Afetzede Adı Soyadı (isteğe bağlı)', 'Örnek kişi');
      await tapVisible(tester, 'Geri');
      await tester.pumpAndSettle();
      expect(find.text('Teslimat noktası onaylandı'), findsOneWidget);
      await nextStep(tester);
      expect(find.text('Yardım gerekli'), findsOneWidget);
      await tapVisible(tester, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(find.textContaining('Talep sonucu doğrulanamadı'), findsOneWidget);
      expect(api.submissions, hasLength(1));
      final pending = Completer<Object>();
      api.creationResponse = pending.future;
      final baseline = api.feedCalls.length;
      final submit = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Talebi Oluştur'),
          )
          .onPressed!;
      submit();
      submit();
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FilledButton, 'Gönderiliyor…'),
        findsOneWidget,
      );
      expect(api.submissions, hasLength(2));
      expect(api.submissions.last, {
        'latitude': 36.2025,
        'longitude': 36.1606,
        'items': [
          {'category_code': 'WATER', 'quantity': 10},
          {'category_code': 'BLANKET', 'quantity': 4},
        ],
        'people_number': 3,
        'urgency': 'MEDIUM',
        'address': 'Teslimat noktası',
        'description': 'Yardım gerekli',
        'contact_name': 'Örnek kişi',
        'contact_phone': null,
      });
      api.feeds['/requests/open'] = [
        {
          'id': 42,
          'urgency': 'MEDIUM',
          'status': 'OPEN',
          'address': 'Teslimat noktası',
        },
      ];
      api.feeds['/requests/mine'] = api.feeds['/requests/open']!;
      pending.complete({'request_id': 42});
      await tester.pumpAndSettle();
      expect(find.text('Talep oluşturuldu. Talep no: 42'), findsOneWidget);
      expect(myRequestsTab, findsOneWidget);
      expect(find.text('#TA-42'), findsOneWidget);
      expect(
        api.feedCalls.skip(baseline),
        containsAll(['/requests/open', '/requests/mine']),
      );
      await tapTab(tester, 'Ana Sayfa');
      expect(
        find.descendant(
          of: summaryCard(RequestListShortcut.personal),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(find.text('#TA-42'), findsOneWidget);
    },
  );

  for (final (label, personalFeed) in <(String, Object)>[
    (
      'kayıt oluşmuş olabilir',
      [
        {
          'id': 83,
          'address': 'Teslimat noktası',
          'status': 'OPEN',
          'urgency': 'MEDIUM',
        },
      ],
    ),
    ('listede kayıt yok', []),
    ('liste yenilemesi başarısız', 503),
  ]) {
    testWidgets(
      'talep zaman aşımında $label ve yeniden gönderim açık onay ister',
      (tester) async {
        api.feeds['/categories'] = [water];
        final pending = Completer<Object>();
        api.creationResponse = pending.future;
        await start(tester, stored: true);
        await tapTab(tester, 'Yeni Talep');
        await pickCategories(tester, ['Su']);
        await nextStep(tester);
        await confirmDevice(tester);
        await nextStep(tester);
        await field(tester, 'Açıklama (isteğe bağlı)', 'Korunan taslak');
        final before = api.feedCalls.length;
        await tapVisible(tester, 'Talebi Oluştur');
        await tester.pumpAndSettle();
        expect(api.submissions, hasLength(1));
        api.feeds['/requests/mine'] = personalFeed;
        pending.completeError(
          DioException(
            requestOptions: RequestOptions(path: '/requests'),
            type: DioExceptionType.receiveTimeout,
          ),
        );
        await tester.pumpAndSettle();
        expect(api.feedCalls.skip(before), ['/requests/mine']);
        expect(
          find.textContaining('Talep sonucu doğrulanamadı'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            personalFeed == 503 ? 'listesi yenilenemedi' : 'listesi yenilendi',
          ),
          findsOneWidget,
        );
        expect(find.text('Korunan taslak'), findsOneWidget);
        expect(find.textContaining('Talep oluşturuldu.'), findsNothing);
        expect(api.submissions, hasLength(1));

        await tapVisible(tester, 'Talebi Oluştur');
        await tester.pumpAndSettle();
        expect(find.text('Talep yeniden gönderilsin mi?'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Vazgeç'));
        await tester.pumpAndSettle();
        expect(api.submissions, hasLength(1));
        expect(find.text('Korunan taslak'), findsOneWidget);

        if (label == 'listede kayıt yok') {
          api.creationResponse = {'request_id': 84};
          await tapVisible(tester, 'Talebi Oluştur');
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(FilledButton, 'Yeniden Gönder'));
          await tester.pumpAndSettle();
          expect(api.submissions, hasLength(2));
          expect(api.submissions.last, api.submissions.first);
          expect(find.text('Talep oluşturuldu. Talep no: 84'), findsOneWidget);
        }
      },
    );
  }

  testWidgets(
    'talep POST yanıtında geçersiz kimlik başarı sayılmaz ve ikinci POST açılmaz',
    (tester) async {
      api.feeds['/categories'] = [water];
      api.creationResponse = {'request_id': 0};
      await start(tester, stored: true);
      await tapTab(tester, 'Yeni Talep');
      await pickCategories(tester, ['Su']);
      await nextStep(tester);
      await confirmDevice(tester);
      await nextStep(tester);
      final reads = api.feedCalls.length;
      await tapVisible(tester, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(api.feedCalls.skip(reads), ['/requests/mine']);
      expect(find.textContaining('Talep sonucu doğrulanamadı'), findsOneWidget);
      expect(find.textContaining('Talep oluşturuldu.'), findsNothing);
      expect(api.submissions, hasLength(1));
      await tapVisible(tester, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(find.text('Talep yeniden gönderilsin mi?'), findsOneWidget);
      expect(api.submissions, hasLength(1));
      await tester.tap(find.widgetWithText(TextButton, 'Vazgeç'));
      await tester.pumpAndSettle();
    },
  );

  Map<String, Object?> requestDetailFixture(int id) => {
    'id': id,
    'status': 'OPEN',
    'urgency': 'HIGH',
    'people_number': 4,
    'address': 'Yıldırım Mahallesi, Turan Sokak, Kapı No: 7',
    'latitude': 38.500001,
    'longitude': 27.701234,
    'created_at': '2026-02-05T08:15:00Z',
    'created_by_name': 'Örnek Görevli',
    'contact_name': 'Örnek Afetzede',
    'contact_phone': '05000000000',
    'items': [
      {'code': 'WATER', 'name': 'Su', 'quantity': 10, 'unit': 'şişe'},
    ],
  };

  testWidgets(
    'aynı rol tekrar giriş yaptığında bekleyen detay eski hesabın verisini taşımıyor',
    (tester) async {
      const path = '/requests/24';
      final detail = requestDetailProvider(24);
      api.feeds[path] = {
        ...requestDetailFixture(24),
        'contact_name': 'Önceki Hesap İletişimi',
      };
      final container = await start(tester, stored: true);
      final router = container.read(appRouterProvider);
      router.go(path);
      await tester.pumpAndSettle();
      expect(
        container.read(detail).asData?.value?.contactName,
        'Önceki Hesap İletişimi',
      );
      final paused = container.listen(detail, (_, _) {});
      paused.pause();
      addTearDown(paused.close);
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      api = _Api(UniqueKey().toString())..profileName = 'Sonraki Hesap';
      final pending = Completer<Object>();
      api.feeds[path] = pending.future;
      container.read(apiClientProvider).httpClientAdapter = api;
      await submit(tester);
      router.go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(container.read(detail).isLoading, isTrue);
      expect(container.read(detail).value, isNull);
      expect(find.text('Önceki Hesap İletişimi'), findsNothing);
      pending.complete({
        ...requestDetailFixture(24),
        'contact_name': 'Sonraki Hesap İletişimi',
      });
      await tester.pumpAndSettle();
      expect(
        container.read(detail).asData?.value?.contactName,
        'Sonraki Hesap İletişimi',
      );
    },
  );

  Finder inRequestFilters(Finder matching) =>
      find.descendant(of: find.byType(RequestFiltersSheet), matching: matching);

  Future<void> tapRequestFilter(WidgetTester tester, String label) async {
    final control = inRequestFilters(find.text(label));
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  final dashboard = find.byType(AttendantHomeScreen);

  Finder dashboardGroup(String title) =>
      find.widgetWithText(DashboardRequestGroup, title);

  Finder inDashboard(Finder finder) =>
      find.descendant(of: dashboard, matching: finder);

  void expectSummary(RequestListShortcut shortcut, String count) {
    expect(
      find.descendant(of: summaryCard(shortcut), matching: find.text(count)),
      findsOneWidget,
    );
  }

  Map<String, Object?> dashboardRequest(
    int id,
    String status,
    String urgency,
    int day,
  ) => {
    ...requestDetailFixture(id),
    'address': 'Teslimat bölgesi $id',
    'status': status,
    'urgency': urgency,
    'created_at': DateTime.utc(2026, 2, day, 8).toIso8601String(),
  };

  testWidgets(
    'görevli ana sayfası dört sayacı ve ikişer aktif talebi gösterir',
    (tester) async {
      api.centerless = true;
      api.feeds['/requests/open'] = [
        dashboardRequest(41, 'OPEN', 'CRITICAL', 3),
        dashboardRequest(42, 'MATCHED', 'CRITICAL', 2),
        dashboardRequest(43, 'MATCHED', 'HIGH', 1),
        dashboardRequest(44, 'DELIVERED', 'HIGH', 4),
        dashboardRequest(45, 'OPEN', 'MEDIUM', 5),
        dashboardRequest(46, 'CANCELLED', 'CRITICAL', 1),
      ];
      api.feeds['/requests/mine'] = [
        dashboardRequest(51, 'MATCHED', 'HIGH', 1),
        dashboardRequest(53, 'ASSIGNED', 'MEDIUM', 5),
        dashboardRequest(52, 'PREPARING', 'LOW', 2),
        dashboardRequest(55, 'DELIVERED', 'CRITICAL', 7),
        dashboardRequest(54, 'CANCELLED', 'HIGH', 6),
      ];
      await start(tester, stored: true);
      expectSummary(RequestListShortcut.open, '4');
      expectSummary(RequestListShortcut.critical, '2');
      expectSummary(RequestListShortcut.personal, '3');
      expectSummary(RequestListShortcut.matched, '2');
      final greeting = inDashboard(find.text('Hoş geldiniz'));
      final name = inDashboard(find.text('Ayşe Yılmaz'));
      expect(greeting, findsOneWidget);
      expect(name, findsOneWidget);
      expect(
        tester.getTopLeft(greeting).dy,
        lessThan(tester.getTopLeft(name).dy),
      );
      expect(
        tester.getTopLeft(name).dy,
        lessThan(tester.getTopLeft(summaryCard(RequestListShortcut.open)).dy),
      );
      expect(
        inDashboard(
          find.byWidgetPredicate(
            (widget) => widget.key is ValueKey<RequestListShortcut>,
          ),
        ),
        findsNWidgets(4),
      );
      expect(
        inDashboard(find.text('Afet Çantanızı Hazır Tutun')),
        findsNothing,
      );
      expect(inDashboard(find.textContaining('Merkez:')), findsNothing);
      expect(inDashboard(find.text('Örnek Afetzede')), findsNothing);
      final priority = dashboardGroup('Öncelikli Talepler');
      final recent = dashboardGroup('Son Oluşturduğum Talepler');
      expect(
        tester
            .widget<DashboardRequestGroup>(priority)
            .requests
            .requireValue
            .take(2)
            .map((item) => item.requestId),
        [42, 41],
      );
      expect(
        tester
            .widget<DashboardRequestGroup>(recent)
            .requests
            .requireValue
            .take(2)
            .map((item) => item.requestId),
        [53, 52],
      );
      expect(find.text('#TA-43'), findsNothing);
      expect(find.text('#TA-51'), findsNothing);
      expect(find.text('#TA-55'), findsNothing);
      expect(find.text('Atandı'), findsOneWidget);
      expect(
        api.feedCalls,
        unorderedEquals(['/requests/open', '/requests/mine']),
      );
    },
  );

  testWidgets('oturumdaki ad boşsa karşılama yalnızca selamı gösterir', (
    tester,
  ) async {
    api.profileName = '   ';
    await start(tester, stored: true);
    expect(inDashboard(find.text('Hoş geldiniz')), findsOneWidget);
    expect(inDashboard(find.text('')), findsNothing);
    expect(inDashboard(find.text('   ')), findsNothing);
  });

  testWidgets(
    'ana sayfa kısayolları mevcut listeyi temiz arama ve doğru süzgeçle açar',
    (tester) async {
      api.feeds['/requests/open'] = [
        dashboardRequest(61, 'OPEN', 'CRITICAL', 3),
        dashboardRequest(62, 'MATCHED', 'HIGH', 2),
      ];
      api.feeds['/requests/mine'] = [
        dashboardRequest(71, 'PREPARING', 'MEDIUM', 3),
        dashboardRequest(72, 'CANCELLED', 'LOW', 4),
        dashboardRequest(73, 'DELIVERED', 'LOW', 5),
      ];
      await start(tester, stored: true);
      await tapTab(tester, 'Talepler');
      await tester.enterText(requestSearch, 'eski arama');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Talep filtreleri'));
      await tester.pumpAndSettle();
      await tapRequestFilter(tester, 'Düşük');
      await tapRequestFilter(tester, 'Filtreleri Uygula');

      for (final (shortcut, ids) in [
        (RequestListShortcut.critical, [61]),
        (RequestListShortcut.matched, [62]),
        (RequestListShortcut.personal, [71]),
        (RequestListShortcut.open, [61, 62]),
      ]) {
        await tapTab(tester, 'Ana Sayfa');
        await tester.tap(summaryCard(shortcut));
        await tester.pumpAndSettle();
        expect(find.byType(RequestListScreen), findsOneWidget);
        expect(
          tester.widget<TextField>(requestSearch).controller?.text,
          isEmpty,
        );
        for (final id in [61, 62, 71, 72, 73]) {
          expect(
            find.text('#TA-$id'),
            ids.contains(id) ? findsOneWidget : findsNothing,
          );
        }
        if (shortcut == RequestListShortcut.personal) {
          await tester.tap(
            find.byTooltip('Talep filtreleri, etkin filtreler var'),
          );
          await tester.pumpAndSettle();
          await tapRequestFilter(tester, 'Teslim edildi');
          await tapRequestFilter(tester, 'Filtreleri Uygula');
          expect(find.text('#TA-73'), findsOneWidget);
          expect(find.text('#TA-71'), findsNothing);
        }
      }

      for (final (title, visibleId) in [
        ('Öncelikli Talepler', 61),
        ('Son Oluşturduğum Talepler', 71),
      ]) {
        await tapTab(tester, 'Ana Sayfa');
        final action = find.descendant(
          of: dashboardGroup(title),
          matching: find.widgetWithText(TextButton, 'Tümünü Gör'),
        );
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.text('#TA-$visibleId'), findsOneWidget);
      }
    },
  );

  testWidgets('ana sayfadaki iki talep bölümü kaydın mevcut detayını açar', (
    tester,
  ) async {
    api.feeds['/requests/open'] = [dashboardRequest(81, 'OPEN', 'CRITICAL', 2)];
    api.feeds['/requests/mine'] = [dashboardRequest(82, 'ASSIGNED', 'HIGH', 4)];
    for (final id in [81, 82]) {
      api.feeds['/requests/$id'] = requestDetailFixture(id);
    }
    await start(tester, stored: true);
    for (final id in [81, 82]) {
      await tapVisible(tester, '#TA-$id');
      await tester.pumpAndSettle();
      expect(find.text('Talep #$id'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(dashboard, findsOneWidget);
    }
  });

  testWidgets(
    'ana sayfa bekleme, boş, hata, yeniden deneme ve çekerek yenileme durumlarını işler',
    (tester) async {
      final pending = Completer<Object>();
      api.feeds['/requests/open'] = pending.future;
      api.feeds['/requests/mine'] = 503;
      await start(tester, stored: true, settle: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.descendant(
          of: dashboardGroup('Öncelikli Talepler'),
          matching: find.text('Talepler yükleniyor'),
        ),
        findsOneWidget,
      );
      pending.complete([]);
      await tester.pumpAndSettle();
      expectSummary(RequestListShortcut.personal, '—');
      expect(inDashboard(find.text('Talepler yüklenemedi.')), findsOneWidget);
      expect(
        inDashboard(find.text('Öncelikli talep bulunmuyor.')),
        findsOneWidget,
      );
      expectSummary(RequestListShortcut.open, '0');
      api.feeds['/requests/mine'] = [];
      await tapVisible(tester, 'Tekrar Dene');
      await tester.pumpAndSettle();
      expect(
        inDashboard(find.text('Aktif kişisel talep bulunmuyor.')),
        findsOneWidget,
      );
      api.feeds['/requests/open'] = [
        for (var index = 0; index < 50; index++)
          dashboardRequest(100 + index, 'OPEN', 'HIGH', 1),
      ];
      api.feeds['/requests/mine'] = [dashboardRequest(98, 'OPEN', 'MEDIUM', 1)];
      final scroll = inDashboard(find.byType(Scrollable));
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      final callsBeforeRefresh = api.feedCalls.length;
      await tester.drag(
        inDashboard(find.byType(ListView)),
        const Offset(0, 350),
      );
      await tester.pumpAndSettle();
      expect(
        api.feedCalls.skip(callsBeforeRefresh),
        unorderedEquals(['/requests/open', '/requests/mine']),
      );
      expectSummary(RequestListShortcut.open, '50');
      expectSummary(RequestListShortcut.personal, '1');
      expect(find.textContaining('liste başına en fazla 50'), findsOneWidget);
    },
  );

  testWidgets(
    'görevli ana sayfası güvenli alan altında düz yüzeyle başlar',
    (tester) async {
      final inset = defaultTargetPlatform == TargetPlatform.iOS ? 59.0 : 24.0;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(top: inset);
      tester.view.viewPadding = tester.view.padding;
      addTearDown(tester.view.reset);
      await start(tester, stored: true);
      final surface = inDashboard(find.byType(ListView));
      expect(tester.getTopLeft(surface).dy, inset);
      expect(
        find.ancestor(of: surface, matching: find.byType(ClipRRect)),
        findsNothing,
      );
      expect(
        tester.getTopLeft(inDashboard(find.text('Hoş geldiniz'))).dy,
        inset + AppSpace.lg,
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('$width dp ana sayfada iki sütun ve büyük metin erişilebilir', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      api.feeds['/requests/open'] = [
        {
          ...dashboardRequest(61, 'OPEN', 'HIGH', 1),
          'address':
              'Yıldırım Mahallesi, Turan Sokak, sağlık çadırının ikinci girişi',
        },
      ];
      await start(tester, stored: true);
      final left = tester.getTopLeft(summaryCard(RequestListShortcut.open));
      final right = tester.getTopLeft(
        summaryCard(RequestListShortcut.critical),
      );
      expect(left.dy, right.dy);
      expect(left.dx, lessThan(right.dx));
      final list = find.descendant(
        of: dashboard,
        matching: find.byType(Scrollable),
      );
      final recent = find.text('Son Oluşturduğum Talepler');
      await tester.scrollUntilVisible(recent, 220, scrollable: list);
      await tester.pumpAndSettle();
      expect(recent.hitTestable(), findsOneWidget);
      final position = tester.state<ScrollableState>(list).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('Afet Çantanızı Hazır Tutun'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'talep sekmeleri yetkili kaynakla sınırlıdır ve teslimat filtresi isteğe bağlıdır',
    (tester) async {
      api.feeds['/requests/open'] = [
        {...requestDetailFixture(81), 'address': 'Bölgedeki açık talep'},
        {
          ...requestDetailFixture(82),
          'status': 'DELIVERED',
          'address': 'Bölgedeki teslim edilen',
        },
      ];
      api.feeds['/requests/mine'] = [
        {...requestDetailFixture(91), 'address': 'Kendi açık talebim'},
        {
          ...requestDetailFixture(92),
          'status': 'DELIVERED',
          'address': 'Kendi teslim edilen talebim',
        },
      ];
      await start(tester, stored: true);
      await tapTab(tester, 'Talepler');
      expect(find.text('Açık Talepler (1)'), findsOneWidget);
      expect(find.text('Bölgedeki açık talep'), findsOneWidget);
      expect(find.text('Bölgedeki teslim edilen'), findsNothing);
      expect(find.text('Kendi açık talebim'), findsNothing);
      await tester.tap(find.byTooltip('Talep filtreleri'));
      await tester.pumpAndSettle();
      expect(inRequestFilters(find.text('Teslim edildi')), findsNothing);
      Navigator.of(tester.element(find.text('Filtrele ve sırala'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(myRequestsTab);
      await tester.pumpAndSettle();
      expect(find.text('Benim Taleplerim (1)'), findsOneWidget);
      expect(find.text('Kendi açık talebim'), findsOneWidget);
      expect(find.text('Bölgedeki açık talep'), findsNothing);
      expect(find.text('Kendi teslim edilen talebim'), findsNothing);

      await tester.tap(find.byTooltip('Talep filtreleri'));
      await tester.pumpAndSettle();
      await tapRequestFilter(tester, 'Teslim edildi');
      await tapRequestFilter(tester, 'Yüksek');
      await tapRequestFilter(tester, 'Filtreleri Uygula');
      expect(find.text('Kendi teslim edilen talebim'), findsOneWidget);
      expect(find.text('Kendi açık talebim'), findsNothing);
      expect(find.text('Bölgedeki teslim edilen'), findsNothing);
      expect(
        api.feedCalls,
        everyElement(anyOf('/requests/open', '/requests/mine')),
      );

      await tester.tap(find.byTooltip('Talep filtreleri, etkin filtreler var'));
      await tester.pumpAndSettle();
      await tapRequestFilter(tester, 'Temizle');
      await tapRequestFilter(tester, 'Filtreleri Uygula');
      expect(find.text('Kendi açık talebim'), findsOneWidget);
      expect(find.text('Kendi teslim edilen talebim'), findsNothing);
    },
  );

  testWidgets('filtre paneli dar ekranda büyük yazıyla kaydırılabilir', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, stored: true);
    await tapTab(tester, 'Talepler');
    await tester.tap(myRequestsTab);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Talep filtreleri'));
    await tester.pumpAndSettle();

    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.backgroundColor, Colors.white);
    expect(
      sheet.shape,
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    );
    final handle = find.byKey(const ValueKey('request-filter-drag-handle'));
    expect(tester.getSize(handle), const Size(36, 4));
    expect(tester.getCenter(handle).dx, 160);
    expect(find.text('Filtreleri Temizle'), findsNothing);

    final low = inRequestFilters(find.widgetWithText(OutlinedButton, 'Düşük'));
    final medium = inRequestFilters(
      find.widgetWithText(OutlinedButton, 'Orta'),
    );
    final high = inRequestFilters(
      find.widgetWithText(OutlinedButton, 'Yüksek'),
    );
    expect(tester.getTopLeft(low).dy, tester.getTopLeft(medium).dy);
    expect(tester.getTopLeft(low).dx, 24);
    expect(tester.getTopLeft(high).dy, greaterThan(tester.getTopLeft(low).dy));
    expect(tester.getSize(low).height, greaterThanOrEqualTo(48));
    await tapRequestFilter(tester, 'Düşük');
    expect(
      tester.widget<OutlinedButton>(low).style?.backgroundColor?.resolve({}),
      const Color(0xFFE8F3E9),
    );
    await tapRequestFilter(tester, 'Orta');
    expect(
      tester.widget<OutlinedButton>(low).style?.backgroundColor?.resolve({}),
      Colors.white,
    );
    expect(
      tester.widget<OutlinedButton>(medium).style?.backgroundColor?.resolve({}),
      const Color(0xFFEAF1FA),
    );

    final sort = find.byType(RadioGroup<RequestOrder>);
    expect(
      tester.widget<RadioGroup<RequestOrder>>(sort).groupValue,
      RequestOrder.urgency,
    );
    await tapRequestFilter(tester, 'En yeni önce');
    expect(
      tester.widget<RadioGroup<RequestOrder>>(sort).groupValue,
      RequestOrder.newest,
    );
    final notice = inRequestFilters(
      find.text('Filtreler yüklenen sonuçlara uygulanır (en fazla 50 talep).'),
    );
    expect(
      tester.getTopLeft(notice).dy,
      greaterThan(
        tester.getBottomLeft(inRequestFilters(find.text('En eski önce'))).dy,
      ),
    );
    final apply = inRequestFilters(
      find.widgetWithText(FilledButton, 'Filtreleri Uygula'),
    );
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    expect(apply.hitTestable(), findsOneWidget);
    expect(tester.getSize(apply).width, 272);
    expect(tester.getSize(apply).height, greaterThanOrEqualTo(52));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Türkçe arama sonuçları, boş durum ve arama temizleme', (
    tester,
  ) async {
    api.feeds['/requests/open'] = [
      {...requestDetailFixture(41), 'address': 'IŞIKLI Mahallesi'},
      {
        ...requestDetailFixture(42),
        'address': 'İzmir',
        'description': 'Çadırın girişinde',
      },
    ];
    await start(tester, stored: true);
    await tapTab(tester, 'Talepler');
    await tester.enterText(requestSearch, 'ışıklı');
    await tester.pumpAndSettle();
    expect(find.text('Açık Talepler (1)'), findsOneWidget);
    expect(find.text('IŞIKLI Mahallesi'), findsOneWidget);
    expect(find.text('İzmir'), findsNothing);
    await tester.enterText(requestSearch, 'ÇADIRIN');
    await tester.pumpAndSettle();
    expect(find.text('İzmir'), findsOneWidget);
    await tester.enterText(requestSearch, 'eşleşmeyen arama');
    await tester.pumpAndSettle();
    expect(find.text('Eşleşen talep bulunamadı.'), findsOneWidget);
    await tester.tap(find.byTooltip('Aramayı temizle'));
    await tester.pumpAndSettle();
    expect(find.text('Açık Talepler (2)'), findsOneWidget);
    expect(
      api.feedCalls,
      everyElement(anyOf('/requests/open', '/requests/mine')),
    );
  });

  testWidgets('talep listesi hatadan sonra tekrar yüklenebilir', (
    tester,
  ) async {
    api.feeds['/requests/open'] = 503;
    await start(tester, stored: true);
    await tapTab(tester, 'Talepler');
    expect(find.text('Liste yüklenemedi.'), findsOneWidget);
    api.feeds['/requests/open'] = [requestDetailFixture(41)];
    await tapVisible(tester, 'Tekrar Dene');
    await tester.pumpAndSettle();
    expect(find.text('#TA-41'), findsOneWidget);
  });

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets(
      '$width dp genişlikte büyük yazı ve klavyeyle talepler erişilebilir',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 640);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        const address =
            'Yıldırım Mahallesi, Turan Sokak, okulun karşısındaki sağlık noktası, Manisa';
        api.feeds['/requests/open'] = [
          {
            ...requestDetailFixture(41),
            'address': address,
            'items': [
              {
                'code': 'BABY_SUPPLY',
                'name': 'Bebek bakım ve temel hijyen destek paketi',
                'quantity': 12,
                'unit': 'paket',
              },
              {
                'code': 'MEDICAL',
                'name': 'İlk yardım kiti',
                'quantity': 6,
                'unit': 'adet',
              },
            ],
          },
        ];
        await start(tester, stored: true);
        await tapTab(tester, 'Talepler');
        await tester.showKeyboard(requestSearch);
        tester.view.viewInsets = const FakeViewPadding(bottom: 270);
        await tester.enterText(requestSearch, '41');
        await tester.pumpAndSettle();
        await tester.ensureVisible(requestSearch);
        await tester.pumpAndSettle();
        expect(requestSearch.hitTestable(), findsOneWidget);
        tester.testTextInput.hide();
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('İlk yardım kiti · 6 adet'),
          150,
          scrollable: requestScroll,
        );
        expect(find.text(address), findsOneWidget);
        expect(
          find.text('Bebek bakım ve temel hijyen destek paketi · 12 paket'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final mine in [false, true]) {
    testWidgets('talep kartı doğru kaydı açar ve listeyi korur (mine: $mine)', (
      tester,
    ) async {
      final feed = mine ? '/requests/mine' : '/requests/open';
      final baseId = mine ? 100 : 200;
      api.feeds[feed] = [
        for (var index = 0; index < 20; index++)
          {
            ...requestDetailFixture(baseId + index),
            'address': 'Liste adresi ${baseId + index}',
          },
      ];
      final id = baseId + 6;
      final path = '/requests/$id';
      api.feeds[path] = requestDetailFixture(id);
      await start(tester, stored: true);
      await tapTab(tester, 'Talepler');
      if (mine) {
        await tester.tap(myRequestsTab);
        await tester.pumpAndSettle();
      }
      await tester.enterText(requestSearch, 'Liste adresi');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Talep filtreleri'));
      await tester.pumpAndSettle();
      await tapRequestFilter(tester, 'En eski önce');
      await tapRequestFilter(tester, 'Filtreleri Uygula');
      final list = requestScroll;
      final row = find.text('Liste adresi $id');
      await tester.scrollUntilVisible(row, 250, scrollable: list);
      await Scrollable.ensureVisible(tester.element(row), alignment: 0.4);
      await tester.pumpAndSettle();
      final offset = tester.state<ScrollableState>(list).position.pixels;
      expect(offset, greaterThan(0));
      expect(find.text('Örnek Afetzede'), findsNothing);
      await tester.tap(row.hitTestable());
      await tester.pumpAndSettle();
      expect(api.feedCalls.where((call) => call == path), hasLength(1));
      expect(find.text('Talep #$id'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        AppPalette.emerald,
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(list).position.pixels,
        closeTo(offset, 0.1),
      );
      expect(row.hitTestable(), findsOneWidget);
      tester.state<ScrollableState>(list).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(requestSearch).controller?.text,
        'Liste adresi',
      );
      final active = find.descendant(
        of: mine ? myRequestsTab : openRequestsTab,
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.selected == true,
        ),
      );
      expect(active, findsOneWidget);
      await tester.tap(find.byTooltip('Talep filtreleri, etkin filtreler var'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<RadioGroup<RequestOrder>>(
              find.byType(RadioGroup<RequestOrder>),
            )
            .groupValue,
        RequestOrder.oldest,
      );
    });
  }

  for (final (role, destination) in [
    ('VOLUNTEER', 'Görevleri Gör'),
    ('ADMIN', 'Çıkış Yap'),
    ('SIGNED_OUT', 'Giriş Yap'),
  ]) {
    testWidgets('$role doğrudan talep detayına erişemez', (tester) async {
      final stored = role != 'SIGNED_OUT';
      if (stored) api.role = role;
      final container = await start(tester, stored: stored);
      container.read(appRouterProvider).go('/requests/24');
      await tester.pumpAndSettle();
      expect(stored ? find.text(destination) : loginButton, findsOneWidget);
      expect(find.byType(RequestDetailScreen), findsNothing);
      expect(api.feedCalls, isNot(contains('/requests/24')));
    });
  }

  testWidgets(
    'detay yüklenir, hata sonrası yeniden denenir ve çekerek yenilenir',
    (tester) async {
      const path = '/requests/24';
      final pending = Completer<Object>();
      api.feeds[path] = pending.future;
      final container = await start(tester, stored: true);
      container.read(appRouterProvider).go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Talep yükleniyor'), findsOneWidget);
      pending.complete(503);
      await tester.pumpAndSettle();
      expect(find.text('Talep yüklenemedi.'), findsOneWidget);

      api.feeds[path] = requestDetailFixture(24);
      await tester.tap(find.text('Tekrar Dene'));
      await tester.pumpAndSettle();
      expect(find.text('Talep #24'), findsOneWidget);
      expect(find.text('Aciliyet: Yüksek'), findsOneWidget);

      api.feeds[path] = {...requestDetailFixture(24), 'urgency': 'CRITICAL'};
      await tester.drag(find.byType(ListView), const Offset(0, 340));
      await tester.pumpAndSettle();
      final critical = find.widgetWithText(Chip, 'Aciliyet: Kritik');
      expect(critical, findsOneWidget);
      expect(
        tester.widget<Chip>(critical).backgroundColor,
        AppStatusTone.critical.background,
      );
      expect(api.feedCalls.where((call) => call == path), hasLength(3));

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(openRequestsTab, findsOneWidget);
    },
  );

  for (final (status, message) in [
    (404, 'Talep bulunamadı.'),
    (403, 'Bu talebi görüntüleme yetkiniz yok.'),
    (401, 'Giriş Yap'),
  ]) {
    testWidgets('talep detayı HTTP $status durumunu işler', (tester) async {
      const path = '/requests/24';
      api.feeds[path] = status;
      final container = await start(tester, stored: true);
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      expect(status == 401 ? loginButton : find.text(message), findsOneWidget);
      expect(find.text('Tekrar Dene'), findsNothing);
      if (status == 401) expect(await storage.read(key: _key), isNull);
    });
  }

  testWidgets('harita kaydedilmiş koordinatları salt okunur açar', (
    tester,
  ) async {
    const path = '/requests/24';
    api.feeds[path] = {
      ...requestDetailFixture(24),
      'status': 'DELIVERED',
      'delivery_status': 'DELIVERED',
    };
    final container = await start(tester, stored: true);
    container.read(appRouterProvider).go(path);
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Haritada Gör');
    await tester.pumpAndSettle();
    final map = tester.widget<DeliveryMapScreen>(
      find.byType(DeliveryMapScreen),
    );
    expect(map.readOnly, isTrue);
    expect(find.text('Onaylanan Teslimat Noktası'), findsOneWidget);
    expect(map.initialPoint, const LatLng(38.500001, 27.701234));
    expect(find.text('Bu Noktayı Onayla'), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(locations.reverseGeocodedPoint, isNull);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Talep #24'), findsOneWidget);
  });

  for (final (status, delivery, label) in [
    ('OPEN', null, 'Henüz başlamadı.'),
    ('PREPARING', 'PREPARING', 'Hazırlanıyor'),
    ('DELIVERED', 'DELIVERED', 'Teslim edildi'),
    ('CANCELLED', null, 'İptal nedeni'),
  ]) {
    testWidgets('$status durumunda koordinasyon bilgileri anlamlıdır', (
      tester,
    ) async {
      const path = '/requests/24';
      api.feeds[path] = {
        ...requestDetailFixture(24),
        'status': status,
        'delivery_status': delivery,
        'latitude': 92,
        'longitude': status == 'PREPARING' ? 27 : null,
        'contact_name': null,
        'contact_phone': null,
        if (status == 'CANCELLED') 'cancel_reason': 'İhtiyaç karşılandı.',
        if (status == 'PREPARING') ...{
          'matched_center_name': 'Yardım Merkezi',
          'matched_distance_km': 1.45,
          'volunteer_name': 'Örnek Gönüllü',
        },
      };
      final container = await start(tester, stored: true);
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      final map = find.widgetWithText(OutlinedButton, 'Haritada Gör');
      expect(tester.widget<OutlinedButton>(map).onPressed, isNull);
      expect(find.textContaining('geçerli bir konum yok'), findsOneWidget);
      final description = find.text('Açıklama eklenmemiş.');
      await tester.scrollUntilVisible(description, 170);
      expect(description, findsOneWidget);
      await tester.scrollUntilVisible(find.text('Telefon'), 170);
      final contact = find.widgetWithText(Card, 'İletişim');
      expect(
        find.descendant(of: contact, matching: find.text('Belirtilmedi')),
        findsNWidgets(2),
      );
      await tester.scrollUntilVisible(
        find.text('Talebi oluşturan görevli'),
        250,
      );
      expect(find.text('Örnek Görevli'), findsOneWidget);
      final coordination = find.widgetWithText(Card, 'Koordinasyon');
      expect(
        find.descendant(of: coordination, matching: find.text(label)),
        findsOneWidget,
      );
      final waiting = status == 'OPEN';
      expect(
        find.text('Eşleşme bekleniyor.'),
        waiting ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Henüz belirlenmedi.'),
        waiting ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Henüz başlamadı.'),
        waiting ? findsOneWidget : findsNothing,
      );
      if (status == 'CANCELLED') {
        await tester.scrollUntilVisible(find.text('İhtiyaç karşılandı.'), 150);
        expect(find.text('İhtiyaç karşılandı.'), findsOneWidget);
      }
      if (status == 'PREPARING') {
        expect(find.text('Yardım Merkezi'), findsOneWidget);
        expect(find.text('1,45 km'), findsOneWidget);
        expect(find.text('Örnek Gönüllü'), findsOneWidget);
      }
    });
  }

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('$width dp detay metinleri büyük yazıda taşmaz', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const path = '/requests/24';
      const address =
          'Turgutlu ilçesi, Yıldırım Mahallesi, Turan Sokak, dış kapı 7, '
          'sağlık çadırının yanındaki ikinci giriş, Manisa';
      const supply = 'Bebek bakımı ve temel hijyen ihtiyaçları destek paketi';
      api.feeds[path] = {
        ...requestDetailFixture(24),
        'address': address,
        'items': [
          {
            'code': 'BABY_SUPPLY',
            'name': supply,
            'quantity': 12345,
            'unit': 'paket',
          },
        ],
      };
      final container = await start(tester, stored: true);
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      expect(find.text(supply), findsOneWidget);
      expect(find.text('12345 paket'), findsOneWidget);
      await tester.scrollUntilVisible(find.text(address), 200);
      expect(find.text(address), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Talebi oluşturan görevli'),
        240,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
