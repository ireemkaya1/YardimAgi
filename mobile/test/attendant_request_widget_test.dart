import 'dart:async';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/core/theme/app_theme.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/request_list_filters.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/attendant_home_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_map_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/request_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/request_list_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/dashboard_request_group.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/request_filters_sheet.dart';
import 'package:yardim_agi/features/coordination/presentation/work_providers.dart';
import 'package:yardim_agi/routing/app_router.dart';
import 'support/fake_yardim_agi_api.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

  testWidgets(
    'liste beklerken yükleniyor görünür ve yenileme veriyi günceller',
    (tester) async {
      final response = Completer<Object>();
      app.api.feeds['/requests/mine'] = response.future;
      await app.start(tester, stored: true, settle: false);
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

      app.api.feeds['/requests/mine'] = [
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
      app.api.feeds[path] = {
        ...requestDetailFixture(24),
        'contact_name': 'Önceki Hesap İletişimi',
      };
      final container = await app.start(tester, stored: true);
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
      app.api = FakeYardimAgiApi(UniqueKey().toString())
        ..profileName = 'Sonraki Hesap';
      final pending = Completer<Object>();
      app.api.feeds[path] = pending.future;
      container.read(apiClientProvider).httpClientAdapter = app.api;
      await app.submit(tester);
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
      app.api.centerless = true;
      app.api.feeds['/requests/open'] = [
        dashboardRequest(41, 'OPEN', 'CRITICAL', 3),
        dashboardRequest(42, 'MATCHED', 'CRITICAL', 2),
        dashboardRequest(43, 'MATCHED', 'HIGH', 1),
        dashboardRequest(44, 'DELIVERED', 'HIGH', 4),
        dashboardRequest(45, 'OPEN', 'MEDIUM', 5),
        dashboardRequest(46, 'CANCELLED', 'CRITICAL', 1),
      ];
      app.api.feeds['/requests/mine'] = [
        dashboardRequest(51, 'MATCHED', 'HIGH', 1),
        dashboardRequest(53, 'ASSIGNED', 'MEDIUM', 5),
        dashboardRequest(52, 'PREPARING', 'LOW', 2),
        dashboardRequest(55, 'DELIVERED', 'CRITICAL', 7),
        dashboardRequest(54, 'CANCELLED', 'HIGH', 6),
      ];
      await app.start(tester, stored: true);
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
        app.api.feedCalls,
        unorderedEquals(['/requests/open', '/requests/mine']),
      );
    },
  );

  testWidgets('oturumdaki ad boşsa karşılama yalnızca selamı gösterir', (
    tester,
  ) async {
    app.api.profileName = '   ';
    await app.start(tester, stored: true);
    expect(inDashboard(find.text('Hoş geldiniz')), findsOneWidget);
    expect(inDashboard(find.text('')), findsNothing);
    expect(inDashboard(find.text('   ')), findsNothing);
  });

  testWidgets(
    'ana sayfa kısayolları mevcut listeyi temiz arama ve doğru süzgeçle açar',
    (tester) async {
      app.api.feeds['/requests/open'] = [
        dashboardRequest(61, 'OPEN', 'CRITICAL', 3),
        dashboardRequest(62, 'MATCHED', 'HIGH', 2),
      ];
      app.api.feeds['/requests/mine'] = [
        dashboardRequest(71, 'PREPARING', 'MEDIUM', 3),
        dashboardRequest(72, 'CANCELLED', 'LOW', 4),
        dashboardRequest(73, 'DELIVERED', 'LOW', 5),
      ];
      await app.start(tester, stored: true);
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
    app.api.feeds['/requests/open'] = [
      dashboardRequest(81, 'OPEN', 'CRITICAL', 2),
    ];
    app.api.feeds['/requests/mine'] = [
      dashboardRequest(82, 'ASSIGNED', 'HIGH', 4),
    ];
    for (final id in [81, 82]) {
      app.api.feeds['/requests/$id'] = requestDetailFixture(id);
    }
    await app.start(tester, stored: true);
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
      app.api.feeds['/requests/open'] = pending.future;
      app.api.feeds['/requests/mine'] = 503;
      await app.start(tester, stored: true, settle: false);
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
      app.api.feeds['/requests/mine'] = [];
      await tapVisible(tester, 'Tekrar Dene');
      await tester.pumpAndSettle();
      expect(
        inDashboard(find.text('Aktif kişisel talep bulunmuyor.')),
        findsOneWidget,
      );
      app.api.feeds['/requests/open'] = [
        for (var index = 0; index < 50; index++)
          dashboardRequest(100 + index, 'OPEN', 'HIGH', 1),
      ];
      app.api.feeds['/requests/mine'] = [
        dashboardRequest(98, 'OPEN', 'MEDIUM', 1),
      ];
      final scroll = inDashboard(find.byType(Scrollable));
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      final callsBeforeRefresh = app.api.feedCalls.length;
      await tester.drag(
        inDashboard(find.byType(ListView)),
        const Offset(0, 350),
      );
      await tester.pumpAndSettle();
      expect(
        app.api.feedCalls.skip(callsBeforeRefresh),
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
      await app.start(tester, stored: true);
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
      app.api.feeds['/requests/open'] = [
        {
          ...dashboardRequest(61, 'OPEN', 'HIGH', 1),
          'address':
              'Yıldırım Mahallesi, Turan Sokak, sağlık çadırının ikinci girişi',
        },
      ];
      await app.start(tester, stored: true);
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
      app.api.feeds['/requests/open'] = [
        {...requestDetailFixture(81), 'address': 'Bölgedeki açık talep'},
        {
          ...requestDetailFixture(82),
          'status': 'DELIVERED',
          'address': 'Bölgedeki teslim edilen',
        },
      ];
      app.api.feeds['/requests/mine'] = [
        {...requestDetailFixture(91), 'address': 'Kendi açık talebim'},
        {
          ...requestDetailFixture(92),
          'status': 'DELIVERED',
          'address': 'Kendi teslim edilen talebim',
        },
      ];
      await app.start(tester, stored: true);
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
        app.api.feedCalls,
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
    await app.start(tester, stored: true);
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
    app.api.feeds['/requests/open'] = [
      {...requestDetailFixture(41), 'address': 'IŞIKLI Mahallesi'},
      {
        ...requestDetailFixture(42),
        'address': 'İzmir',
        'description': 'Çadırın girişinde',
      },
    ];
    await app.start(tester, stored: true);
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
      app.api.feedCalls,
      everyElement(anyOf('/requests/open', '/requests/mine')),
    );
  });

  testWidgets('talep listesi hatadan sonra tekrar yüklenebilir', (
    tester,
  ) async {
    app.api.feeds['/requests/open'] = 503;
    await app.start(tester, stored: true);
    await tapTab(tester, 'Talepler');
    expect(find.text('Liste yüklenemedi.'), findsOneWidget);
    app.api.feeds['/requests/open'] = [requestDetailFixture(41)];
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
        app.api.feeds['/requests/open'] = [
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
        await app.start(tester, stored: true);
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
      app.api.feeds[feed] = [
        for (var index = 0; index < 20; index++)
          {
            ...requestDetailFixture(baseId + index),
            'address': 'Liste adresi ${baseId + index}',
          },
      ];
      final id = baseId + 6;
      final path = '/requests/$id';
      app.api.feeds[path] = requestDetailFixture(id);
      await app.start(tester, stored: true);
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
      expect(app.api.feedCalls.where((call) => call == path), hasLength(1));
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
      if (stored) app.api.role = role;
      final container = await app.start(tester, stored: stored);
      container.read(appRouterProvider).go('/requests/24');
      await tester.pumpAndSettle();
      expect(stored ? find.text(destination) : loginButton, findsOneWidget);
      expect(find.byType(RequestDetailScreen), findsNothing);
      expect(app.api.feedCalls, isNot(contains('/requests/24')));
    });
  }

  testWidgets(
    'detay yüklenir, hata sonrası yeniden denenir ve çekerek yenilenir',
    (tester) async {
      const path = '/requests/24';
      final pending = Completer<Object>();
      app.api.feeds[path] = pending.future;
      final container = await app.start(tester, stored: true);
      container.read(appRouterProvider).go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Talep yükleniyor'), findsOneWidget);
      pending.complete(503);
      await tester.pumpAndSettle();
      expect(find.text('Talep yüklenemedi.'), findsOneWidget);

      app.api.feeds[path] = requestDetailFixture(24);
      await tester.tap(find.text('Tekrar Dene'));
      await tester.pumpAndSettle();
      expect(find.text('Talep #24'), findsOneWidget);
      expect(find.text('Aciliyet: Yüksek'), findsOneWidget);

      app.api.feeds[path] = {
        ...requestDetailFixture(24),
        'urgency': 'CRITICAL',
      };
      await tester.drag(find.byType(ListView), const Offset(0, 340));
      await tester.pumpAndSettle();
      final critical = find.widgetWithText(Chip, 'Aciliyet: Kritik');
      expect(critical, findsOneWidget);
      expect(
        tester.widget<Chip>(critical).backgroundColor,
        AppStatusTone.critical.background,
      );
      expect(app.api.feedCalls.where((call) => call == path), hasLength(3));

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
      app.api.feeds[path] = status;
      final container = await app.start(tester, stored: true);
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      expect(status == 401 ? loginButton : find.text(message), findsOneWidget);
      expect(find.text('Tekrar Dene'), findsNothing);
      if (status == 401) {
        expect(await app.storage.read(key: accessTokenKey), isNull);
      }
    });
  }

  testWidgets('harita kaydedilmiş koordinatları salt okunur açar', (
    tester,
  ) async {
    const path = '/requests/24';
    app.api.feeds[path] = {
      ...requestDetailFixture(24),
      'status': 'DELIVERED',
      'delivery_status': 'DELIVERED',
    };
    final container = await app.start(tester, stored: true);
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
    expect(app.locations.reverseGeocodedPoint, isNull);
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
      app.api.feeds[path] = {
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
      final container = await app.start(tester, stored: true);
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
      app.api.feeds[path] = {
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
      final container = await app.start(tester, stored: true);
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
