import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:yardim_agi/core/theme/app_theme.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/auth/presentation/widgets/profile_content.dart';
import 'package:yardim_agi/features/auth/presentation/widgets/profile_settings_sheet.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/attendant_home_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/work_providers.dart';
import 'support/fake_yardim_agi_api.dart';
import 'support/widget_test_harness.dart';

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
  final app = WidgetTestHarness();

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
    await app.start(tester);
    expect(find.text('YardımAğı'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    await app.submit(tester);
    await tapTab(tester, 'Profil');
    expect(find.text('Ayşe Yılmaz'), findsOneWidget);
    expect(find.text('Saha görevlisi'), findsOneWidget);
    expect(find.text('Dayanışma Merkezi'), findsOneWidget);
    expect(find.text('ornek@eposta.com'), findsNothing);
    expect(await app.storage.read(key: accessTokenKey), app.api.token);
    expect(app.api.loginCount, 1);
  });

  testWidgets('geçersiz bilgiler giriş ekranında gösterilir', (tester) async {
    app.api.rejectLogin = true;
    await app.start(tester);
    await app.submit(tester);
    expect(find.text('E-posta veya şifre hatalı.'), findsOneWidget);
    expect(app.api.profileCount, 0);
    expect(await app.storage.read(key: accessTokenKey), isNull);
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
    await app.start(tester);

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

      await app.start(tester);
      expect(find.text('Giriş Yap'), findsNWidgets(2));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'gecersiz');
      final button = find.widgetWithText(FilledButton, 'Giriş Yap');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Geçerli bir e-posta adresi girin.'), findsOneWidget);
      expect(find.text('Şifrenizi girin.'), findsOneWidget);
      expect(app.api.loginCount, 0);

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
      app.api.pendingLogin = pending;
      app.api.rejectLogin = true;
      await app.start(tester);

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
      expect(app.api.loginCount, 1);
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
    await app.start(tester, stored: true);
    expect(find.byType(AttendantHomeScreen), findsOneWidget);
    expect(app.api.profileCount, 1);
    expect(app.api.loginCount, 0);
  });

  testWidgets('açılışta 401 kayıtlı tokenı siler', (tester) async {
    app.api.rejectProfile = true;
    await app.start(tester, stored: true);
    expect(loginButton, findsOneWidget);
    expect(await app.storage.read(key: accessTokenKey), isNull);
  });

  testWidgets('aktif oturumda 401 giriş ekranına yönlendirir', (tester) async {
    final container = await app.start(tester, stored: true);
    app.api.rejectProfile = true;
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
    expect(await app.storage.read(key: accessTokenKey), isNull);
  });

  testWidgets('çıkış tokenı siler ve giriş ekranına döner', (tester) async {
    await app.start(tester, stored: true);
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
    expect(await app.storage.read(key: accessTokenKey), isNull);
  });

  for (final expired in [false, true]) {
    testWidgets(
      'oturum kapanırken depolama beklese de hesap paneli kapanır (401: $expired)',
      (tester) async {
        final deletion = Completer<void>();
        var deletionStarted = false;
        final container = await app.start(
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
        app.api.rejectProfile = expired;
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
          expect(find.text(app.api.profileEmail), findsNothing);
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
        expect(await app.storage.read(key: accessTokenKey), isNull);
      },
    );
  }

  for (final restoring in [false, true]) {
    testWidgets(
      'güvenli depolama hatası görünür ve oturum kapalı kalır (geri yükleme: $restoring)',
      (tester) async {
        app.api.rejectProfile = restoring;
        final container = await app.start(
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
    final first = await app.start(
      tester,
      stored: true,
      secureStorage: deviceStorage,
    );
    expect(first.read(authControllerProvider).status, AuthStatus.authenticated);
    await first.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    expect(first.read(authControllerProvider).status, AuthStatus.error);
    expect(
      await deviceStorage.read(key: accessTokenKey),
      isNot(anyOf(isNull, app.api.token)),
    );

    final profilesBeforeRestart = app.api.profileCount;
    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    final restarted = await app.start(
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
    expect(app.api.profileCount, profilesBeforeRestart);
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
    final first = await app.start(
      tester,
      stored: true,
      secureStorage: deviceStorage,
    );
    final closing = first.read(authControllerProvider.notifier).logout();
    await tester.pump();
    expect(deleting.isCompleted, isTrue);
    expect(
      await deviceStorage.read(key: accessTokenKey),
      isNot(anyOf(isNull, app.api.token)),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    final profilesBeforeRestart = app.api.profileCount;
    final restarted = await app.start(
      tester,
      reuseStorage: true,
      secureStorage: deviceStorage,
    );
    expect(
      restarted.read(authControllerProvider).status,
      AuthStatus.unauthenticated,
    );
    expect(app.api.profileCount, profilesBeforeRestart);
    deletion.complete();
    await closing;
  });

  testWidgets(
    'başarılı manuel giriş kapatma işaretini değiştirir ve yeni oturum geri yüklenir',
    (tester) async {
      final deviceStorage = _ControlledStorage(
        () async => throw StateError('synthetic storage deletion failure'),
      );
      final first = await app.start(
        tester,
        stored: true,
        secureStorage: deviceStorage,
      );
      await first.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(
        await deviceStorage.read(key: accessTokenKey),
        isNot(anyOf(isNull, app.api.token)),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();
      final restarted = await app.start(
        tester,
        reuseStorage: true,
        secureStorage: deviceStorage,
      );
      expect(
        restarted.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );

      app.api = FakeYardimAgiApi(UniqueKey().toString())
        ..profileName = 'Yeni Oturum';
      restarted.read(apiClientProvider).httpClientAdapter = app.api;
      await app.submit(tester);
      expect(
        restarted.read(authControllerProvider).authenticatedUser?.name,
        'Yeni Oturum',
      );
      expect(await deviceStorage.read(key: accessTokenKey), app.api.token);

      await tester.pumpWidget(const SizedBox.shrink());
      restarted.dispose();
      final third = await app.start(
        tester,
        reuseStorage: true,
        secureStorage: deviceStorage,
      );
      expect(
        third.read(authControllerProvider).authenticatedUser?.name,
        'Yeni Oturum',
      );
      expect(app.api.loginCount, 1);
      expect(app.api.profileCount, 2);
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
        final first = await app.start(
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
          expect(await deviceStorage.read(key: accessTokenKey), app.api.token);
        } else {
          expect(
            first.read(authControllerProvider).status,
            AuthStatus.unauthenticated,
          );
          expect(await deviceStorage.read(key: accessTokenKey), isNull);
          final profilesBeforeRestart = app.api.profileCount;
          await tester.pumpWidget(const SizedBox.shrink());
          first.dispose();
          final restarted = await app.start(
            tester,
            reuseStorage: true,
            secureStorage: deviceStorage,
          );
          expect(
            restarted.read(authControllerProvider).status,
            AuthStatus.unauthenticated,
          );
          expect(app.api.profileCount, profilesBeforeRestart);
        }
      },
    );
  }

  testWidgets('eski oturumun gecikmiş 401 yanıtı sonraki hesabı kapatmaz', (
    tester,
  ) async {
    final container = await app.start(tester, stored: true);
    final pending = Completer<Object>();
    app.api.feeds['/requests/open'] = pending.future;
    final dio = container.read(apiClientProvider);
    final oldRequest = expectLater(
      dio.get('/requests/open'),
      throwsA(isA<DioException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    app.api = FakeYardimAgiApi(UniqueKey().toString())
      ..profileName = 'İkinci Hesap';
    dio.httpClientAdapter = app.api;
    await app.submit(tester);
    pending.complete(401);
    await tester.pumpAndSettle();
    await oldRequest;
    expect(find.text('İkinci Hesap'), findsOneWidget);
    expect(loginButton, findsNothing);
    expect(
      container.read(authControllerProvider).status,
      AuthStatus.authenticated,
    );
    expect(await app.storage.read(key: accessTokenKey), app.api.token);
  });

  testWidgets(
    'merkezi olmayan görevli dar ekranda profil seçeneklerine ulaşır',
    (tester) async {
      app.api.centerless = true;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await app.start(tester, stored: true);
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
    await app.start(tester, stored: true);
    await tapTab(tester, 'Profil');
    final feeds = [...app.api.feedCalls];
    final profileCount = app.api.profileCount;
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
    expect(app.api.feedCalls, feeds);
    expect(app.api.profileCount, profileCount);
    expect(app.api.loginCount, 0);
    expect(await app.storage.read(key: accessTokenKey), app.api.token);
  });

  testWidgets(
    'açık hesap paneli çıkışta kapanır ve sonraki hesabın verileri gösterilir',
    (tester) async {
      final container = await app.start(tester, stored: true);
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
      expect(await app.storage.read(key: accessTokenKey), isNull);

      app.api = FakeYardimAgiApi(UniqueKey().toString())
        ..profileName = 'Deniz Yıldız'
        ..profileEmail = 'deniz@eposta.com'
        ..profileCenter = 'Kıyı Koordinasyon Merkezi'
        ..role = 'VOLUNTEER';
      container.read(apiClientProvider).httpClientAdapter = app.api;
      await app.submit(tester);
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
      expect(await app.storage.read(key: accessTokenKey), app.api.token);
    },
  );

  for (final role in ['ATTENDANT', 'VOLUNTEER']) {
    testWidgets('$role bildirim ve açılır yardım içeriği rolüne uygundur', (
      tester,
    ) async {
      app.api.role = role;
      await app.start(tester, stored: true);
      await tapTab(tester, 'Profil');
      final feeds = [...app.api.feedCalls];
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
      expect(app.api.feedCalls, feeds);
    });
  }
}
