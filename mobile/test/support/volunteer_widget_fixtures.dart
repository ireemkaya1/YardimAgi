import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_personal_task_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/volunteer_task_detail_screen.dart';
import 'fake_yardim_agi_api.dart';
import 'widget_test_harness.dart';

final volunteerDetail = find.byType(VolunteerTaskDetailScreen);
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

Map<String, dynamic> personalDelivery(String status) => {
  ...personalTaskFixture(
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

void personalFixture(FakeYardimAgiApi api, String status) {
  api.role = 'VOLUNTEER';
  api.feeds['/tasks/mine'] = status == 'DELIVERED' || status == 'CANCELLED'
      ? []
      : [personalDelivery(status)];
  api.feeds['/tasks/mine?active_only=false'] = [personalDelivery(status)];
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
    tester.widget<VolunteerPersonalTaskDetailScreen>(personalDetail).deliveryId,
    724,
  );
}

final pageClaimButton = find.descendant(
  of: volunteerDetail,
  matching: find.byType(FilledButton),
);
final dialogClaim = find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(FilledButton, 'Görevi Üstlen'),
);

Future<void> showClaimDialog(WidgetTester tester) async {
  await tester.tap(pageClaimButton);
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
}

final leaveAction = find.descendant(
  of: personalDetail,
  matching: find.widgetWithText(OutlinedButton, 'Görevi Bırak'),
);
