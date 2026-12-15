import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/features/coordination/data/delivery_locations.dart';

class _Geocoding extends geo.GeocodingPlatform {
  final addresses = <String>[];
  final points = <LatLng>[];
  Future<List<geo.Location>> Function() forward = () async => [];
  Future<List<geo.Placemark>> Function() reverse = () async => [];

  @override
  Future<List<geo.Location>> locationFromAddress(String address) {
    addresses.add(address);
    return forward();
  }

  @override
  Future<List<geo.Placemark>> placemarkFromCoordinates(
    double latitude,
    double longitude,
  ) {
    points.add(LatLng(latitude, longitude));
    return reverse();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter.baseflow.com/geolocator');
  const point = LatLng(38.5, 27.7);
  const address = 'Turan Sokak, No: 7, Turgutlu, Manisa';
  final locations = DeliveryLocations();
  late _Geocoding geocoding;
  late List<String> calls;
  late Map<String, Object? Function()> handlers;

  setUp(() {
    calls = [];
    handlers = {
      'isLocationServiceEnabled': () => true,
      'checkPermission': () => 2, // whileInUse
      'getCurrentPosition': () => {
        'latitude': point.latitude,
        'longitude': point.longitude,
      },
    };
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      final handler = handlers[call.method];
      if (handler == null) throw StateError('Unexpected call: ${call.method}');
      return handler();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final previous = geo.GeocodingPlatform.instance;
    geo.GeocodingPlatform.instance = geocoding = _Geocoding();
    if (previous != null) {
      addTearDown(() => geo.GeocodingPlatform.instance = previous);
    }
  });

  test('konum servisi kapalıyken izin veya GPS istenmez', () async {
    handlers['isLocationServiceEnabled'] = () => false;
    await expectLater(
      locations.currentPoint(),
      throwsA(
        isA<LocationIssue>().having(
          (issue) => issue.kind,
          'kind',
          LocationIssueKind.servicesDisabled,
        ),
      ),
    );
    expect(calls, ['isLocationServiceEnabled']);
  });

  test('mevcut konum izniyle yeniden izin istemeden GPS okunur', () async {
    expect(await locations.currentPoint(), point);
    expect(calls, [
      'isLocationServiceEnabled',
      'checkPermission',
      'getCurrentPosition',
    ]);
  });

  test('verilen geçici izinle GPS okunur', () async {
    handlers['checkPermission'] = () => 0;
    handlers['requestPermission'] = () => 2;
    expect(await locations.currentPoint(), point);
    expect(calls, [
      'isLocationServiceEnabled',
      'checkPermission',
      'requestPermission',
      'getCurrentPosition',
    ]);
  });

  for (final (label, current, requested, kind) in [
    ('geçici ret', 0, 0, LocationIssueKind.denied),
    ('kalıcı ret', 1, null, LocationIssueKind.deniedForever),
    ('ilk istekten sonra kalıcı ret', 0, 1, LocationIssueKind.deniedForever),
  ]) {
    test('konum izninde $label GPS okutmaz', () async {
      handlers['checkPermission'] = () => current;
      if (requested != null) handlers['requestPermission'] = () => requested;
      await expectLater(
        locations.currentPoint(),
        throwsA(
          isA<LocationIssue>().having((issue) => issue.kind, 'kind', kind),
        ),
      );
      expect(calls, [
        'isLocationServiceEnabled',
        'checkPermission',
        if (requested != null) 'requestPermission',
      ]);
    });
  }

  testWidgets('GPS isteği 15 saniye sonra zaman aşımına uğrar', (tester) async {
    final pending = Completer<Object?>();
    handlers['getCurrentPosition'] = () => pending.future;
    final timedOut = expectLater(
      locations.currentPoint(),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump();
    expect(calls.last, 'getCurrentPosition');
    await tester.pump(const Duration(seconds: 15));
    await timedOut;
    pending.complete({
      'latitude': point.latitude,
      'longitude': point.longitude,
    });
    await tester.pump();
  });

  test(
    'GPS geçersiz enlem, boylam ve sonlu olmayan değerleri reddeder',
    () async {
      for (final invalid in [
        const LatLng(91, 27),
        const LatLng(38, -181),
        const LatLng(double.nan, double.infinity),
      ]) {
        handlers['getCurrentPosition'] = () => {
          'latitude': invalid.latitude,
          'longitude': invalid.longitude,
        };
        await expectLater(
          locations.currentPoint(),
          throwsA(isA<LocationIssue>()),
        );
      }
    },
  );

  test('sistem ayarları açılamadığında platform sonucu korunur', () async {
    handlers['openLocationSettings'] = () => false;
    handlers['openAppSettings'] = () => false;
    expect(await locations.openLocationSettings(), isFalse);
    expect(await locations.openAppSettings(), isFalse);
    expect(calls, ['openLocationSettings', 'openAppSettings']);
  });

  test('GPS platform hatası başarıya çevrilmez', () async {
    handlers['getCurrentPosition'] = () =>
        throw PlatformException(code: 'UNKNOWN_PLATFORM_ERROR');
    await expectLater(
      locations.currentPoint(),
      throwsA(isA<PlatformException>()),
    );
  });

  test(
    'adres araması doğru sorguyu gönderir ve yalnız benzersiz geçerli noktaları döndürür',
    () async {
      geocoding.forward = () async => [
        for (final result in [
          point,
          const LatLng(-91, 27),
          point,
          const LatLng(38, 181),
          const LatLng(39, 28),
        ])
          geo.Location(
            latitude: result.latitude,
            longitude: result.longitude,
            timestamp: DateTime.utc(2026),
          ),
      ];
      expect(await locations.lookup(address), [point, const LatLng(39, 28)]);
      expect(geocoding.addresses, [address]);
    },
  );

  test('adres ve ters adres aramasında boş sonuç korunur', () async {
    expect(await locations.lookup(address), isEmpty);
    expect(await locations.reverseLookup(point), isNull);
  });

  test(
    'ters adres araması koordinatı gönderir ve ilk sonucun gerçek alanlarını kullanır',
    () async {
      geocoding.reverse = () async => const [
        geo.Placemark(
          street: 'Turan Sokak No: 7',
          thoroughfare: 'Turan Sokak',
          subThoroughfare: '7',
          subLocality: 'Yıldırım',
          locality: 'Turgutlu',
          subAdministrativeArea: 'Turgutlu',
          administrativeArea: 'Manisa',
        ),
        geo.Placemark(thoroughfare: 'Diğer sokak'),
      ];
      final result = await locations.reverseLookup(point);
      expect(geocoding.points, [point]);
      expect(result?.buildingNumber, '7');
      expect(result?.label, 'Turan Sokak, No: 7, Yıldırım, Turgutlu, Manisa');
    },
  );

  test(
    'geçersiz koordinatlar ters geocoding platformuna gönderilmez',
    () async {
      expect(await locations.reverseLookup(const LatLng(91, 27)), isNull);
      expect(await locations.reverseLookup(const LatLng(38, 181)), isNull);
      expect(geocoding.points, isEmpty);
    },
  );

  testWidgets(
    'adres araması ve ters geocoding kendi zaman sınırlarını kullanır',
    (tester) async {
      final forward = Completer<List<geo.Location>>();
      final reverse = Completer<List<geo.Placemark>>();
      geocoding.forward = () => forward.future;
      geocoding.reverse = () => reverse.future;
      final forwardResult = expectLater(
        locations.lookup(address),
        throwsA(isA<TimeoutException>()),
      );
      final reverseResult = expectLater(
        locations.reverseLookup(point),
        completion(isNull),
      );
      await tester.pump(const Duration(seconds: 4));
      await reverseResult;
      await tester.pump(const Duration(seconds: 8));
      await forwardResult;
      forward.complete([]);
      reverse.complete([]);
      await tester.pump();
    },
  );

  test(
    'geocoding platform hatası aramada iletilir ve ters aramada adres boş kalır',
    () async {
      geocoding.forward = () async => throw PlatformException(code: 'IO_ERROR');
      geocoding.reverse = () async => throw PlatformException(code: 'IO_ERROR');
      await expectLater(
        locations.lookup(address),
        throwsA(isA<PlatformException>()),
      );
      expect(await locations.reverseLookup(point), isNull);
    },
  );
}
