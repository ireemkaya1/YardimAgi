import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/core/theme/app_theme.dart';
import 'package:yardim_agi/features/auth/presentation/widgets/profile_content.dart';
import 'package:yardim_agi/features/coordination/presentation/request_list_filters.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/attendant_home_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_confirmation_scanner_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/request_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_home_screen.dart';
import 'package:yardim_agi/routing/app_router.dart';
import 'support/fake_yardim_agi_api.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

  testWidgets('görevli açık talepleri ve kendi taleplerini görüntüler', (
    tester,
  ) async {
    app.api.feeds['/requests/open'] = [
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
    final container = await app.start(tester, stored: true);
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
    expect(app.api.feedCalls, contains('/requests/mine'));
    container.read(appRouterProvider).go('/tasks');
    await tester.pumpAndSettle();
    expect(find.byType(AttendantHomeScreen), findsOneWidget);
    expect(
      app.api.feedCalls,
      everyElement(anyOf('/categories', startsWith('/requests/'))),
    );
  });

  testWidgets('gönüllü görevleri görür ve talep rotasına giremez', (
    tester,
  ) async {
    app.api.role = 'VOLUNTEER';
    app.api.feeds['/tasks/available'] = [
      {
        ...availableTaskFixture(17, 'CRITICAL'),
        'center_name': 'Alım Merkezi',
        'address': 'Teslimat Mahallesi',
        'contact_name': 'Gizli kişi',
        'contact_phone': 'Gizli telefon',
      },
    ];
    app.api.feeds['/tasks/mine'] = 500;
    final container = await app.start(tester, stored: true);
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
    app.api.feeds['/tasks/mine'] = [];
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
    expect(app.api.feedCalls, everyElement(startsWith('/tasks/')));
  });

  testWidgets('görevli gönüllü listesi bağlantısıyla görev verisi alamaz', (
    tester,
  ) async {
    final container = await app.start(tester, stored: true);
    container.read(appRouterProvider).go('/tasks?view=mine');
    await tester.pumpAndSettle();
    expect(find.byType(AttendantHomeScreen), findsOneWidget);
    expect(availableTaskTab, findsNothing);
    expect(personalTaskTab, findsNothing);
    expect(app.api.taskCalls, isEmpty);
  });

  testWidgets('yönetici web paneli ekranını görür ve çıkabilir', (
    tester,
  ) async {
    app.api.role = 'ADMIN';
    await app.start(tester, stored: true);
    expect(find.textContaining('web panelinden'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(app.api.feedCalls, isEmpty);
    await tester.tap(find.text('Çıkış Yap'));
    await tester.pumpAndSettle();
    expect(loginButton, findsOneWidget);
  });

  const water = {'code': 'WATER', 'name': 'Su', 'unit': 'litre'};

  for (final role in ['ATTENDANT', 'VOLUNTEER']) {
    testWidgets('$role ana sekmeleri güvenli alana uygun başlar', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);
      app.api.role = role;
      app.api.feeds['/categories'] = [water];
      await app.start(tester, stored: true);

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
      await app.start(tester, stored: true);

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
}
