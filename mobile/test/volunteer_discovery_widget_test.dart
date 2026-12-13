import 'dart:async';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/core/theme/app_theme.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/coordination/data/delivery_locations.dart';
import 'package:yardim_agi/features/coordination/presentation/nearby_tasks_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_home_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_personal_task_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_task_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/volunteer_dashboard_cards.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/volunteer_task_card.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/work_list_controls.dart';
import 'support/fake_yardim_agi_api.dart';
import 'support/volunteer_widget_fixtures.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

  testWidgets(
    'uygun görev kartları gerçek alanları ve arama sonuç sayılarını gösterir',
    (tester) async {
      app.api.role = 'VOLUNTEER';
      app.api.feeds['/tasks/available'] = [
        {
          ...availableTaskFixture(8, 'HIGH'),
          'address': 'IŞIKLI Mahallesi',
          'center_name': 'İZMİR Yardım Merkezi',
        },
        {
          ...availableTaskFixture(81, 'LOW'),
          'items': [
            {'name': 'Hijyen paketi', 'quantity': 2, 'unit': 'paket'},
          ],
        },
      ];
      await app.start(tester, stored: true);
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
      app.api.role = 'VOLUNTEER';
      app.api.feeds.addAll({
        '/tasks/available': [
          {...availableTaskFixture(12, 'CRITICAL'), 'distance_km': 10},
          {...availableTaskFixture(14, 'HIGH'), 'distance_km': 1.7},
        ],
        '/tasks/mine': [personalTaskFixture(16, 'IN_TRANSIT')],
        '/tasks/mine?active_only=false': [
          personalTaskFixture(16, 'IN_TRANSIT'),
          {
            ...personalTaskFixture(
              18,
              'DELIVERED',
              deliveredAt: DateTime.utc(2026, 6, 8),
            ),
            'prepared_at': '2026-06-07T10:00:00Z',
            'picked_up_at': '2026-06-07T11:00:00Z',
          },
          {
            ...personalTaskFixture(20, 'CANCELLED'),
            'cancelled_at': '2026-06-10T14:00:00+03:00',
          },
        ],
      });
      await app.start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      const history = '/tasks/mine?active_only=false';
      final historyBefore = app.api.taskCalls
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
        app.api.taskCalls.where((path) => path == history),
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
        app.api.taskCalls.where((path) => path == history),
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
      app.api.role = 'VOLUNTEER';
      app.api.feeds['/tasks/available'] = pending.future;
      await app.start(tester, stored: true, settle: false);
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
      app.api.feeds['/tasks/available'] = [];
      await tester.tap(find.text('Tekrar Dene'));
      await tester.pumpAndSettle();
      expect(find.text('Uygun Görevler (0)'), findsOneWidget);
      expect(find.text('Gösterilecek görev yok.'), findsOneWidget);
      app.api.feeds['/tasks/available'] = [availableTaskFixture(15, 'HIGH')];
      final callsBefore = app.api.taskCalls.length;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(app.api.taskCalls.skip(callsBefore), ['/tasks/available']);
      expect(find.text('Uygun Görevler (1)'), findsOneWidget);
      expect(find.text('#TA-15'), findsOneWidget);
    },
  );

  testWidgets('hesap değişince kişisel görevler önceki oturumdan kalmaz', (
    tester,
  ) async {
    app.api.role = 'VOLUNTEER';
    app.api.feeds['/tasks/mine'] = [personalTaskFixture(19, 'PREPARING')];
    final container = await app.start(tester, stored: true);
    await tapTab(tester, 'Görevler');
    await tester.tap(personalTaskTab);
    await tester.pumpAndSettle();
    expect(find.text('#TA-19'), findsOneWidget);
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    app.api = FakeYardimAgiApi(UniqueKey().toString())..role = 'VOLUNTEER';
    app.api.feeds['/tasks/mine'] = [personalTaskFixture(23, 'ASSIGNED')];
    container.read(apiClientProvider).httpClientAdapter = app.api;
    await app.submit(tester);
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
        app.api.role = 'VOLUNTEER';
        app.api.feeds['/tasks/available'] = [
          {
            ...availableTaskFixture(81, 'CRITICAL'),
            'address':
                'Yıldırım Mahallesi, Turan Sokak, sağlık çadırının yanındaki ikinci giriş',
          },
        ];
        await app.start(tester, stored: true);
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
    app.api.role = 'VOLUNTEER';
    app.locations.devicePoint = const LatLng(0, 0);
    app.api.feeds['/tasks/available'] = [
      for (var id = 1; id <= 6; id++)
        {
          ...availableTaskFixture(id, id == 2 ? 'LOW' : 'HIGH'),
          'center_id': id,
          'longitude': null,
          'latitude': null,
          'address': id == 1 ? 'Çınar Mahallesi' : 'Güney Mahallesi',
          'distance_km': 1.365,
        },
    ];
    app.api.feeds['/centers'] = [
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
      await app.start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      expect(app.locations.locationCalls, 0);
      expect(app.api.feedCalls.where((path) => path == '/centers'), isEmpty);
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
      expect(app.locations.locationCalls, 1);
      expect(
        app.api.feedCalls.where((path) => path == '/centers'),
        hasLength(1),
      );
      await tester.tap(personalTaskTab);
      await tester.pumpAndSettle();
      expect(nearbySwitch, findsNothing);
    },
  );

  testWidgets(
    'yakın merkez sırası izin istemez, detay iki ayrı mesafeyi gösterir ve görev üstlenilir',
    (tester) async {
      nearbyFixture(tester);
      app.locations.devicePoint = const LatLng(0.1536, 0);
      app.api.onClaim = (_) {
        app.api.feeds['/tasks/available'] = [];
        app.api.feeds['/tasks/mine'] = [
          {...personalTaskFixture(2, 'ASSIGNED'), 'id': 723},
        ];
        return {'delivery_id': 723};
      };
      await app.start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      await pickTaskFilters(tester, ['Bana en yakın merkez']);
      expect(app.locations.locationCalls, 0);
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
      expect(app.locations.locationCalls, 1);
      expect(
        app.api.feedCalls.where((path) => path == '/centers'),
        hasLength(1),
      );
      await showClaimDialog(tester);
      await tester.tap(dialogClaim);
      await tester.pumpAndSettle();
      expect(app.api.claimRequests, [2]);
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
        app.locations.readDevicePoint = () async => throw error;
        await app.start(tester, stored: true);
        await tapTab(tester, 'Görevler');
        await toggleNearby(tester);
        expect(find.textContaining(message), findsOneWidget);
        expect(find.text('Uygun Görevler (6)'), findsOneWidget);
        expect(find.textContaining('Merkeze uzaklığın:'), findsNothing);
        expect(app.api.feedCalls.where((path) => path == '/centers'), isEmpty);
        if (settings != null) {
          await tester.tap(find.text(settings));
          await tester.pumpAndSettle();
          expect(
            app.locations.locationSettingsCalls,
            settings == 'Konum ayarları' ? 1 : 0,
          );
          expect(
            app.locations.appSettingsCalls,
            settings == 'Uygulama ayarları' ? 1 : 0,
          );
        }
        app.locations.readDevicePoint = null;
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
      final centers = app.api.feeds['/centers']!;
      app.api.feeds['/centers'] = 500;
      await app.start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      await toggleNearby(tester);
      expect(
        find.textContaining('Yardım merkezi konumları yüklenemedi'),
        findsOneWidget,
      );
      expect(find.text('Uygun Görevler (6)'), findsOneWidget);
      app.api.feeds['/centers'] = centers;
      await tester.tap(find.text('Merkezleri tekrar yükle'));
      await tester.pumpAndSettle();
      expect(find.text('Uygun Görevler (2)'), findsOneWidget);
      expect(app.locations.locationCalls, 1);
      expect(
        app.api.feedCalls.where((path) => path == '/centers'),
        hasLength(2),
      );
    },
  );

  testWidgets('tek GPS isteği çalışır ve eski sonuç yeni açılışa uygulanmaz', (
    tester,
  ) async {
    nearbyFixture(tester);
    final old = Completer<LatLng>();
    final pending = Completer<LatLng>();
    app.locations.readDevicePoint = () =>
        app.locations.locationCalls == 1 ? old.future : pending.future;
    final container = await app.start(tester, stored: true);
    await tapTab(tester, 'Görevler');
    await toggleNearby(tester);
    final controller = container.read(nearbyTasksProvider.notifier);
    await controller.refresh();
    expect(app.locations.locationCalls, 1);
    await toggleNearby(tester);
    await toggleNearby(tester);
    expect(app.locations.locationCalls, 1);
    old.complete(const LatLng(1, 0));
    await tester.pumpAndSettle();
    expect(app.locations.locationCalls, 2);
    expect(container.read(nearbyTasksProvider).point, isNull);
    pending.complete(const LatLng(0, 0));
    await tester.pumpAndSettle();
    expect(find.text('Uygun Görevler (2)'), findsOneWidget);
    app.locations.readDevicePoint = null;
    app.locations.devicePoint = const LatLng(0.6, 0);
    await tester.tap(find.text('Konumu yenile'));
    await tester.pumpAndSettle();
    expect(app.locations.locationCalls, 3);
    expect(find.text('#TA-4'), findsOneWidget);
    expect(find.text('#TA-1'), findsNothing);
    expect(app.api.feedCalls.where((path) => path == '/centers'), hasLength(1));
  });

  testWidgets(
    'çıkış cihaz konumunu temizler ve bekleyen GPS yanıtı sonraki hesaba geçmez',
    (tester) async {
      nearbyFixture(tester);
      final container = await app.start(tester, stored: true);
      await tapTab(tester, 'Görevler');
      await toggleNearby(tester);
      expect(container.read(nearbyTasksProvider).point, const LatLng(0, 0));
      final pending = Completer<LatLng>();
      app.locations.readDevicePoint = () => pending.future;
      await tester.tap(find.text('Konumu yenile'));
      await tester.pumpAndSettle();
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(container.read(nearbyTasksProvider).point, isNull);
      app.api = FakeYardimAgiApi(UniqueKey().toString())..role = 'VOLUNTEER';
      container.read(apiClientProvider).httpClientAdapter = app.api;
      await app.submit(tester);
      await tapTab(tester, 'Görevler');
      pending.complete(const LatLng(1, 0));
      await tester.pumpAndSettle();
      final nearby = container.read(nearbyTasksProvider);
      expect(nearby.point, isNull);
      expect(nearby.enabled, isFalse);
      expect(nearby.radiusKm, 25);
      expect(app.api.feedCalls.where((path) => path == '/centers'), isEmpty);
    },
  );

  testWidgets('yakınlık kontrolleri 320 dp ve büyük yazıyla erişilebilir', (
    tester,
  ) async {
    nearbyFixture(tester);
    tester.view.physicalSize = const Size(320, 730);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await app.start(tester, stored: true);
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
      app.api
        ..role = 'VOLUNTEER'
        ..centerless = true
        ..profileName = 'Deniz Kaya';
      app.api.feeds.addAll({
        '/tasks/available': [
          availableTaskFixture(61, 'CRITICAL'),
          availableTaskFixture(12, 'CRITICAL'),
          availableTaskFixture(45, 'MEDIUM'),
        ],
        '/tasks/mine': [personalTaskFixture(39, 'IN_TRANSIT')],
        '/tasks/mine?active_only=false': [
          personalTaskFixture(39, 'IN_TRANSIT'),
          personalTaskFixture(
            31,
            'DELIVERED',
            deliveredAt: DateTime(now.year, now.month, 1, 12).toUtc(),
          ),
          personalTaskFixture(
            29,
            'DELIVERED',
            deliveredAt: DateTime(now.year, now.month, 0, 12).toUtc(),
          ),
          personalTaskFixture(10, 'CANCELLED', deliveredAt: now.toUtc()),
        ],
      });
      await app.start(tester, stored: true);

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
        app.api.taskCalls,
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
      app.api.role = 'VOLUNTEER';
      app.api.feeds.addAll({
        '/tasks/available': waiting.future,
        '/tasks/mine': 500,
        '/tasks/mine?active_only=false': 500,
      });
      await app.start(tester, stored: true, settle: false);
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

      app.api.feeds.addAll({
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
      final beforeRefresh = app.api.taskCalls.length;
      await tester.drag(find.byType(ListView).first, const Offset(0, 340));
      await tester.pumpAndSettle();
      expect(
        app.api.taskCalls.skip(beforeRefresh),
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
    app.api.role = 'VOLUNTEER';
    app.api.feeds['/tasks/mine'] = [personalTaskFixture(19, 'PREPARING')];
    final container = await app.start(tester, stored: true);
    expect(find.text('#TA-19'), findsOneWidget);
    expect(find.text('Hazırlanıyor'), findsOneWidget);
    await container.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    app.api = FakeYardimAgiApi(UniqueKey().toString())
      ..role = 'VOLUNTEER'
      ..profileName = 'Selin Uzun'
      ..centerless = true;
    app.api.feeds['/tasks/mine'] = [personalTaskFixture(20, 'ASSIGNED')];
    container.read(apiClientProvider).httpClientAdapter = app.api;
    await app.submit(tester);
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
        app.api
          ..role = 'VOLUNTEER'
          ..profileName = 'Deniz Kaya Yıldırımoğlu';
        app.api.feeds.addAll({
          '/tasks/mine': [personalTaskFixture(31, 'ASSIGNED')],
          '/tasks/available': [
            availableTaskFixture(32, 'CRITICAL'),
            availableTaskFixture(33, 'HIGH'),
          ],
        });
        await app.start(tester, stored: true);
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
}
