import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/features/coordination/data/delivery_address.dart';

void main() {
  test('elle girilen kapı numarası adres ve arama sorgusunda korunur', () {
    const ManualDeliveryAddress address = (
      street: 'Turan Sokak',
      neighborhood: 'Yıldırım',
      district: 'Turgutlu',
      province: 'Manisa',
      buildingNumber: 'Kapı No: 7A',
    );
    expect(
      address.label,
      'Turan Sokak, Kapı No: 7A, Yıldırım, Turgutlu, Manisa',
    );
    expect(address.searchQuery, '${address.label}, Türkiye');
  });

  test('isteğe bağlı alanlar boşsa adres parçaları düzgün birleştirilir', () {
    const ManualDeliveryAddress address = (
      street: 'Çamlı Mevki',
      neighborhood: '  ',
      district: null,
      province: 'Manisa',
      buildingNumber: null,
    );
    expect(address.label, 'Çamlı Mevki, Manisa');
    expect(address.searchQuery, 'Çamlı Mevki, Manisa, Türkiye');
  });

  test('aynı kapı numarası bir adres içinde iki kez yazılmaz', () {
    const ManualDeliveryAddress address = (
      street: 'Turan Sokak No: 7',
      neighborhood: null,
      district: 'Turgutlu',
      province: 'Manisa',
      buildingNumber: '7',
    );
    expect(address.label, 'Turan Sokak No: 7, Turgutlu, Manisa');
  });

  test('ters aramanın adres parçaları okunabilir biçimde birleştirilir', () {
    const address = ResolvedDeliveryAddress(
      street: 'Turan Sokak 47',
      thoroughfare: 'Turan Sokak',
      buildingNumber: '47',
      neighborhood: 'Yıldırım',
      locality: 'Turgutlu',
      district: 'Turgutlu',
      province: 'Manisa',
    );
    expect(address.label, 'Turan Sokak, No: 47, Yıldırım, Turgutlu, Manisa');
    expect(const ResolvedDeliveryAddress().label, isEmpty);
  });

  test('teslimat koordinatları sonlu ve geçerli aralıkta olmalıdır', () {
    expect(isDeliveryPoint(const LatLng(38.5, 27.7)), isTrue);
    expect(isDeliveryPoint(const LatLng(91, 27.7)), isFalse);
    expect(isDeliveryPoint(const LatLng(38.5, -181)), isFalse);
    expect(isDeliveryPoint(const LatLng(38.5, double.nan)), isFalse);
  });
}
