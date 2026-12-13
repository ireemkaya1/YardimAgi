import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/coordination/data/request_detail.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_confirmation_scanner_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/work_providers.dart';
import 'package:yardim_agi/routing/app_router.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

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
      app.api.feeds[detailPath] = detail;
      app.api.onDeliveryQrRequest = (options) {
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
        app.api.feeds[detailPath] = {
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
      final container = await app.start(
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
      expect(app.api.deliveryQrRequests, hasLength(1));
      expect(app.api.deliveryQrRequests.single.$1, '/deliveries/inspect-token');
      expect(app.api.deliveryQrRequests.single.$2, {'token': token});
      final feedCounts = {
        for (final path in ['/requests/open', '/requests/mine'])
          path: app.api.feedCalls.where((call) => call == path).length,
      };
      final router = container.read(appRouterProvider);
      expect(
        router.routeInformationProvider.value.uri.toString(),
        isNot(contains(token)),
      );
      await tester.tap(find.text('Teslimatı Onayla'));
      await tester.pumpAndSettle();
      expect(app.api.deliveryQrRequests, hasLength(2));
      expect(app.api.deliveryQrRequests.last.$1, '/deliveries/confirm');
      expect(app.api.deliveryQrRequests.last.$2, {
        'token': token,
        'delivery_id': deliveryId,
      });
      for (final entry in feedCounts.entries) {
        expect(
          app.api.feedCalls.where((path) => path == entry.key).length,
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
      expect(app.api.feedCalls, contains(detailPath));
    },
  );

  testWidgets(
    'QR incelemesindeki 401 mevcut oturumu temizler ve girişe döner',
    (tester) async {
      app.api.onDeliveryQrRequest = (_) => (401, 'Expired session');
      ValueChanged<String>? scan;
      final container = await app.start(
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
      expect(await app.storage.read(key: accessTokenKey), isNull);
      expect(app.api.deliveryQrRequests.map((request) => request.$1), [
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
      app.api.feeds[path] = current;
      app.api.onDeliveryQrRequest = (options) {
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
      final container = await app.start(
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
      app.api.feeds[path] = {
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
      expect(app.api.deliveryQrRequests.map((request) => request.$1), [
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
      app.api.feeds[detailPath] = detail;
      app.api.onDeliveryQrRequest = (options) {
        if (options.path == '/deliveries/inspect-token') {
          return {
            'request_id': 17,
            'delivery_id': 724,
            'purpose': 'DROPOFF',
            'is_usable': true,
            'delivery_status': 'IN_TRANSIT',
          };
        }
        app.api.feeds[detailPath] = {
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
      final container = await app.start(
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
      expect(app.api.deliveryQrRequests.map((request) => request.$1), [
        '/deliveries/inspect-token',
        '/deliveries/confirm',
      ]);
      expect(app.api.deliveryQrRequests.last.$2, {
        'token': token,
        'delivery_id': 724,
      });
      await tester.tap(find.text('Teslimat Durumunu Kontrol Et'));
      await tester.pumpAndSettle();
      expect(find.text('Talep #17'), findsOneWidget);
      expect(action, findsNothing);
      expect(
        app.api.feedCalls.where((path) => path == detailPath),
        hasLength(2),
      );
      expect(app.api.deliveryQrRequests, hasLength(2));
    },
  );
}
