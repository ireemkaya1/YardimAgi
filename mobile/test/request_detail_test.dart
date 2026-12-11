import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/coordination/data/request_creation.dart';
import 'package:yardim_agi/features/coordination/data/request_detail.dart';
import 'package:yardim_agi/features/coordination/data/volunteer_task.dart';
import 'package:yardim_agi/features/coordination/data/work_item.dart';

void main() {
  test('talep detayının backend alanları ayrıştırılır', () {
    final detail = RequestDetail.fromJson({
      'id': 24,
      'status': 'IN_TRANSIT',
      'urgency': 'HIGH',
      'people_number': 3,
      'items': [
        {
          'category_id': 1,
          'code': 'WATER',
          'name': 'Su',
          'unit': 'şişe',
          'quantity': 12,
        },
      ],
      'address': 'Yıldırım Mahallesi\nTuran Sokak No: 7',
      'latitude': 38.5,
      'longitude': 27,
      'description': 'Okulun karşısı',
      'contact_name': 'Örnek Kişi',
      'contact_phone': '05000000000',
      'created_by_name': 'Örnek Görevli',
      'created_at': '2026-02-05T08:15:00Z',
      'matched_center_name': 'Yardım Merkezi',
      'matched_distance_km': 1.25,
      'volunteer_name': 'Örnek Gönüllü',
      'delivery_id': 70,
      'delivery_status': 'IN_TRANSIT',
      'cancel_reason': 'İptal nedeni',
    });
    expect(detail.id, 24);
    expect(detail.status, RequestStatus.inTransit);
    expect(detail.urgency, RequestUrgency.high);
    expect(detail.peopleNumber, 3);
    expect(detail.items.single.code, 'WATER');
    expect(detail.items.single.name, 'Su');
    expect(detail.items.single.unit, 'şişe');
    expect(detail.items.single.quantity, 12);
    expect(detail.address, 'Yıldırım Mahallesi\nTuran Sokak No: 7');
    expect(detail.latitude, 38.5);
    expect(detail.longitude, 27.0);
    expect(detail.description, 'Okulun karşısı');
    expect(detail.contactName, 'Örnek Kişi');
    expect(detail.contactPhone, '05000000000');
    expect(detail.createdByName, 'Örnek Görevli');
    expect(detail.createdAt, DateTime.utc(2026, 2, 5, 8, 15));
    expect(detail.matchedCenterName, 'Yardım Merkezi');
    expect(detail.matchedDistanceKm, 1.25);
    expect(detail.volunteerName, 'Örnek Gönüllü');
    expect(detail.deliveryId, 70);
    expect(detail.deliveryStatus, RequestStatus.inTransit);
    expect(detail.cancelReason, 'İptal nedeni');
  });

  test('null ve boş detaylar uydurma değerlere dönüştürülmez', () {
    final detail = RequestDetail.fromJson({
      'id': 17,
      'status': 'OPEN',
      'urgency': 'LOW',
      'items': null,
      'latitude': null,
      'description': ' ',
      'contact_name': null,
      'contact_phone': '',
    });
    expect(detail.status, RequestStatus.open);
    expect(detail.items, isEmpty);
    expect(detail.peopleNumber, isNull);
    expect(detail.latitude, isNull);
    expect(detail.longitude, isNull);
    expect(detail.description, isNull);
    expect(detail.contactName, isNull);
    expect(detail.contactPhone, isNull);
    expect(detail.createdAt, isNull);
    expect(detail.matchedCenterName, isNull);
    expect(detail.volunteerName, isNull);
    expect(detail.deliveryId, isNull);
    expect(detail.deliveryStatus, isNull);
  });

  test('geçersiz teslimat kimliği talep kimliğiyle değiştirilmez', () {
    for (final id in [null, -1, 0, '70', 70.5]) {
      final detail = RequestDetail.fromJson({'id': 24, 'delivery_id': id});
      expect(detail.deliveryId, isNull);
      expect(detail.id, 24);
    }
  });

  test('talep liste ve detay kimlikleri hatalıysa ayrıştırma reddedilir', () {
    for (final id in [null, 0, -1, '24', 24.0]) {
      expect(
        () => WorkItem.fromJson({'id': id, 'urgency': 'HIGH'}),
        throwsFormatException,
      );
      expect(() => RequestDetail.fromJson({'id': id}), throwsFormatException);
    }
  });

  test('talep kimliği okunurken gönüllü görev kayıtları ayrıştırılabilir', () {
    final request = WorkItem.fromJson({'id': 24, 'urgency': 'HIGH'});
    final task = VolunteerTask.personal({
      'request_id': 24,
      'id': 70,
      'urgency': 'HIGH',
      'status': 'ASSIGNED',
      'center_name': 'Yardım Merkezi',
    });
    expect(request.requestId, 24);
    expect(task.requestId, 24);
    expect(task.deliveryId, 70);
    expect(task.status, VolunteerDeliveryStatus.assigned);
    expect(task.centerName, 'Yardım Merkezi');
  });
}
