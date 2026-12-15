import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/request_list_filters.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_map_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/quantity_selector.dart';
import 'package:yardim_agi/features/coordination/presentation/work_providers.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

  const water = {'code': 'WATER', 'name': 'Su', 'unit': 'litre'};
  const blanket = {'code': 'BLANKET', 'name': 'Battaniye', 'unit': 'adet'};

  Future<void> field(WidgetTester tester, String label, String value) async {
    final labeled = find.byKey(ValueKey(label));
    final finder = labeled.evaluate().isEmpty
        ? find.widgetWithText(TextField, label)
        : labeled;
    await tester.ensureVisible(finder);
    await tester.enterText(finder, value);
    await tester.pumpAndSettle();
  }

  Future<void> pickCategories(WidgetTester tester, List<String> labels) async {
    await tapVisible(tester, 'İhtiyaç Ekle');
    await tester.pumpAndSettle();
    for (final label in labels) {
      await tapVisible(tester, label);
    }
    await tester.tap(find.textContaining('Seçimleri Uygula'));
    await tester.pumpAndSettle();
  }

  Future<void> nextStep(WidgetTester tester) async {
    await tapVisible(tester, 'Devam Et');
    await tester.pumpAndSettle();
  }

  Future<void> confirmDevice(WidgetTester tester) async {
    await tapVisible(tester, 'Bulunduğum Konumu Kullan');
    await tester.pumpAndSettle();
    expect(find.text('Cihaz konumu onaylansın mı?'), findsOneWidget);
    await tapVisible(tester, 'Konumu Onayla');
    await tester.pumpAndSettle();
  }

  Future<void> startLocation(WidgetTester tester) async {
    app.api.feeds['/categories'] = [water];
    await app.start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, ['Su']);
    await nextStep(tester);
    await tapVisible(tester, 'Adresi Gir');
    await tester.pumpAndSettle();
    await field(tester, 'İl', 'Eski İl');
    await field(tester, 'Mahalle / Köy', 'Eski Mahalle');
  }

  Future<void> submitRequest(WidgetTester tester) async {
    await tapVisible(tester, 'Talebi Oluştur');
    await tester.pumpAndSettle();
  }

  const firstPin = LatLng(38.5, 27.7);
  const correctedPin = LatLng(38.51, 27.71);

  Future<void> enterBuildingAddress(WidgetTester tester) async {
    await startLocation(tester);
    await field(tester, 'İl', 'Manisa');
    await field(tester, 'İlçe', 'Turgutlu');
    await field(tester, 'Mahalle / Köy', '');
    await field(tester, 'Cadde / Sokak / Mevki', 'Turan Sokak');
    await field(tester, 'Bina / Kapı No (isteğe bağlı)', '7');
    await field(tester, 'Ek adres tarifi (isteğe bağlı)', 'Okulun yanı');
    app.locations.lookupCandidates = [firstPin];
    app.locations.reverseThoroughfare = 'Turan Sokak';
  }

  Future<void> selectPin(
    WidgetTester tester,
    String action,
    LatLng selected,
  ) async {
    await tapVisible(tester, action);
    await tester.pumpAndSettle();
    final map = find.byType(DeliveryMapScreen);
    expect(map, findsOneWidget);
    // Return the explicitly chosen marker without depending on a live tile server.
    Navigator.of(tester.element(map)).pop(selected);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'elle girilen adres, düzeltilen harita noktasıyla değiştirilmeden gönderilir',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await enterBuildingAddress(tester);
      app.locations.reverseThoroughfare = 'Sakarya Sokak';
      app.locations.reverseNumber = '47';
      await tapVisible(tester, 'Adresi Ara');
      await tester.pumpAndSettle();
      final map = find.byType(DeliveryMapScreen);
      expect(tester.widget<DeliveryMapScreen>(map).candidates, [firstPin]);
      expect(
        find.textContaining('Adres sonucu yaklaşık olabilir'),
        findsOneWidget,
      );
      expect(
        app.locations.queriedAddress,
        'Turan Sokak, No: 7, Turgutlu, Manisa, Türkiye',
      );
      expect(app.api.submissions, isEmpty);

      Navigator.of(tester.element(map)).pop(correctedPin);
      await tester.pumpAndSettle();
      expect(app.locations.reverseGeocodedPoint, isNull);
      expect(find.text('Turan Sokak, No: 7, Turgutlu, Manisa'), findsOneWidget);
      expect(find.text('Adres uyuşmazlığı'), findsNothing);
      await tapVisible(tester, 'Ek adres bilgileri bu noktaya ait');
      await nextStep(tester);
      await field(tester, 'Açıklama (isteğe bağlı)', 'Yardım gerekli');
      await submitRequest(tester);
      expect(app.api.submissions.single, {
        'latitude': correctedPin.latitude,
        'longitude': correctedPin.longitude,
        'items': [
          {'category_code': 'WATER', 'quantity': 1},
        ],
        'people_number': 1,
        'urgency': 'MEDIUM',
        'address': 'Turan Sokak, No: 7, Turgutlu, Manisa',
        'description': 'Yardım gerekli\nEk adres tarifi: Okulun yanı',
        'contact_name': null,
        'contact_phone': null,
      });
      expect(find.text('Talep oluşturuldu. Talep no: 42'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('yaklaşık adres sonucu ve iptal edilen harita onay sayılmaz', (
    tester,
  ) async {
    await enterBuildingAddress(tester);
    await tapVisible(tester, 'Adresi Ara');
    await tester.pumpAndSettle();
    final map = find.byType(DeliveryMapScreen);
    expect(tester.widget<DeliveryMapScreen>(map).candidates, [firstPin]);
    Navigator.of(tester.element(map)).pop();
    await tester.pumpAndSettle();
    await nextStep(tester);
    expect(find.textContaining('teslimat noktasını onaylayın'), findsOneWidget);
    expect(find.text('Talebi Oluştur'), findsNothing);
    expect(app.api.submissions, isEmpty);
    final door = find.byKey(const ValueKey('Bina / Kapı No (isteğe bağlı)'));
    expect(tester.widget<TextFormField>(door).controller?.text, '7');
  });

  for (final lookupFails in [false, true]) {
    testWidgets(
      'adres araması sonuç vermezse haritadan seçim taslağı korur (hata: $lookupFails)',
      (tester) async {
        await enterBuildingAddress(tester);
        app.locations.lookupCandidates = [];
        app.locations.lookupFails = lookupFails;
        app.locations.reverseFails = true;
        await tapVisible(tester, 'Adresi Ara');
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Girdiğiniz adres saklandı'),
          findsOneWidget,
        );
        expect(find.byType(DeliveryMapScreen), findsNothing);
        await nextStep(tester);
        expect(find.text('Talebi Oluştur'), findsNothing);
        await selectPin(tester, 'Haritadan Seç', correctedPin);
        expect(
          find.text('Turan Sokak, No: 7, Turgutlu, Manisa'),
          findsOneWidget,
        );
        expect(app.locations.reverseGeocodedPoint, isNull);
        await nextStep(tester);
        await submitRequest(tester);
        expect(
          app.api.submissions.single,
          containsPair('latitude', correctedPin.latitude),
        );
        expect(
          app.api.submissions.single,
          containsPair('longitude', correctedPin.longitude),
        );
        expect(
          app.api.submissions.single,
          containsPair('address', 'Turan Sokak, No: 7, Turgutlu, Manisa'),
        );
      },
    );
  }

  testWidgets('adres düzenlenince eski teslimat onayı kullanılamaz', (
    tester,
  ) async {
    await enterBuildingAddress(tester);
    await selectPin(tester, 'Adresi Ara', firstPin);
    await nextStep(tester);
    await field(tester, 'Kişi Sayısı', '4');
    await tapVisible(tester, 'Geri');
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Adresi Düzenle ve Yeniden Doğrula');
    await tester.pumpAndSettle();
    final door = find.byKey(const ValueKey('Bina / Kapı No (isteğe bağlı)'));
    expect(tester.widget<TextFormField>(door).controller?.text, '7');
    expect(find.text('Okulun yanı'), findsOneWidget);
    await field(tester, 'Bina / Kapı No (isteğe bağlı)', '8');
    await nextStep(tester);
    expect(find.textContaining('teslimat noktasını onaylayın'), findsOneWidget);
    expect(find.text('Talebi Oluştur'), findsNothing);
    expect(app.api.submissions, isEmpty);

    await selectPin(tester, 'Adresi Ara', correctedPin);
    await nextStep(tester);
    await submitRequest(tester);
    expect(app.api.submissions.single, containsPair('people_number', 4));
    expect(
      app.api.submissions.single,
      containsPair('latitude', correctedPin.latitude),
    );
    expect(
      app.api.submissions.single,
      containsPair('longitude', correctedPin.longitude),
    );
    expect(
      app.api.submissions.single,
      containsPair('address', 'Turan Sokak, No: 8, Turgutlu, Manisa'),
    );
  });

  testWidgets(
    'başka nokta seçimi eski onayı temizler ve tarifi yeni noktaya bağlar',
    (tester) async {
      await enterBuildingAddress(tester);
      await selectPin(tester, 'Adresi Ara', firstPin);
      await tapVisible(tester, 'Konumu Değiştir');
      await tester.pumpAndSettle();
      await nextStep(tester);
      expect(find.text('Talebi Oluştur'), findsNothing);

      app.locations.reverseFails = true;
      await selectPin(tester, 'Haritadan Seç', correctedPin);
      expect(app.locations.reverseGeocodedPoint, correctedPin);
      expect(
        find.textContaining('Bu noktanın adresi bulunamadı'),
        findsOneWidget,
      );
      await nextStep(tester);
      expect(find.text('Talebi Oluştur'), findsNothing);
      expect(app.api.submissions, isEmpty);

      const directions = 'Sağlık çadırının girişi';
      await field(tester, 'Onaylanan Noktanın Adresi veya Tarifi', directions);
      await nextStep(tester);
      await submitRequest(tester);
      expect(
        app.api.submissions.single,
        containsPair('latitude', correctedPin.latitude),
      );
      expect(
        app.api.submissions.single,
        containsPair('longitude', correctedPin.longitude),
      );
      expect(app.api.submissions.single, containsPair('address', directions));
    },
  );

  testWidgets('haritadan dönen nokta önceki adresi geçersiz kılar', (
    tester,
  ) async {
    await startLocation(tester);
    await field(tester, 'Ek adres tarifi (isteğe bağlı)', 'Okulun yanı');
    app.locations.reverseAddress = 'Haritada seçilen mahalle';
    const mapPoint = LatLng(37.04, 35.32);
    await tapVisible(tester, 'Haritadan Seç');
    await tester.pumpAndSettle();
    final map = find.byType(DeliveryMapScreen);
    expect(
      find.descendant(of: map, matching: find.byType(AppBar)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: map, matching: find.byType(BackButton)),
      findsOneWidget,
    );
    // Exercise the map route's confirmed result without a live tile server.
    Navigator.of(tester.element(map)).pop(mapPoint);
    await tester.pumpAndSettle();
    expect(app.locations.reverseGeocodedPoint, mapPoint);
    expect(find.text(app.locations.reverseAddress), findsOneWidget);
    expect(find.text('Eski Mahalle'), findsNothing);
    await tapVisible(tester, 'Ek adres bilgileri bu noktaya ait');
    await nextStep(tester);
    await submitRequest(tester);
    expect(
      app.api.submissions.single,
      containsPair('latitude', mapPoint.latitude),
    );
    expect(
      app.api.submissions.single,
      containsPair('longitude', mapPoint.longitude),
    );
    expect(
      app.api.submissions.single,
      containsPair('address', app.locations.reverseAddress),
    );
    expect(
      app.api.submissions.single,
      containsPair('description', 'Ek adres tarifi: Okulun yanı'),
    );
  });

  testWidgets(
    'cihazdan onaylanan nokta eski adresi ve ek bilgileri devralmaz',
    (tester) async {
      await startLocation(tester);
      await field(tester, 'Ek adres tarifi (isteğe bağlı)', 'Önceki tarif');
      app.locations.reverseAddress = 'Cihaz konumunun adresi';
      await confirmDevice(tester);
      expect(app.locations.reverseGeocodedPoint, app.locations.devicePoint);
      expect(find.text(app.locations.reverseAddress), findsOneWidget);
      await nextStep(tester);
      await submitRequest(tester);
      expect(
        app.api.submissions.single,
        containsPair('latitude', app.locations.devicePoint.latitude),
      );
      expect(
        app.api.submissions.single,
        containsPair('longitude', app.locations.devicePoint.longitude),
      );
      expect(
        app.api.submissions.single,
        containsPair('address', app.locations.reverseAddress),
      );
      expect(app.api.submissions.single, containsPair('description', null));
    },
  );

  testWidgets('adresi düzenlemek yeniden konum onayı gerektirir', (
    tester,
  ) async {
    await startLocation(tester);
    await confirmDevice(tester);
    await nextStep(tester);
    await field(tester, 'Kişi Sayısı', '4');
    await tapVisible(tester, 'Geri');
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Adresi Düzenle ve Yeniden Doğrula');
    await tester.pumpAndSettle();
    expect(find.text('Eski Mahalle'), findsOneWidget);
    await field(tester, 'Mahalle / Köy', 'Yeni Mahalle');
    await nextStep(tester);
    expect(find.textContaining('teslimat noktasını onaylayın'), findsOneWidget);
    expect(find.text('Talebi Oluştur'), findsNothing);
    expect(app.api.submissions, isEmpty);
    app.locations.devicePoint = const LatLng(38.02, 36.01);
    app.locations.reverseAddress = 'Yeni Mahalle, doğrulanan adres';
    await confirmDevice(tester);
    await nextStep(tester);
    await submitRequest(tester);
    expect(app.api.submissions.single, containsPair('people_number', 4));
    expect(
      app.api.submissions.single,
      containsPair('latitude', app.locations.devicePoint.latitude),
    );
    expect(
      app.api.submissions.single,
      containsPair('longitude', app.locations.devicePoint.longitude),
    );
    expect(
      app.api.submissions.single,
      containsPair('address', app.locations.reverseAddress),
    );
  });

  testWidgets('adres çözümlenemezse onaylanan noktaya ait yeni tarif gerekir', (
    tester,
  ) async {
    await startLocation(tester);
    app.locations.reverseFails = true;
    await confirmDevice(tester);
    expect(find.text('Teslimat noktası onaylandı'), findsOneWidget);
    expect(find.text('Eski Mahalle'), findsNothing);
    expect(
      find.textContaining('Bu noktanın adresi bulunamadı'),
      findsOneWidget,
    );
    await nextStep(tester);
    expect(
      find.text('Bu noktaya ait adresi veya teslimat tarifini girin.'),
      findsOneWidget,
    );
    expect(app.api.submissions, isEmpty);
    const directions = 'Köy meydanındaki sağlık çadırı';
    await field(tester, 'Onaylanan Noktanın Adresi veya Tarifi', directions);
    await nextStep(tester);
    await submitRequest(tester);
    expect(
      app.api.submissions.single,
      containsPair('latitude', app.locations.devicePoint.latitude),
    );
    expect(
      app.api.submissions.single,
      containsPair('longitude', app.locations.devicePoint.longitude),
    );
    expect(app.api.submissions.single, containsPair('address', directions));
  });

  testWidgets('yardım kalemleri panelden seçilir ve formda kaldırılabilir', (
    tester,
  ) async {
    app.api.feeds['/categories'] = [water, water, blanket];
    await app.start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    expect(find.byType(CheckboxListTile), findsNothing);
    await pickCategories(tester, ['Su', 'Battaniye']);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.byKey(const ValueKey('Battaniye Miktarı')), findsOneWidget);
    await field(tester, 'Su Miktarı', '12');
    final waterField = find.byKey(const ValueKey('Su Miktarı'));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('WATER')),
        matching: find.text('litre'),
      ),
      findsOneWidget,
    );
    final remove = find.byTooltip('Battaniye kalemini kaldır');
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Battaniye Miktarı')), findsNothing);
    await pickCategories(tester, []);
    expect(tester.widget<TextField>(waterField).controller?.text, '12');
  });

  testWidgets('miktar okları ve elle giriş aynı değeri günceller', (
    tester,
  ) async {
    app.api.feeds['/categories'] = [water];
    await app.start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, ['Su']);

    final quantity = find.byKey(const ValueKey('Su Miktarı'));
    final increase = find.byTooltip('Su miktarını artır');
    final decrease = find.byTooltip('Su miktarını azalt');
    String value() => tester.widget<TextField>(quantity).controller!.text;
    IconButton decreaseButton() => tester.widget(
      find.ancestor(of: decrease, matching: find.byType(IconButton)).first,
    );

    expect(value(), '1');
    expect(decreaseButton().onPressed, isNull);
    expect(tester.getSize(find.byType(QuantitySelector)), const Size(100, 64));
    expect(tester.getSize(increase), const Size(44, 32));
    expect(tester.getSize(decrease), const Size(44, 32));
    expect(
      tester.getRect(increase).bottom,
      lessThanOrEqualTo(tester.getRect(decrease).top),
    );
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(value(), '2');
    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(value(), '1');
    expect(decreaseButton().onPressed, isNull);

    expect(
      tester.widget<TextField>(quantity).keyboardType,
      TextInputType.number,
    );
    await field(tester, 'Su Miktarı', '125000');
    expect(value(), '125000');
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(value(), '125001');

    await nextStep(tester);
    expect(find.text('Yardım nereye ulaştırılacak?'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tapVisible(tester, 'Geri');
    await tester.pumpAndSettle();
    expect(value(), '125001');
    await tester.ensureVisible(decrease);
    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(value(), '125000');
  });

  testWidgets('dar ekranda büyük yazı ile miktar ve kaldırma alt satıra iner', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const name = 'Uzun süre dayanabilen hazır yemek paketi';
    app.api.feeds['/categories'] = [
      {'code': 'MEAL', 'name': name, 'unit': 'paket'},
    ];
    await app.start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, [name]);

    final itemName = find.text(name);
    final quantity = find.byKey(const ValueKey('$name Miktarı'));
    final remove = find.byTooltip('$name kalemini kaldır');
    expect(tester.widget<Text>(itemName).maxLines, isNull);
    expect(
      tester.getTopLeft(quantity).dy,
      greaterThan(tester.getBottomLeft(itemName).dy),
    );
    expect(
      tester.getRect(remove).center.dy,
      lessThanOrEqualTo(tester.getBottomLeft(quantity).dy),
    );
    expect(
      tester.getSize(find.byTooltip('$name miktarını artır')),
      const Size(48, 48),
    );
    expect(
      tester.getSize(find.byTooltip('$name miktarını azalt')),
      const Size(48, 48),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('kişi sayısı oklarla düzenlenir ve talebe doğru yazılır', (
    tester,
  ) async {
    app.api.feeds['/categories'] = [water];
    await app.start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, ['Su']);
    await nextStep(tester);
    await confirmDevice(tester);
    await nextStep(tester);

    final fieldFinder = find.byKey(const ValueKey('Kişi Sayısı'));
    final increase = find.byTooltip('Kişi sayısını artır');
    final decrease = find.byTooltip('Kişi sayısını azalt');
    String count() => tester.widget<TextField>(fieldFinder).controller!.text;

    expect(count(), '1');
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(count(), '2');
    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(count(), '1');
    await field(tester, 'Kişi Sayısı', '5');
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(count(), '6');

    await tapVisible(tester, 'Geri');
    await tester.pumpAndSettle();
    await nextStep(tester);
    expect(count(), '6');
    await submitRequest(tester);
    expect(app.api.submissions.single, containsPair('people_number', 6));
  });

  for (final width in [320.0, 360.0, 412.0]) {
    for (final scale in [1.0, 1.4]) {
      testWidgets(
        'Yeni Talep üç adımı ${width.toInt()} dp ve $scale yazı ölçeğinde sığar',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 700);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          const itemName = 'Bebek bakım paketi';
          app.api.feeds['/categories'] = [
            {'code': 'BABY', 'name': itemName, 'unit': 'paket'},
          ];
          await app.start(tester, stored: true);
          await tapTab(tester, 'Yeni Talep');
          await pickCategories(tester, [itemName]);

          final selector = find.byType(QuantitySelector);
          final selectorSize = scale == 1.0
              ? const Size(100, 64)
              : const Size(136, 96);
          expect(tester.getSize(selector), selectorSize);
          expect(tester.widget<Text>(find.text(itemName)).maxLines, isNull);
          expect(find.byType(AppBar), findsNothing);
          final action = find.widgetWithText(FilledButton, 'Devam Et');
          expect(tester.getSize(action).width, width - 40);
          expect(tester.getSize(action).height, greaterThanOrEqualTo(52));
          expect(tester.takeException(), isNull);

          await nextStep(tester);
          expect(find.text('Teslimat noktasını belirleyin.'), findsOneWidget);
          for (final label in [
            'Adresi Gir',
            'Haritadan Seç',
            'Bulunduğum Konumu Kullan',
          ]) {
            expect(
              tester.getSize(find.widgetWithText(ListTile, label)).height,
              greaterThanOrEqualTo(72),
            );
          }
          final back = find.widgetWithText(OutlinedButton, 'Geri');
          expect(tester.getSize(back), tester.getSize(action));
          expect(tester.takeException(), isNull);
          await confirmDevice(tester);
          await nextStep(tester);

          expect(
            find.text('Yardımın önceliğini ve kapsamını belirtin.'),
            findsOneWidget,
          );
          expect(tester.getSize(selector), selectorSize);
          final submit = find.widgetWithText(FilledButton, 'Talebi Oluştur');
          expect(tester.getSize(back), tester.getSize(submit));
          tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          await tester.pumpAndSettle();
          await field(tester, 'Afetzede Telefonu (isteğe bağlı)', '5551234567');
          expect(submit.hitTestable(), findsOneWidget);
          expect(tester.getSize(back), tester.getSize(submit));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Android formu kayarken esnemez ve alt gezinme sabit kalır', (
    tester,
  ) async {
    expect(defaultTargetPlatform, TargetPlatform.android);
    app.api.feeds['/categories'] = [water, blanket];
    await app.start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');

    final scroll = find.byType(SingleChildScrollView);
    final heading = find.text('Hangi yardımlara ihtiyaç var?');
    expect(find.byType(AppBar), findsNothing);
    final viewport = tester.getRect(scroll);
    final navBar = tester.getRect(find.byType(NavigationBar));
    final startHeading = tester.getRect(heading);
    final submit = find.widgetWithText(FilledButton, 'Devam Et');
    final actionBounds = tester.getRect(submit);
    expect(submit.hitTestable(), findsOneWidget);
    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 90));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    expect(tester.getRect(heading), startHeading);
    await gesture.moveBy(const Offset(0, -180));
    await gesture.up();
    await tester.pumpAndSettle();

    await tester.drag(scroll, const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(submit.hitTestable(), findsOneWidget);
    expect(navBar.top - tester.getRect(submit).bottom, greaterThanOrEqualTo(8));
    expect(tester.getRect(submit), actionBounds);
    expect(tester.getRect(scroll), viewport);
    expect(tester.getRect(find.byType(NavigationBar)), navBar);
  });

  testWidgets('hızlı kaydırma parmak kalktıktan sonra ivmeyle devam eder', (
    tester,
  ) async {
    expect(defaultTargetPlatform, TargetPlatform.android);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    app.api.feeds['/categories'] = [water, blanket];
    await app.start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    await pickCategories(tester, ['Su']);
    await nextStep(tester);
    await tapVisible(tester, 'Adresi Gir');
    await tester.pumpAndSettle();

    final form = find.byType(SingleChildScrollView);
    final scrollable = find
        .descendant(of: form, matching: find.byType(Scrollable))
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    final formBounds = tester.getRect(form);
    expect(find.byType(AppBar), findsNothing);
    final navBarBounds = tester.getRect(find.byType(NavigationBar));
    final beforeGesture = position.pixels;

    await tester.flingFrom(
      formBounds.topLeft + const Offset(8, 120),
      const Offset(0, -100),
      2200,
    );
    final atRelease = position.pixels;
    final dragDelta = atRelease - beforeGesture;
    expect(dragDelta, greaterThan(0));
    expect(dragDelta, lessThanOrEqualTo(100));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(position.pixels - atRelease, greaterThan(60));
    await tester.pumpAndSettle();
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    expect(tester.getRect(form), formBounds);
    expect(tester.getRect(find.byType(NavigationBar)), navBarBounds);
  });

  testWidgets(
    'dar ekranda klavye açıkken form bilgileri ve gönderim düğmesi erişilebilir',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      app.api.feeds['/categories'] = [water];
      await app.start(tester, stored: true);
      await tapTab(tester, 'Yeni Talep');
      await pickCategories(tester, ['Su']);
      await field(tester, 'Su Miktarı', '12');
      await nextStep(tester);
      await confirmDevice(tester);
      await nextStep(tester);
      await field(tester, 'Afetzede Telefonu (isteğe bağlı)', '5551234567');
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);

      final submit = find.widgetWithText(FilledButton, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(submit.hitTestable(), findsOneWidget);
      expect(tester.getRect(submit).bottom, lessThan(400));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, 80),
      );
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text('5551234567'), findsOneWidget);

      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      await tapVisible(tester, 'Geri');
      await tester.pumpAndSettle();
      await tapVisible(tester, 'Geri');
      await tester.pumpAndSettle();
      expect(find.text('12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('kategori, miktar ve konum onayı devam etmeden doğrulanır', (
    tester,
  ) async {
    app.api.feeds['/categories'] = [water, water, blanket];
    await app.start(tester, stored: true);
    await tapTab(tester, 'Yeni Talep');
    expect(find.text('Su'), findsNothing);
    await nextStep(tester);
    expect(find.text('En az bir ihtiyaç kalemi ekleyin.'), findsOneWidget);
    await pickCategories(tester, ['Su']);
    await field(tester, 'Su Miktarı', '0');
    await nextStep(tester);
    expect(find.text('En az 1 tam sayı girin.'), findsOneWidget);
    await field(tester, 'Su Miktarı', '4');
    await nextStep(tester);
    expect(find.text('Yardım nereye ulaştırılacak?'), findsOneWidget);
    await nextStep(tester);
    expect(find.textContaining('teslimat noktasını onaylayın'), findsOneWidget);
    await tapVisible(tester, 'Adresi Gir');
    await tester.pumpAndSettle();
    await field(tester, 'İl', 'Hatay');
    await field(tester, 'Mahalle / Köy', 'Örnek Köy');
    await tapVisible(tester, 'Adresi Ara');
    await tester.pumpAndSettle();
    expect(app.locations.queriedAddress, 'Örnek Köy, Hatay, Türkiye');
    expect(find.textContaining('Adres bulunamadı'), findsOneWidget);
    expect(find.text('Örnek Köy'), findsOneWidget);
    expect(find.text('Haritadan Seç'), findsOneWidget);
    expect(find.text('Enlem'), findsNothing);
    expect(find.text('Boylam'), findsNothing);
    await tapVisible(tester, 'Bulunduğum Konumu Kullan');
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Vazgeç');
    await tester.pumpAndSettle();
    expect(find.text('Teslimat noktası onaylandı'), findsNothing);
    expect(app.api.submissions, isEmpty);
  });

  testWidgets(
    'merkezsiz görevli gönderir, hata formu korur ve başarı listeleri yeniler',
    (tester) async {
      app.api.centerless = true;
      app.api.feeds['/categories'] = [water, water, blanket];
      app.api.creationResponse = 500;
      final container = await app.start(tester, stored: true);
      final open = container.listen(
        workFeedProvider(WorkFeed.openRequests),
        (_, _) {},
      );
      final mine = container.listen(
        workFeedProvider(WorkFeed.myRequests),
        (_, _) {},
      );
      addTearDown(open.close);
      addTearDown(mine.close);
      await tapTab(tester, 'Yeni Talep');
      await pickCategories(tester, ['Su', 'Battaniye']);
      await field(tester, 'Su Miktarı', '10');
      await field(tester, 'Battaniye Miktarı', '4');
      await nextStep(tester);
      expect(find.text('Yardım nereye ulaştırılacak?'), findsOneWidget);
      await confirmDevice(tester);
      expect(find.text('Teslimat noktası onaylandı'), findsOneWidget);
      await nextStep(tester);
      expect(find.text('Talep detayları'), findsOneWidget);
      await field(tester, 'Kişi Sayısı', '0');
      await tapVisible(tester, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(find.text('En az 1 tam sayı girin.'), findsOneWidget);
      expect(app.api.submissions, isEmpty);
      await field(tester, 'Kişi Sayısı', '3');
      await field(tester, 'Açıklama (isteğe bağlı)', 'Yardım gerekli');
      await field(tester, 'Afetzede Adı Soyadı (isteğe bağlı)', 'Örnek kişi');
      await tapVisible(tester, 'Geri');
      await tester.pumpAndSettle();
      expect(find.text('Teslimat noktası onaylandı'), findsOneWidget);
      await nextStep(tester);
      expect(find.text('Yardım gerekli'), findsOneWidget);
      await tapVisible(tester, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(find.textContaining('Talep sonucu doğrulanamadı'), findsOneWidget);
      expect(app.api.submissions, hasLength(1));
      final pending = Completer<Object>();
      app.api.creationResponse = pending.future;
      final baseline = app.api.feedCalls.length;
      final submit = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Talebi Oluştur'),
          )
          .onPressed!;
      submit();
      submit();
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FilledButton, 'Gönderiliyor…'),
        findsOneWidget,
      );
      expect(app.api.submissions, hasLength(2));
      expect(app.api.submissions.last, {
        'latitude': 36.2025,
        'longitude': 36.1606,
        'items': [
          {'category_code': 'WATER', 'quantity': 10},
          {'category_code': 'BLANKET', 'quantity': 4},
        ],
        'people_number': 3,
        'urgency': 'MEDIUM',
        'address': 'Teslimat noktası',
        'description': 'Yardım gerekli',
        'contact_name': 'Örnek kişi',
        'contact_phone': null,
      });
      app.api.feeds['/requests/open'] = [
        {
          'id': 42,
          'urgency': 'MEDIUM',
          'status': 'OPEN',
          'address': 'Teslimat noktası',
        },
      ];
      app.api.feeds['/requests/mine'] = app.api.feeds['/requests/open']!;
      pending.complete({'request_id': 42});
      await tester.pumpAndSettle();
      expect(find.text('Talep oluşturuldu. Talep no: 42'), findsOneWidget);
      expect(myRequestsTab, findsOneWidget);
      expect(find.text('#TA-42'), findsOneWidget);
      expect(
        app.api.feedCalls.skip(baseline),
        containsAll(['/requests/open', '/requests/mine']),
      );
      await tapTab(tester, 'Ana Sayfa');
      expect(
        find.descendant(
          of: summaryCard(RequestListShortcut.personal),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(find.text('#TA-42'), findsOneWidget);
    },
  );

  for (final (label, personalFeed) in <(String, Object)>[
    (
      'kayıt oluşmuş olabilir',
      [
        {
          'id': 83,
          'address': 'Teslimat noktası',
          'status': 'OPEN',
          'urgency': 'MEDIUM',
        },
      ],
    ),
    ('listede kayıt yok', []),
    ('liste yenilemesi başarısız', 503),
  ]) {
    testWidgets(
      'talep zaman aşımında $label ve yeniden gönderim açık onay ister',
      (tester) async {
        app.api.feeds['/categories'] = [water];
        final pending = Completer<Object>();
        app.api.creationResponse = pending.future;
        await app.start(tester, stored: true);
        await tapTab(tester, 'Yeni Talep');
        await pickCategories(tester, ['Su']);
        await nextStep(tester);
        await confirmDevice(tester);
        await nextStep(tester);
        await field(tester, 'Açıklama (isteğe bağlı)', 'Korunan taslak');
        final before = app.api.feedCalls.length;
        await tapVisible(tester, 'Talebi Oluştur');
        await tester.pumpAndSettle();
        expect(app.api.submissions, hasLength(1));
        app.api.feeds['/requests/mine'] = personalFeed;
        pending.completeError(
          DioException(
            requestOptions: RequestOptions(path: '/requests'),
            type: DioExceptionType.receiveTimeout,
          ),
        );
        await tester.pumpAndSettle();
        expect(app.api.feedCalls.skip(before), ['/requests/mine']);
        expect(
          find.textContaining('Talep sonucu doğrulanamadı'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            personalFeed == 503 ? 'listesi yenilenemedi' : 'listesi yenilendi',
          ),
          findsOneWidget,
        );
        expect(find.text('Korunan taslak'), findsOneWidget);
        expect(find.textContaining('Talep oluşturuldu.'), findsNothing);
        expect(app.api.submissions, hasLength(1));

        await tapVisible(tester, 'Talebi Oluştur');
        await tester.pumpAndSettle();
        expect(find.text('Talep yeniden gönderilsin mi?'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Vazgeç'));
        await tester.pumpAndSettle();
        expect(app.api.submissions, hasLength(1));
        expect(find.text('Korunan taslak'), findsOneWidget);

        if (label == 'listede kayıt yok') {
          app.api.creationResponse = {'request_id': 84};
          await tapVisible(tester, 'Talebi Oluştur');
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(FilledButton, 'Yeniden Gönder'));
          await tester.pumpAndSettle();
          expect(app.api.submissions, hasLength(2));
          expect(app.api.submissions.last, app.api.submissions.first);
          expect(find.text('Talep oluşturuldu. Talep no: 84'), findsOneWidget);
        }
      },
    );
  }

  testWidgets(
    'talep POST yanıtında geçersiz kimlik başarı sayılmaz ve ikinci POST açılmaz',
    (tester) async {
      app.api.feeds['/categories'] = [water];
      app.api.creationResponse = {'request_id': 0};
      await app.start(tester, stored: true);
      await tapTab(tester, 'Yeni Talep');
      await pickCategories(tester, ['Su']);
      await nextStep(tester);
      await confirmDevice(tester);
      await nextStep(tester);
      final reads = app.api.feedCalls.length;
      await tapVisible(tester, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(app.api.feedCalls.skip(reads), ['/requests/mine']);
      expect(find.textContaining('Talep sonucu doğrulanamadı'), findsOneWidget);
      expect(find.textContaining('Talep oluşturuldu.'), findsNothing);
      expect(app.api.submissions, hasLength(1));
      await tapVisible(tester, 'Talebi Oluştur');
      await tester.pumpAndSettle();
      expect(find.text('Talep yeniden gönderilsin mi?'), findsOneWidget);
      expect(app.api.submissions, hasLength(1));
      await tester.tap(find.widgetWithText(TextButton, 'Vazgeç'));
      await tester.pumpAndSettle();
    },
  );
}
