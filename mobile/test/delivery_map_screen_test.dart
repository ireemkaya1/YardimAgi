import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_map_screen.dart';

class _IdleHttpClient extends Fake implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      Completer<HttpClientRequest>().future;

  @override
  void close({bool force = false}) {}
}

class _ImageInfo extends Fake implements ImageInfo {}

class _Tile extends Fake implements TileImage {
  _Tile(this.coordinates);

  @override
  final TileCoordinates coordinates;
  @override
  final ImageInfo imageInfo = _ImageInfo();
  @override
  bool get loadError => false;
}

_Tile _tileAt(LatLng pin, {int zoom = 16, int dx = 0}) {
  final offset = const Epsg3857().latLngToOffset(pin, zoom.toDouble());
  return _Tile(
    TileCoordinates(
      (offset.dx / 256).floor() + dx,
      (offset.dy / 256).floor(),
      zoom,
    ),
  );
}

void main() {
  const first = LatLng(38.49, 27.70);
  const second = LatLng(38.52, 27.73);
  final confirm = find.widgetWithText(FilledButton, 'Bu Noktayı Onayla');
  final retry = find.text('Harita yüklenemedi. Tekrar dene');

  void tileTest(String description, Future<void> Function(WidgetTester) test) =>
      testWidgets(
        description,
        (tester) => HttpOverrides.runZoned(
          () => test(tester),
          createHttpClient: (_) => _IdleHttpClient(),
        ),
      );

  Future<void> mount(WidgetTester tester) => tester.pumpWidget(
    const MaterialApp(home: DeliveryMapScreen(candidates: [first, second])),
  );

  TileLayer layer(WidgetTester tester) => tester.widget(find.byType(TileLayer));

  void success(WidgetTester tester, TileLayer source, _Tile tile) {
    source.tileBuilder!(
      tester.element(find.byType(TileLayer)),
      const SizedBox(),
      tile,
    );
  }

  void failure(TileLayer source, _Tile tile) {
    source.errorTileCallback!(tile, StateError('synthetic tile failure'), null);
  }

  bool canConfirm(WidgetTester tester) =>
      tester.widget<FilledButton>(confirm).onPressed != null;

  tileTest('seçili kare yüklendiyse komşu kare hatası onayı engellemez', (
    tester,
  ) async {
    await mount(tester);
    success(tester, layer(tester), _tileAt(first));
    await tester.pumpAndSettle();
    expect(canConfirm(tester), isTrue);
    failure(layer(tester), _tileAt(first, dx: 1));
    await tester.pumpAndSettle();
    expect(retry, findsOneWidget);
    expect(canConfirm(tester), isTrue);
  });

  tileTest(
    'pin karesi başarısızsa yeniden denemede geçerli kare gelene kadar onay kapalıdır',
    (tester) async {
      await mount(tester);
      final original = layer(tester);
      failure(original, _tileAt(first));
      await tester.pumpAndSettle();
      expect(canConfirm(tester), isFalse);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expect(canConfirm(tester), isFalse);
      failure(original, _tileAt(first));
      success(tester, original, _tileAt(first));
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expect(canConfirm(tester), isFalse);
      success(tester, layer(tester), _tileAt(first));
      await tester.pumpAndSettle();
      expect(canConfirm(tester), isTrue);
    },
  );

  tileTest(
    'eski koordinatın callback sonuçları yeni pinin durumunu değiştirmez',
    (tester) async {
      await mount(tester);
      final original = layer(tester);
      success(tester, original, _tileAt(first));
      await tester.tap(find.byTooltip('Sonraki adres sonucu'));
      await tester.pumpAndSettle();
      expect(canConfirm(tester), isFalse);
      failure(original, _tileAt(first));
      success(tester, original, _tileAt(first));
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expect(canConfirm(tester), isFalse);
      success(tester, layer(tester), _tileAt(second));
      await tester.pumpAndSettle();
      expect(canConfirm(tester), isTrue);
    },
  );

  tileTest('yakınlaştırma değişince yalnız güncel kare onay sağlar', (
    tester,
  ) async {
    await mount(tester);
    final initial = layer(tester);
    success(tester, initial, _tileAt(first));
    await tester.pumpAndSettle();
    expect(canConfirm(tester), isTrue);
    await tester.tap(find.byTooltip('Uzaklaştır'));
    await tester.pumpAndSettle();
    failure(initial, _tileAt(first));
    success(tester, layer(tester), _tileAt(first));
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(canConfirm(tester), isFalse);
    success(tester, layer(tester), _tileAt(first, zoom: 15));
    await tester.pumpAndSettle();
    expect(canConfirm(tester), isTrue);
    await tester.tap(find.byTooltip('Uzaklaştır'));
    await tester.pumpAndSettle();
    success(tester, layer(tester), _tileAt(first, zoom: 14));
    await tester.pumpAndSettle();
    expect(canConfirm(tester), isFalse);
  });

  tileTest(
    'üst zoom sınırında güncel kare gereklidir ve tekrar yakınlaştırma onayı sıfırlamaz',
    (tester) async {
      await mount(tester);
      final zoomIn = find.byTooltip('Yakınlaştır');
      for (var zoom = 16; zoom < 19; zoom++) {
        await tester.tap(zoomIn);
        await tester.pumpAndSettle();
      }
      final current = layer(tester);
      success(tester, current, _tileAt(first, zoom: 18));
      await tester.pumpAndSettle();
      expect(canConfirm(tester), isFalse);
      success(tester, current, _tileAt(first, zoom: 19));
      await tester.pumpAndSettle();
      expect(canConfirm(tester), isTrue);
      await tester.tap(zoomIn);
      await tester.pumpAndSettle();
      expect(layer(tester).key, current.key);
      expect(canConfirm(tester), isTrue);
    },
  );

  tileTest('yeni pinin karesi yüklenene kadar önceki başarı geçersizdir', (
    tester,
  ) async {
    await mount(tester);
    final original = layer(tester);
    success(tester, original, _tileAt(first));
    await tester.pumpAndSettle();
    expect(canConfirm(tester), isTrue);

    final map = find.byType(FlutterMap);
    await tester.tapAt(tester.getCenter(map) + const Offset(64, 36));
    // The map waits for a possible double tap before reporting a single tap.
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final pin = tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .single
        .point;
    expect(pin, isNot(first));
    expect(canConfirm(tester), isFalse);
    success(tester, original, _tileAt(first));
    await tester.pumpAndSettle();
    expect(canConfirm(tester), isFalse);
    success(tester, layer(tester), _tileAt(pin));
    await tester.pumpAndSettle();
    expect(canConfirm(tester), isTrue);
  });
}
