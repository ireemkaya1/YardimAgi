import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/pickup_qr_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/attendant_home_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_qr_screens.dart';
import 'package:yardim_agi/features/coordination/presentation/work_providers.dart';
import 'package:yardim_agi/routing/app_router.dart';
import 'support/fake_yardim_agi_api.dart';
import 'support/volunteer_widget_fixtures.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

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
    personalFixture(app.api, 'PREPARING');
    ValueChanged<String>? cameraScan;
    final container = await app.start(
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
    personalFixture(app.api, 'IN_TRANSIT');
    return {'delivery_id': 724, 'dropoff_token': dropoffFixtureToken};
  }

  testWidgets(
    'geçersiz kısa QR kodu gönderilmez ve kamera yalnız kullanıcı yeniden başlatınca açılır',
    (tester) async {
      final opened = await openPickup(tester);
      opened.scan('abc');
      await tester.pumpAndSettle();
      expect(find.text(PickupQrIssue.invalid.message), findsOneWidget);
      expect(find.byKey(const ValueKey('test-qr-camera')), findsNothing);
      expect(app.api.pickupRequests, isEmpty);
      await tester.tap(find.text('Yeniden Okut'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('test-qr-camera')), findsOneWidget);
      expect(app.api.pickupRequests, isEmpty);
    },
  );

  testWidgets(
    'paket QR yalnız teslimat kimliğiyle ve tek kez gönderilir, Yolda doğrulanınca gösterilir',
    (tester) async {
      final pendingPost = Completer<Object>();
      final pendingStatus = Completer<Object>();
      app.api.onPickup = (_) {
        app.api.feeds['/tasks/mine'] = pendingStatus.future;
        return pendingPost.future;
      };
      final opened = await openPickup(tester);
      final callsBeforeScan = app.api.taskCalls.length;
      opened.scan(pickupFixtureToken);
      opened.scan(pickupFixtureToken);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(app.api.pickupRequests, [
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
      expect(app.api.taskCalls.skip(callsBeforeScan), contains('/tasks/mine'));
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
      expect(app.api.pickupRequests, hasLength(1));
    },
  );

  for (final response in <Object>[
    (409, 'Bu QR başka bir teslimata ait (beklenen=724, okunan=725)'),
    {'delivery_id': 725, 'dropoff_token': dropoffFixtureToken},
  ]) {
    testWidgets(
      'başka teslimatın QR kodu gösterilmez (${response is Record ? '409' : 'yanıt kimliği'})',
      (tester) async {
        app.api.onPickup = (_) => response;
        final opened = await openPickup(tester);
        opened.scan(pickupFixtureToken);
        await tester.pumpAndSettle();
        expect(find.text(PickupQrIssue.wrongDelivery.message), findsOneWidget);
        expect(find.byType(QrImageView), findsNothing);
        expect(opened.container.read(dropoffQrTokenProvider(724)), isNull);
        expect(opened.container.read(dropoffQrTokenProvider(725)), isNull);
        opened.scan(pickupFixtureToken);
        await tester.pumpAndSettle();
        expect(app.api.pickupRequests, hasLength(1));
      },
    );
  }

  testWidgets(
    'zaman aşımından sonra yalnızca durum okunur ve kayıp QR için yol gösterilir',
    (tester) async {
      app.api.onPickup = (options) {
        app.api.feeds['/tasks/mine'] = 503;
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
      final reads = app.api.taskCalls.length;
      personalFixture(app.api, 'IN_TRANSIT');
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(app.api.taskCalls.skip(reads), contains('/tasks/mine'));
      expect(find.text(dropoffQrUnavailable), findsOneWidget);
      expect(app.api.pickupRequests, hasLength(1));
      expect(find.byType(QrImageView), findsNothing);
      await tester.tap(find.text('Teslimat QR Ekranına Geç'));
      await tester.pumpAndSettle();
      expect(find.byType(DropoffQrScreen), findsOneWidget);
      expect(createDropoff, findsOneWidget);
      expect(app.api.reissueRequests, isEmpty);
    },
  );

  testWidgets(
    'sunucu yanıtı geldiğinde Hazırlanıyor durumu QR kodunu henüz açmaz',
    (tester) async {
      app.api.onPickup = (_) => {
        'delivery_id': 724,
        'dropoff_token': dropoffFixtureToken,
      };
      final opened = await openPickup(tester);
      opened.scan(pickupFixtureToken);
      await tester.pumpAndSettle();
      expect(find.byType(PickupQrScreen), findsOneWidget);
      expect(opened.container.read(dropoffQrTokenProvider(724)), isNull);
      expect(find.text('Yeniden Okut'), findsNothing);
      personalFixture(app.api, 'IN_TRANSIT');
      await tester.tap(find.text('Teslimat Durumunu Kontrol Et'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(app.api.pickupRequests, hasLength(1));
    },
  );

  testWidgets('oturum süresi biterse tarayıcı kapanır ve QR saklanmaz', (
    tester,
  ) async {
    app.api.onPickup = (_) => (401, 'Geçersiz oturum');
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
      app.api.onPickup = successfulPickup;
      final opened = await openPickup(tester);
      opened.scan(pickupFixtureToken);
      await tester.pumpAndSettle();
      final container = opened.container;
      expect(find.byType(QrImageView), findsOneWidget);
      personalFixture(app.api, terminal);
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
    app.api.onPickup = successfulPickup;
    final opened = await openPickup(tester);
    opened.scan(pickupFixtureToken);
    await tester.pumpAndSettle();
    final container = opened.container;
    expect(container.read(dropoffQrTokenProvider(724)), dropoffFixtureToken);
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    expect(container.read(dropoffQrTokenProvider(724)), isNull);
    app.api = FakeYardimAgiApi(UniqueKey().toString())
      ..profileName = 'İkinci Gönüllü';
    container.read(apiClientProvider).httpClientAdapter = app.api;
    personalFixture(app.api, 'IN_TRANSIT');
    await app.submit(tester);
    container.read(appRouterProvider).go('/tasks/mine/724/dropoff-qr');
    await tester.pumpAndSettle();
    expect(find.text(dropoffQrUnavailable), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    expect(createDropoff, findsOneWidget);
    expect(app.api.reissueRequests, isEmpty);
  });

  testWidgets(
    'oturum geri yüklenince yoldaki görev QR oluşturmayı sunar; açılış POST göndermez',
    (tester) async {
      personalFixture(app.api, 'IN_TRANSIT');
      final container = await app.start(tester, stored: true);
      await openMyDelivery(tester);
      expect(createDropoff, findsOneWidget);
      expect(showDropoff, findsNothing);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(app.api.reissueRequests, isEmpty);
      final controller = container.read(pickupQrProvider.notifier);
      expect(await controller.reissue(24), isFalse);
      expect(await controller.reissue(725), isFalse);
      expect(app.api.reissueRequests, isEmpty);
    },
  );

  testWidgets(
    'QR kodu doğru teslimat için tek kez oluşturulur ve görüntüleme ekranından yenilenebilir',
    (tester) async {
      personalFixture(app.api, 'IN_TRANSIT');
      final pending = Completer<Object>();
      app.api.onReissue = (_) => pending.future;
      final container = await app.start(tester, stored: true);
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
      expect(app.api.reissueRequests, [(724, null)]);
      pending.complete(reissueFixture());
      await tester.pumpAndSettle();
      expect(find.byType(DropoffQrScreen), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(container.read(dropoffQrTokenProvider(724)), reissuedToken);
      expect(container.read(dropoffQrTokenProvider(24)), isNull);
      expect(find.text(reissuedToken), findsNothing);
      expect(renewDropoff, findsOneWidget);
      app.api.onReissue = (_) => reissueFixture(renewedToken);
      await tester.tap(renewDropoff);
      await tester.pumpAndSettle();
      expect(app.api.reissueRequests, [(724, null), (724, null)]);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(container.read(dropoffQrTokenProvider(724)), renewedToken);
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      await tester.tap(showDropoff);
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(container.read(dropoffQrTokenProvider(724)), renewedToken);
      expect(app.api.reissueRequests, hasLength(2));
    },
  );

  for (final (key, value) in [
    ('purpose', 'PICKUP'),
    ('delivery_status', 'DELIVERED'),
    ('token', ''),
  ]) {
    testWidgets('QR oluşturma geçersiz $key alanını reddeder', (tester) async {
      personalFixture(app.api, 'IN_TRANSIT');
      app.api.onReissue = (_) => {...reissueFixture(), key: value};
      final container = await app.start(tester, stored: true);
      await openMyDelivery(tester);
      await tester.tap(createDropoff);
      await tester.pumpAndSettle();
      expect(app.api.reissueRequests, [(724, null)]);
      expect(find.text(DropoffQrIssue.uncertain.message), findsOneWidget);
      expect(find.byType(DropoffQrScreen), findsNothing);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(createDropoff, findsOneWidget);
    });
  }

  testWidgets(
    'QR oluşturma yetki reddini açıklar ve otomatik tekrar göndermez',
    (tester) async {
      personalFixture(app.api, 'IN_TRANSIT');
      app.api.onReissue = (_) => (403, 'Sunucunun iç yetki ayrıntısı');
      await app.start(tester, stored: true);
      await openMyDelivery(tester);
      await tester.tap(createDropoff);
      await tester.pumpAndSettle();
      expect(find.text(DropoffQrIssue.forbidden.message), findsOneWidget);
      expect(find.text('Sunucunun iç yetki ayrıntısı'), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
      expect(app.api.reissueRequests, [(724, null)]);
    },
  );

  for (final error in [
    DioExceptionType.connectionError,
    DioExceptionType.receiveTimeout,
  ]) {
    testWidgets(
      'QR yenilemede $error sonucu eski kod kaldırılır ve yeni POST otomatik gönderilmez',
      (tester) async {
        personalFixture(app.api, 'IN_TRANSIT');
        app.api.onReissue = (_) => reissueFixture();
        final container = await app.start(tester, stored: true);
        await openMyDelivery(tester);
        await tester.tap(createDropoff);
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsOneWidget);
        app.api.onReissue = (options) =>
            DioException(requestOptions: options, type: error);
        await tester.tap(renewDropoff);
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsNothing);
        expect(container.read(dropoffQrTokenProvider(724)), isNull);
        expect(find.text(DropoffQrIssue.uncertain.message), findsOneWidget);
        expect(createDropoff, findsOneWidget);
        expect(app.api.reissueRequests, hasLength(2));
      },
    );
  }

  testWidgets('yenilemede 401 oturumu kapatır ve mevcut QR kodunu temizler', (
    tester,
  ) async {
    personalFixture(app.api, 'IN_TRANSIT');
    app.api.onReissue = (_) => reissueFixture();
    final container = await app.start(tester, stored: true);
    await openMyDelivery(tester);
    await tester.tap(createDropoff);
    await tester.pumpAndSettle();
    expect(container.read(dropoffQrTokenProvider(724)), reissuedToken);
    app.api.onReissue = (_) => (401, 'Oturum geçersiz');
    await tester.tap(renewDropoff);
    await tester.pumpAndSettle();
    expect(loginButton, findsOneWidget);
    expect(container.read(dropoffQrTokenProvider(724)), isNull);
    expect(find.byType(QrImageView), findsNothing);
    expect(app.api.reissueRequests, hasLength(2));
  });

  testWidgets('önceki oturumun bekleyen QR yanıtı sonraki hesaba aktarılmaz', (
    tester,
  ) async {
    personalFixture(app.api, 'IN_TRANSIT');
    final pending = Completer<Object>();
    final firstApi = app.api;
    app.api.onReissue = (_) => pending.future;
    final container = await app.start(tester, stored: true);
    await openMyDelivery(tester);
    await tester.tap(createDropoff);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(firstApi.reissueRequests, [(724, null)]);
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    app.api = FakeYardimAgiApi(UniqueKey().toString())
      ..profileName = 'İkinci Gönüllü';
    container.read(apiClientProvider).httpClientAdapter = app.api;
    personalFixture(app.api, 'IN_TRANSIT');
    await app.submit(tester);
    pending.complete(reissueFixture());
    await tester.pumpAndSettle();
    await openMyDelivery(tester);
    expect(createDropoff, findsOneWidget);
    expect(container.read(dropoffQrTokenProvider(724)), isNull);
    expect(find.byType(QrImageView), findsNothing);
    expect(app.api.reissueRequests, isEmpty);
  });

  testWidgets(
    'tamamlanan teslimatta yenilenen kod temizlenir ve yeni QR oluşturulamaz',
    (tester) async {
      personalFixture(app.api, 'IN_TRANSIT');
      app.api.onReissue = (_) => reissueFixture();
      final container = await app.start(tester, stored: true);
      await openMyDelivery(tester);
      await tester.tap(createDropoff);
      await tester.pumpAndSettle();
      expect(container.read(dropoffQrTokenProvider(724)), reissuedToken);
      personalFixture(app.api, 'DELIVERED');
      await tester.tap(find.byTooltip('Teslimat durumunu yenile'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsNothing);
      expect(createDropoff, findsNothing);
      expect(renewDropoff, findsNothing);
      expect(
        await container.read(pickupQrProvider.notifier).reissue(724),
        isFalse,
      );
      expect(app.api.reissueRequests, hasLength(1));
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
    personalFixture(app.api, 'IN_TRANSIT');
    app.api.onReissue = (_) => reissueFixture();
    final container = await app.start(tester, stored: true);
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
      app.api.onReissue = (_) => reissue.future;
      final renewing = container.read(pickupQrProvider.notifier).reissue(724);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(app.api.reissueRequests, hasLength(2));

      final pendingActive = Completer<Object>();
      final provider = volunteerTasksProvider(VolunteerTaskFeed.active);
      app.api.feeds['/tasks/mine'] = pendingActive.future;
      final beforeRead = app.api.taskCalls.length;
      final active = container.refresh(provider.future);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(app.api.taskCalls.skip(beforeRead), ['/tasks/mine']);
      final reads = app.api.taskCalls.length;
      reissue.complete(reissueFixture(renewedToken));
      await tester.pump(const Duration(milliseconds: 350));
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(container.read(pickupQrProvider).busy, isTrue);
      expect(find.byType(QrImageView), findsNothing);
      expect(app.api.taskCalls, hasLength(reads));

      personalFixture(app.api, 'DELIVERED');
      pendingActive.complete([]);
      await tester.pumpAndSettle();
      expect(await active, isEmpty);
      expect(await renewing, isFalse);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(find.byType(QrImageView), findsNothing);
      expect(renewDropoff, findsNothing);
      expect(app.api.reissueRequests, hasLength(2));
    },
  );

  testWidgets(
    'paylaşılan aktif görev sağlayıcısı QR durum kontrolüyle hatadan toparlanır',
    (tester) async {
      final container = await openDropoffForStatusCheck(tester);
      final provider = volunteerTasksProvider(VolunteerTaskFeed.active);
      app.api.feeds['/tasks/mine'] = 503;
      final rejected = expectLater(
        container.refresh(provider.future),
        throwsA(isA<DioException>()),
      );
      await tester.pumpAndSettle();
      await rejected;
      expect(container.read(provider).hasError, isTrue);
      expect(find.text('Teslimat tamamlandı.'), findsNothing);
      final reads = app.api.taskCalls.length;

      personalFixture(app.api, 'IN_TRANSIT');
      await tester.tap(find.byTooltip('Teslimat durumunu yenile'));
      await tester.pumpAndSettle();
      expect(app.api.taskCalls.skip(reads), ['/tasks/mine']);
      expect(container.read(provider).requireValue.single.deliveryId, 724);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(app.api.reissueRequests, hasLength(1));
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
        personalFixture(app.api, 'IN_TRANSIT');
        final container = await app.start(tester, stored: true);
        final router = container.read(appRouterProvider);
        router.go('/tasks/mine/724/dropoff-qr');
        await tester.pumpAndSettle();
        expect(createDropoff, findsOneWidget);
        final pending = Completer<Object>();
        app.api.feeds['/tasks/mine'] = pending.future;
        final callsBefore = app.api.taskCalls.length;
        await waitForStatusCheck(tester);
        expect(app.api.taskCalls.skip(callsBefore), ['/tasks/mine']);

        final otherDelivery = {
          ...personalDelivery('IN_TRANSIT'),
          'id': 725,
          'request_id': 25,
        };
        app.api.feeds['/tasks/mine'] = [otherDelivery];
        app.api.feeds['/tasks/mine?active_only=false'] = [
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
        final afterSwitch = app.api.taskCalls.length;
        await waitForStatusCheck(tester);
        await tester.pumpAndSettle();
        expect(app.api.taskCalls.skip(afterSwitch), ['/tasks/mine']);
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
        final before = app.api.taskCalls.length;
        personalFixture(app.api, status);
        await waitForStatusCheck(tester);
        await tester.pumpAndSettle();
        expect(
          app.api.taskCalls.skip(before),
          containsAllInOrder(['/tasks/mine', '/tasks/mine?active_only=false']),
        );
        expect(find.text(message), findsOneWidget);
        expect(find.byType(QrImageView), findsNothing);
        expect(createDropoff, findsNothing);
        expect(renewDropoff, findsNothing);
        expect(find.byTooltip('Teslimat durumunu yenile'), findsNothing);
        expect(container.read(dropoffQrTokenProvider(724)), isNull);
        expect(container.read(pickupQrProvider).deliveryId, isNull);
        final after = app.api.taskCalls.length;
        await tester.pump(const Duration(seconds: 30));
        expect(app.api.taskCalls, hasLength(after));
        expect(app.api.reissueRequests, hasLength(1));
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
      app.api.feeds['/tasks/mine'] = [];
      app.api.feeds['/tasks/mine?active_only=false'] = [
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
      expect(app.api.reissueRequests, hasLength(1));
    },
  );

  for (final failingFeed in ['/tasks/mine', '/tasks/mine?active_only=false']) {
    testWidgets(
      'QR kontrolünde $failingFeed hatası yanlış teslimat sonucu göstermez',
      (tester) async {
        await openDropoffForStatusCheck(tester);
        if (failingFeed != '/tasks/mine') app.api.feeds['/tasks/mine'] = [];
        app.api.feeds[failingFeed] = 503;
        await waitForStatusCheck(tester);
        await tester.pumpAndSettle();
        expect(
          find.text('Güncel teslimat durumu kontrol edilemedi.'),
          findsOneWidget,
        );
        expect(find.text('Teslimat tamamlandı.'), findsNothing);
        expect(find.text('Teslimat iptal edildi.'), findsNothing);
        expect(find.byTooltip('Teslimat durumunu yenile'), findsOneWidget);
        expect(app.api.reissueRequests, hasLength(1));
      },
    );
  }

  testWidgets(
    'bekleyen periyodik QR sorgusu elle veya zamanlayıcıyla paralel çalışmaz',
    (tester) async {
      await openDropoffForStatusCheck(tester);
      final pending = Completer<Object>();
      app.api.feeds['/tasks/mine'] = pending.future;
      final refresh = find.byTooltip('Teslimat durumunu yenile');
      final before = app.api.taskCalls.length;
      await tester.tap(refresh);
      await tester.tap(refresh);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(QrImageView), findsOneWidget);
      expect(app.api.taskCalls.skip(before), ['/tasks/mine']);
      await tester.pump(const Duration(seconds: 30));
      expect(app.api.taskCalls.skip(before), ['/tasks/mine']);
      pending.complete([personalDelivery('IN_TRANSIT')]);
      await tester.pumpAndSettle();
      await waitForStatusCheck(tester);
      await tester.pumpAndSettle();
      expect(app.api.taskCalls.skip(before), ['/tasks/mine', '/tasks/mine']);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(app.api.reissueRequests, hasLength(1));
    },
  );

  testWidgets(
    'QR durum sorgusu bağlantı kesilince sonucu değiştirmez ve sonraki kontrolde toparlanır',
    (tester) async {
      await openDropoffForStatusCheck(tester);
      final pending = Completer<Object>();
      app.api.feeds['/tasks/mine'] = pending.future;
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
      personalFixture(app.api, 'IN_TRANSIT');
      await waitForStatusCheck(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('Güncel teslimat durumu kontrol edilemedi.'),
        findsNothing,
      );
      expect(find.byType(QrImageView), findsOneWidget);
      expect(app.api.reissueRequests, hasLength(1));
    },
  );

  testWidgets('QR ekranı kapatılınca zamanlayıcı ve bekleyen kontrol durur', (
    tester,
  ) async {
    await openDropoffForStatusCheck(tester);
    final pending = Completer<Object>();
    app.api.feeds['/tasks/mine'] = pending.future;
    final before = app.api.taskCalls.length;
    await waitForStatusCheck(tester);
    expect(app.api.taskCalls.skip(before), ['/tasks/mine']);
    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    expect(personalDetail, findsOneWidget);
    final afterBack = app.api.taskCalls.length;
    app.api.feeds['/tasks/mine'] = [personalDelivery('IN_TRANSIT')];
    pending.complete([]);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(app.api.taskCalls, hasLength(afterBack));
    expect(find.text('Teslimat tamamlandı.'), findsNothing);
  });

  testWidgets(
    'QR durumu arka planda sorgulanmaz ve ön planda hemen yenilenir',
    (tester) async {
      await openDropoffForStatusCheck(tester);
      final before = app.api.taskCalls.length;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 30));
      expect(app.api.taskCalls, hasLength(before));
      personalFixture(app.api, 'DELIVERED');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(app.api.taskCalls.skip(before), contains('/tasks/mine'));
      expect(find.text('Teslimat tamamlandı.'), findsOneWidget);
      expect(app.api.reissueRequests, hasLength(1));
    },
  );

  testWidgets(
    'QR durumu sorgulanırken oturum kapanırsa kod ve sorgulama temizlenir',
    (tester) async {
      final container = await openDropoffForStatusCheck(tester);
      final pending = Completer<Object>();
      app.api.feeds['/tasks/mine'] = pending.future;
      final oldApi = app.api;
      final before = oldApi.taskCalls.length;
      await waitForStatusCheck(tester);
      expect(oldApi.taskCalls.skip(before), ['/tasks/mine']);
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(loginButton, findsOneWidget);
      expect(container.read(pickupQrProvider).deliveryId, isNull);
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      app.api = FakeYardimAgiApi(UniqueKey().toString())
        ..profileName = 'İkinci Gönüllü';
      container.read(apiClientProvider).httpClientAdapter = app.api;
      personalFixture(app.api, 'IN_TRANSIT');
      await app.submit(tester);
      final afterLogin = app.api.taskCalls.length;
      pending.complete([]);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(oldApi.taskCalls.skip(before), ['/tasks/mine']);
      expect(app.api.taskCalls, hasLength(afterLogin));
      expect(container.read(dropoffQrTokenProvider(724)), isNull);
      expect(find.byType(DropoffQrScreen), findsNothing);
    },
  );

  testWidgets(
    'çıkıştan sonra gelen eski paket teslim alma yanıtı QR kodu saklamaz',
    (tester) async {
      final pending = Completer<Object>();
      app.api.onPickup = (_) => pending.future;
      final opened = await openPickup(tester);
      opened.scan(pickupFixtureToken);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(app.api.pickupRequests, hasLength(1));
      final container = opened.container;
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      personalFixture(app.api, 'IN_TRANSIT');
      await app.submit(tester);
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
    final container = await app.start(tester, stored: true);
    final router = container.read(appRouterProvider);
    for (final page in ['pickup-qr', 'dropoff-qr']) {
      router.go('/tasks/mine/724/$page');
      await tester.pumpAndSettle();
      expect(find.byType(AttendantHomeScreen), findsOneWidget);
      expect(find.byType(PickupQrScreen), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
    }
    expect(app.api.pickupRequests, isEmpty);
  });
}
