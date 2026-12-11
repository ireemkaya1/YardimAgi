import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/coordination/data/request_creation.dart';
import 'package:yardim_agi/features/coordination/data/volunteer_task.dart';

void main() {
  test('uygun görev ve kişisel teslimat ayrı kimliklerle okunur', () {
    const items = [
      {
        'category_id': 3,
        'code': 'WATER',
        'name': 'Su',
        'unit': 'litre',
        'quantity': 6,
      },
    ];
    final available = VolunteerTask.available({
      'request_id': 37,
      'match_id': 72,
      'center_id': 3,
      'center_name': 'Toplanma Merkezi',
      'distance_km': 2.6,
      'urgency': 'CRITICAL',
      'people_number': 3,
      'latitude': 38.7,
      'longitude': 27.4,
      'address': 'Örnek teslimat noktası',
      'items': items,
      'total_units': 6,
      'created_at': '2026-03-24T09:10:00Z',
    });
    expect(available.requestId, 37);
    expect(available.deliveryId, isNull);
    expect(available.status, isNull);
    expect(available.urgency, RequestUrgency.critical);
    expect(available.peopleNumber, 3);
    expect(available.centerName, 'Toplanma Merkezi');
    expect(available.distanceKm, 2.6);
    expect(available.createdAt, DateTime.utc(2026, 3, 24, 9, 10));
    expect(available.supplies.single.name, 'Su');
    expect(available.supplies.single.unit, 'litre');
    expect(available.supplies.single.quantity, 6);

    final personal = VolunteerTask.personal({
      'id': 81,
      'request_id': 37,
      'status': 'DELIVERED',
      'urgency': 'CRITICAL',
      'volunteer_id': 9,
      'assigned_at': '2026-03-24T10:12:00+03:00',
      'prepared_at': '2026-03-24T10:20:00+03:00',
      'picked_up_at': '2026-03-24T10:30:00+03:00',
      'delivered_at': '2026-03-24T11:00:00+03:00',
      'distance_km': 2.6,
      'items': items,
    });
    expect(personal.requestId, 37);
    expect(personal.deliveryId, 81);
    expect(personal.status, VolunteerDeliveryStatus.delivered);
    expect(personal.assignedAt, DateTime.utc(2026, 3, 24, 7, 12));
    expect(personal.preparedAt, DateTime.utc(2026, 3, 24, 7, 20));
    expect(personal.pickedUpAt, DateTime.utc(2026, 3, 24, 7, 30));
    expect(personal.deliveredAt, DateTime.utc(2026, 3, 24, 8));
    expect(personal.distanceKm, isNull);
    expect(personal.createdAt, isNull);
    expect(
      VolunteerTask.personal({
        'id': 91,
        'request_id': 67,
        'status': 'CANCELLED',
        'cancelled_at': '2026-03-24T11:00:00+03:00',
      }).cancelledAt,
      DateTime.utc(2026, 3, 24, 8),
    );
  });

  for (final value in [null, 0, -7, '37', 37.0]) {
    test(
      'görev kimlikleri pozitif JSON tamsayısı olmalıdır ($value, ${value.runtimeType})',
      () {
        expect(
          () => VolunteerTask.available({'request_id': value}),
          throwsFormatException,
        );
        expect(
          () => VolunteerTask.personal({
            'request_id': 37,
            'id': value,
            'status': 'ASSIGNED',
          }),
          throwsFormatException,
        );
      },
    );
  }

  test('tamamlanma sayısı yerel ay ve yıl sınırlarını kullanır', () {
    final monthStart = DateTime(2026, 3);
    VolunteerTask personal(String status, DateTime? date) =>
        VolunteerTask.personal({
          'id': 12,
          'request_id': 9,
          'status': status,
          'delivered_at': date?.toUtc().toIso8601String(),
        });

    final history = [
      personal('DELIVERED', monthStart),
      personal('DELIVERED', monthStart.subtract(const Duration(seconds: 1))),
      personal('DELIVERED', DateTime(2025, 3, 22)),
      personal('DELIVERED', DateTime(2026, 4)),
      personal('DELIVERED', null),
      personal('CANCELLED', monthStart),
      personal('ASSIGNED', null),
      personal('PREPARING', null),
      personal('IN_TRANSIT', null),
    ];

    expect(volunteerCompletionCounts(history, monthStart), (
      total: 5,
      thisMonth: 1,
    ));
    expect(
      history.where((task) => task.status?.isActive == true),
      hasLength(3),
    );
  });
}
