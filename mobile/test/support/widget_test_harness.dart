import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/coordination/data/delivery_address.dart';
import 'package:yardim_agi/features/coordination/data/delivery_locations.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/request_list_filters.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/delivery_qr_camera.dart';
import 'package:yardim_agi/main.dart';
import 'fake_yardim_agi_api.dart';

const accessTokenKey = 'yardimagi.access_token';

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

Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(NavigationDestination, label));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

class WidgetTestHarness {
  WidgetTestHarness() {
    setUp(() {
      api = FakeYardimAgiApi(UniqueKey().toString());
      locations = FakeDeliveryLocations();
    });
  }

  late FakeYardimAgiApi api;
  late FakeDeliveryLocations locations;
  final storage = FlutterSecureStorage();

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
        stored ? {accessTokenKey: api.token} : {},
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
}

class FakeDeliveryLocations extends DeliveryLocations {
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
