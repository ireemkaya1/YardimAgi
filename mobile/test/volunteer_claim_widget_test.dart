import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_claim_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/volunteer_dashboard_cards.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/volunteer_task_card.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/work_list_controls.dart';
import 'package:yardim_agi/features/coordination/presentation/work_providers.dart';
import 'package:yardim_agi/routing/app_router.dart';
import 'support/fake_yardim_agi_api.dart';
import 'support/volunteer_widget_fixtures.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

  void claimFixture({bool coordinates = false}) {
    app.api.role = 'VOLUNTEER';
    app.api.feeds['/tasks/available'] = [
      {
        ...availableTaskFixture(14, 'HIGH'),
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

  testWidgets(
    'görev detayı merkez kimliğini, iki harita noktasını ve yardım kalemlerini kullanır',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 1150);
      addTearDown(tester.view.reset);
      claimFixture(coordinates: true);
      app.api.feeds['/centers'] = [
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
      await app.start(tester, stored: true);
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
      expect(
        app.api.feedCalls.where((path) => path == '/centers'),
        hasLength(1),
      );
      expect(
        app.api.feedCalls.where((path) => path.startsWith('/requests/')),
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
      app.api.feeds['/centers'] = 500;
      await app.start(tester, stored: true);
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
      expect(
        app.api.feedCalls.where((path) => path == '/centers'),
        hasLength(2),
      );
    },
  );

  testWidgets(
    'onaydan sonra tek POST gerçek talep kimliğini kullanır ve güncel teslimatı açar',
    (tester) async {
      claimFixture();
      final response = Completer<Object>();
      app.api.onClaim = (_) => response.future;
      final container = await app.start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      expect(
        find.textContaining('Yardım paketini belirtilen merkezden'),
        findsOneWidget,
      );
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(app.api.claimRequests, isEmpty);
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
      expect(app.api.claimRequests, [14]);
      final beforeRefresh = app.api.taskCalls.length;
      app.api.feeds['/tasks/available'] = [];
      app.api.feeds['/tasks/mine'] = [
        {...personalTaskFixture(14, 'ASSIGNED'), 'id': 123},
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
        app.api.taskCalls.skip(beforeRefresh),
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
    app.api.feeds['/tasks/mine'] = 500;
    await app.start(tester, stored: true);
    await openVolunteerDetail(tester);
    expect(find.text('Aktif görev bilgisi yüklenemedi.'), findsOneWidget);
    expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
    app.api.feeds['/tasks/mine'] = [personalTaskFixture(18, 'PREPARING')];
    await tester.tap(find.text('Aktif görevleri tekrar yükle'));
    await tester.pumpAndSettle();
    expect(find.text(activeVolunteerTaskMessage), findsOneWidget);
    expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
    expect(app.api.claimRequests, isEmpty);
  });

  testWidgets(
    'çakışma iki görev akışını yeniler ve artık uygun olmayan görevi kilitler',
    (tester) async {
      claimFixture();
      app.api.onClaim = (_) {
        app.api.feeds['/tasks/available'] = [];
        return (
          409,
          'Görev üstlenilemez: talep ASSIGNED durumunda (başka gönüllü almış olabilir)',
        );
      };
      await app.start(tester, stored: true);
      await openVolunteerDetail(tester);
      final before = app.api.taskCalls.length;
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
        app.api.taskCalls.skip(before),
        unorderedEquals(['/tasks/available', '/tasks/mine']),
      );
    },
  );

  testWidgets(
    'zaman aşımında POST tekrarı engellenir ve doğrulama mevcut teslimatı bulur',
    (tester) async {
      claimFixture();
      app.api.onClaim = (options) {
        app.api.feeds['/tasks/mine'] = 500;
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await app.start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(find.text(VolunteerClaimIssue.timeout.message), findsOneWidget);
      expect(find.text('Güncel görev durumu doğrulanamadı.'), findsOneWidget);
      expect(tester.widget<FilledButton>(pageClaimButton).onPressed, isNull);
      app.api.feeds['/tasks/available'] = [];
      app.api.feeds['/tasks/mine'] = [
        {...personalTaskFixture(14, 'ASSIGNED'), 'id': 98},
      ];
      await tester.tap(find.text('Görev durumunu yeniden kontrol et'));
      await tester.pumpAndSettle();
      expect(app.api.claimRequests, [14]);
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
      app.api.onClaim = (options) {
        app.api.feeds['/tasks/available'] = 503;
        app.api.feeds['/tasks/mine'] = [
          {...personalTaskFixture(14, 'ASSIGNED'), 'id': 98},
        ];
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await app.start(tester, stored: true);
      await openVolunteerDetail(tester);
      final before = app.api.taskCalls.length;
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(
        app.api.taskCalls.skip(before),
        containsAll(['/tasks/available', '/tasks/mine']),
      );
      expect(app.api.claimRequests, [14]);
      expect(tester.widget<WorkListTab>(personalTaskTab).selected, isTrue);
      final task = tester
          .widget<VolunteerTaskCard>(find.byType(VolunteerTaskCard))
          .task;
      expect((task.requestId, task.deliveryId), (14, 98));
    },
  );

  for (final (label, records) in [
    ('farklı talep', [personalTaskFixture(15, 'ASSIGNED')]),
    (
      'geçersiz teslimat',
      [
        {...personalTaskFixture(14, 'ASSIGNED'), 'id': 0},
      ],
    ),
    (
      'çelişkili teslimatlar',
      [
        {...personalTaskFixture(14, 'ASSIGNED'), 'id': 98},
        {...personalTaskFixture(14, 'ASSIGNED'), 'id': 99},
      ],
    ),
  ]) {
    testWidgets('üstlenme zaman aşımında $label başarı sayılmaz', (
      tester,
    ) async {
      claimFixture();
      app.api.onClaim = (options) {
        app.api.feeds['/tasks/mine'] = records;
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await app.start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(volunteerDetail, findsOneWidget);
      expect(find.text('Görev başarıyla üstlenildi.'), findsNothing);
      expect(app.api.claimRequests, [14]);
    });
  }

  testWidgets('üstlenme doğrulamasının eski yanıtı yeni oturuma taşınmaz', (
    tester,
  ) async {
    claimFixture();
    final pending = Completer<Object>();
    final oldApi = app.api;
    app.api.onClaim = (options) {
      oldApi.feeds['/tasks/mine'] = pending.future;
      return DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
      );
    };
    final container = await app.start(tester, stored: true);
    await openVolunteerDetail(tester);
    await showClaimDialog(tester);
    final reads = oldApi.taskCalls.length;
    await tester.tap(dialogClaim);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(oldApi.taskCalls.skip(reads), contains('/tasks/mine'));
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    app.api = FakeYardimAgiApi(UniqueKey().toString())..role = 'VOLUNTEER';
    container.read(apiClientProvider).httpClientAdapter = app.api;
    await app.submit(tester);
    pending.complete([
      {...personalTaskFixture(14, 'ASSIGNED'), 'id': 98},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Görev başarıyla üstlenildi.'), findsNothing);
    expect(volunteerDetail, findsNothing);
    expect(oldApi.claimRequests, [14]);
    expect(app.api.claimRequests, isEmpty);
  });

  for (final (label, activeRecords) in <(String, List<Object?>)>[
    ('bireysel durum bilinmiyor', [personalTaskFixture(16, 'UNRECOGNIZED')]),
    (
      'bireysel durum eksik',
      [
        {...personalTaskFixture(16, 'ASSIGNED'), 'status': null},
      ],
    ),
    (
      'aktif listede terminal durum var',
      [personalTaskFixture(16, 'DELIVERED')],
    ),
    (
      'geçerli ve bozuk kayıt birlikte',
      [
        personalTaskFixture(16, 'ASSIGNED'),
        {...personalTaskFixture(17, 'IN_TRANSIT'), 'id': '107'},
      ],
    ),
  ]) {
    testWidgets('üstlenme öncesi $label ise aktif liste güvenilir sayılmaz', (
      tester,
    ) async {
      claimFixture();
      app.api.feeds['/tasks/mine'] = activeRecords;
      final container = await app.start(tester, stored: true);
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
      expect(app.api.claimRequests, isEmpty);
    });
  }

  testWidgets(
    'üstlenme zaman aşımında doğru kayıt yanındaki ikinci aktif teslimat başarı sayılmaz',
    (tester) async {
      claimFixture();
      app.api.onClaim = (options) {
        app.api.feeds['/tasks/mine'] = [
          {...personalTaskFixture(14, 'ASSIGNED'), 'id': 98},
          personalTaskFixture(15, 'IN_TRANSIT'),
        ];
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await app.start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(volunteerDetail, findsOneWidget);
      expect(find.text('Güncel görev durumu doğrulanamadı.'), findsOneWidget);
      expect(find.text('Görev başarıyla üstlenildi.'), findsNothing);
      expect(app.api.claimRequests, [14]);
    },
  );

  testWidgets('bozuk kalem içeren uygun görev listesi üstlenmeye izin vermez', (
    tester,
  ) async {
    claimFixture();
    final container = await app.start(tester, stored: true);
    await openVolunteerDetail(tester);
    final provider = volunteerTasksProvider(VolunteerTaskFeed.available);
    app.api.feeds['/tasks/available'] = [
      availableTaskFixture(14, 'HIGH'),
      {
        ...availableTaskFixture(15, 'LOW'),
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
    expect(app.api.claimRequests, isEmpty);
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
      app.api.onClaim = (options) => status == 0
          ? DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              message: detail,
            )
          : (status, detail);
      await app.start(tester, stored: true);
      await openVolunteerDetail(tester);
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(find.text(issue.message), findsOneWidget);
      expect(find.textContaining('private server data'), findsNothing);
      expect(app.api.claimRequests, [14]);
    });
  }

  testWidgets('üstlenme sırasında 401 mevcut oturumu kapatır', (tester) async {
    claimFixture();
    app.api.onClaim = (_) => (401, 'Geçersiz oturum');
    await app.start(tester, stored: true);
    await openVolunteerDetail(tester);
    await showClaimDialog(tester);
    await tester.tap(dialogClaim);
    await tester.pumpAndSettle();
    expect(volunteerDetail, findsNothing);
    expect(loginButton, findsOneWidget);
    expect(find.text(VolunteerClaimIssue.session.message), findsOneWidget);
    expect(await app.storage.read(key: accessTokenKey), isNull);
  });

  for (final role in ['ATTENDANT', 'ADMIN', 'SIGNED_OUT']) {
    testWidgets('$role gönüllü görev detayına erişemez', (tester) async {
      app.api.role = role;
      final container = await app.start(tester, stored: role != 'SIGNED_OUT');
      container.read(appRouterProvider).go('/tasks/14');
      await tester.pumpAndSettle();
      expect(volunteerDetail, findsNothing);
      expect(app.api.taskCalls, isEmpty);
      expect(app.api.feedCalls, isNot(contains('/centers')));
    });
  }

  testWidgets(
    'detay açılışta listede görünen eski görev ve aktif görev verisini tazeler',
    (tester) async {
      claimFixture();
      await app.start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      expect(find.text('Güney Mahallesi'), findsOneWidget);
      app.api.feeds['/tasks/available'] = [
        {
          ...availableTaskFixture(14, 'HIGH'),
          'address': 'Güncellenen teslimat adresi',
          'latitude': null,
        },
      ];
      app.api.feeds['/tasks/mine'] = [personalTaskFixture(18, 'IN_TRANSIT')];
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
      app.api.feeds['/tasks/available'] = [
        {
          ...availableTaskFixture(14, 'HIGH'),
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
      await app.start(tester, stored: true);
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
}
