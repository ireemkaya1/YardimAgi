import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/coordination/data/request_creation.dart';
import 'package:yardim_agi/features/coordination/data/volunteer_task.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_task_filters.dart';

VolunteerTask available(int id, Map<String, Object?> fields) =>
    VolunteerTask.available({'request_id': id, ...fields});

VolunteerTask personal(
  int id,
  String status, [
  Map<String, Object?> fields = const {},
]) => VolunteerTask.personal({
  'id': id + 100,
  'request_id': id,
  'status': status,
  ...fields,
});

void main() {
  test(
    'Türkçe adres, merkez ve kalem adı ile gerçek talep numarası aranabilir',
    () {
      final tasks = [
        available(8, {
          'address': 'IŞIKLI Mahallesi, Çeşme',
          'center_name': 'İZMİR Yardım Merkezi',
          'items': [
            {'name': 'İçme Suyu', 'quantity': 3, 'unit': 'litre'},
          ],
        }),
        available(81, {'address': 'Kuzey Mahallesi'}),
      ];
      const filters = VolunteerTaskFilters();
      for (final query in [
        '8',
        'TA-8',
        '#ta-8',
        ' ışıklı ',
        'ÇEŞME',
        'I\u0307ZMİR',
        'içme SUYU',
      ]) {
        expect(
          filters.apply(tasks, personal: false, query: query).single.requestId,
          8,
          reason: query,
        );
      }
      expect(filters.apply(tasks, personal: false, query: 'Ankara'), isEmpty);
      expect(
        filters.apply(
          [personal(8, 'ASSIGNED')],
          personal: true,
          query: '#TA-108',
        ),
        isEmpty,
      );
    },
  );

  test('etkin kişisel görevler varsayılandır ve geçmiş açıkça seçilir', () {
    final tasks = [
      personal(1, 'ASSIGNED'),
      personal(2, 'PREPARING'),
      personal(3, 'IN_TRANSIT'),
      personal(4, 'DELIVERED', {'urgency': 'HIGH'}),
      personal(5, 'DELIVERED', {'urgency': 'LOW'}),
      personal(6, 'CANCELLED'),
    ];
    const defaults = VolunteerTaskFilters();
    expect(defaults.personalFeed, VolunteerTaskFeed.active);
    expect(
      defaults
          .apply(tasks, personal: true, query: '')
          .map((task) => task.requestId),
      [1, 2, 3],
    );
    for (final (status, id) in [
      (VolunteerDeliveryStatus.inTransit, 3),
      (VolunteerDeliveryStatus.cancelled, 6),
    ]) {
      final filters = VolunteerTaskFilters(status: status);
      expect(
        filters.personalFeed,
        status.isActive ? VolunteerTaskFeed.active : VolunteerTaskFeed.history,
      );
      expect(
        filters.apply(tasks, personal: true, query: '').single.requestId,
        id,
      );
    }
    const delivered = VolunteerTaskFilters(
      status: VolunteerDeliveryStatus.delivered,
      urgency: RequestUrgency.high,
    );
    expect(delivered.personalFeed, VolunteerTaskFeed.history);
    expect(
      delivered.apply(tasks, personal: true, query: '').single.requestId,
      4,
    );
  });

  test(
    'uygun görevler aciliyet, oluşturulma tarihi ve kuş uçuşu mesafeye göre sıralanır',
    () {
      final tasks = [
        available(1, {
          'urgency': 'CRITICAL',
          'distance_km': 4.2,
          'created_at': '2026-11-03T13:00:00Z',
        }),
        available(2, {
          'urgency': 'HIGH',
          'distance_km': 7,
          'created_at': '2026-11-02T13:00:00Z',
        }),
        available(3, {
          'urgency': 'HIGH',
          'distance_km': 0,
          'created_at': '2026-11-01T13:00:00Z',
        }),
        available(4, {'urgency': 'MEDIUM'}),
      ];
      const expected = {
        VolunteerTaskOrder.urgency: [1, 2, 3, 4],
        VolunteerTaskOrder.newest: [1, 2, 3, 4],
        VolunteerTaskOrder.oldest: [3, 2, 1, 4],
        VolunteerTaskOrder.distance: [3, 1, 2, 4],
      };
      for (final entry in expected.entries) {
        final sorted = VolunteerTaskFilters(
          order: entry.key,
        ).apply(tasks, personal: false, query: '');
        expect(sorted.map((task) => task.requestId), entry.value);
      }
      expect(
        const VolunteerTaskFilters(urgency: RequestUrgency.high)
            .apply(tasks, personal: false, query: '')
            .map((task) => task.requestId),
        [2, 3],
      );
    },
  );

  test('kişisel sıralama duruma uygun teslimat zamanını kullanır', () {
    for (final (status, code, dateKey) in [
      (VolunteerDeliveryStatus.assigned, 'ASSIGNED', 'assigned_at'),
      (VolunteerDeliveryStatus.delivered, 'DELIVERED', 'delivered_at'),
      (VolunteerDeliveryStatus.cancelled, 'CANCELLED', 'cancelled_at'),
    ]) {
      final tasks = [
        personal(1, code, {dateKey: '2026-11-05T10:00:00Z'}),
        personal(2, code, {dateKey: '2026-12-05T14:00:00+03:00'}),
        personal(3, code),
      ];
      expect(
        VolunteerTaskFilters(
          status: status,
          order: VolunteerTaskOrder.newest,
        ).apply(tasks, personal: true, query: '').map((task) => task.requestId),
        [2, 1, 3],
      );
      expect(
        VolunteerTaskFilters(
          status: status,
          order: VolunteerTaskOrder.oldest,
        ).apply(tasks, personal: true, query: '').map((task) => task.requestId),
        [1, 2, 3],
      );
    }
  });
}
