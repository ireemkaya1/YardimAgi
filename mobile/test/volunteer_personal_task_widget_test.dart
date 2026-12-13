import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/features/coordination/presentation/nearby_tasks_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/attendant_home_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_leave_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/volunteer_dashboard_cards.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/work_list_controls.dart';
import 'package:yardim_agi/routing/app_router.dart';
import 'support/fake_yardim_agi_api.dart';
import 'support/volunteer_widget_fixtures.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

  final leaveDialog = find.byType(AlertDialog);
  final leaveConfirm = find.descendant(
    of: leaveDialog,
    matching: find.widgetWithText(OutlinedButton, 'Görevi Bırak'),
  );
  final leaveReason = find.descendant(
    of: leaveDialog,
    matching: find.byType(TextFormField),
  );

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

  testWidgets(
    'kişisel görev detayı gerçek merkez, yardım listesi ve ayrı teslimat kimliği gösterir',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 1150);
      addTearDown(tester.view.reset);
      personalFixture(app.api, 'ASSIGNED');
      app.api.feeds['/centers'] = [
        {
          'id': 9,
          'name': 'Kuzey Dayanışma Merkezi',
          'address': 'Paket alım merkezi',
          'latitude': 36.21,
          'longitude': 36.17,
        },
      ];
      await app.start(tester, stored: true);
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
      expect(app.locations.locationCalls, 0);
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
      personalFixture(app.api, 'ASSIGNED');
      app.api.feeds['/centers'] = 500;
      final container = await app.start(tester, stored: true);
      await container.read(nearbyTasksProvider.notifier).setEnabled(true);
      app.locations.devicePoint = const LatLng(0, 0);
      await openMyDelivery(tester);
      expect(find.text('Kuzey Dayanışma Merkezi'), findsOneWidget);
      expect(
        find.text('Yardım merkezi konumu haritada gösterilemiyor.'),
        findsOneWidget,
      );
      expect(find.text('Merkeze uzaklığın'), findsNothing);
      expect(find.text('Merkez–Teslimat Mesafesi'), findsNothing);
      expect(leaveAction, findsOneWidget);
      app.api.feeds['/centers'] = [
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
      expect(app.locations.locationCalls, 1);
    },
  );

  for (final (centerLatitude, deliveryLatitude, mapNote) in [
    (null, 36.2, 'Yardım merkezi konumu haritada gösterilemiyor.'),
    (36.21, 91.0, 'Teslimat noktası haritada gösterilemiyor.'),
  ]) {
    testWidgets('kişisel görev eksik veya geçersiz konumla açılır ($mapNote)', (
      tester,
    ) async {
      personalFixture(app.api, 'ASSIGNED');
      app.api.feeds['/tasks/mine'] = [
        {...personalDelivery('ASSIGNED'), 'latitude': deliveryLatitude},
      ];
      app.api.feeds['/centers'] = [
        {
          'id': 9,
          'name': 'Kuzey Dayanışma Merkezi',
          'latitude': centerLatitude,
          'longitude': 36.17,
        },
      ];
      await app.start(tester, stored: true);
      await openMyDelivery(tester);
      expect(find.text(mapNote), findsOneWidget);
      expect(find.text('Merkez–Teslimat Mesafesi'), findsNothing);
      expect(leaveAction, findsOneWidget);
      expect(app.locations.locationCalls, 0);
    });
  }

  testWidgets('saha görevlisi kişisel görev rotasına erişemez', (tester) async {
    final container = await app.start(tester, stored: true);
    container.read(appRouterProvider).go('/tasks/mine/724');
    await tester.pumpAndSettle();
    expect(find.byType(AttendantHomeScreen), findsOneWidget);
    expect(personalDetail, findsNothing);
    expect(app.api.taskCalls, isEmpty);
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
        personalFixture(app.api, status);
        await app.start(tester, stored: true);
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
      personalFixture(app.api, 'ASSIGNED');
      final pending = Completer<Object>();
      app.api.onLeave = (_) => pending.future;
      final container = await app.start(tester, stored: true);
      await openMyDelivery(tester);
      await confirmLeave(tester, ' ab ');
      expect(
        find.text('Görevi bırakma nedeni en az 3 karakter olmalıdır.'),
        findsOneWidget,
      );
      expect(app.api.leaveRequests, isEmpty);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(app.api.leaveRequests, isEmpty);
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
      expect(app.api.leaveRequests, hasLength(1));
      expect(app.api.leaveRequests.single.$1, 724);
      expect(app.api.leaveRequests.single.$2, {'reason': 'Araç arızalandı'});
      final before = app.api.taskCalls.length;
      app.api.feeds['/tasks/mine'] = [];
      app.api.feeds['/tasks/available'] = [availableTaskFixture(24, 'HIGH')];
      app.api.feeds['/tasks/mine?active_only=false'] = [
        personalDelivery('CANCELLED'),
      ];
      pending.complete({'ok': true});
      await tester.pumpAndSettle();
      expect(find.text('Görev başarıyla bırakıldı.'), findsOneWidget);
      expect(tester.widget<WorkListTab>(personalTaskTab).selected, isTrue);
      expect(find.text('Görevlerim (0)'), findsOneWidget);
      expect(find.text('Uygun Görevler (1)'), findsOneWidget);
      expect(
        app.api.taskCalls.skip(before),
        containsAll(['/tasks/mine', '/tasks/available']),
      );
      await tapTab(tester, 'Ana Sayfa');
      expect(find.byType(VolunteerActiveTaskCard), findsNothing);
      expect(
        app.api.taskCalls.skip(before),
        contains('/tasks/mine?active_only=false'),
      );
    },
  );

  testWidgets(
    'bırakma reddedilince yola çıkan görevin güncel durumu gösterilir',
    (tester) async {
      personalFixture(app.api, 'PREPARING');
      app.api.onLeave = (_) {
        app.api.feeds['/tasks/mine'] = [personalDelivery('IN_TRANSIT')];
        return (403, 'raw server detail');
      };
      await app.start(tester, stored: true);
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
      personalFixture(app.api, 'PREPARING');
      app.api.onLeave = (options) {
        app.api.feeds['/tasks/mine'] = 500;
        return DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      };
      await app.start(tester, stored: true);
      await openMyDelivery(tester);
      await confirmLeave(tester, 'Ulaşım sorunu');
      expect(find.text(VolunteerLeaveIssue.timeout.message), findsWidgets);
      expect(leaveAction, findsNothing);
      app.api.feeds['/tasks/mine'] = [];
      app.api.feeds['/tasks/mine?active_only=false'] = [
        personalDelivery('CANCELLED'),
      ];
      await tester.tap(find.text('Görev durumunu tekrar kontrol et'));
      await tester.pumpAndSettle();
      expect(app.api.leaveRequests, hasLength(1));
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
    personalFixture(app.api, 'ASSIGNED');
    app.api.onLeave = (_) => (401, 'Geçersiz oturum');
    await app.start(tester, stored: true);
    await openMyDelivery(tester);
    await confirmLeave(tester, 'Ulaşım sorunu');
    expect(loginButton, findsOneWidget);
    expect(personalDetail, findsNothing);
    expect(find.text(VolunteerLeaveIssue.session.message), findsOneWidget);
  });

  testWidgets(
    'başkasının teslimat bağlantısı görev bilgisi veya bırakma eylemi açmaz',
    (tester) async {
      personalFixture(app.api, 'ASSIGNED');
      final container = await app.start(tester, stored: true);
      container.read(appRouterProvider).go('/tasks/mine/24');
      await tester.pumpAndSettle();
      expect(
        find.text('Bu teslimat görevleriniz arasında bulunamadı.'),
        findsOneWidget,
      );
      expect(find.text('#TA-24'), findsNothing);
      expect(leaveAction, findsNothing);
      expect(app.api.leaveRequests, isEmpty);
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
    personalFixture(app.api, 'ASSIGNED');
    await app.start(tester, stored: true);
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
}
