import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/coordination/data/request_creation.dart';
import 'package:yardim_agi/features/coordination/data/request_detail.dart';
import 'package:yardim_agi/features/coordination/data/work_item.dart';
import 'package:yardim_agi/features/coordination/presentation/request_list_filters.dart';

void main() {
  WorkItem request(int id, Map<String, Object?> fields) => WorkItem.fromJson({
    'id': id,
    'urgency': 'LOW',
    'status': 'OPEN',
    ...fields,
  });

  test('arama kimlik, Türkçe adres, açıklama ve kalem adlarını bulur', () {
    final items = [
      request(1042, {
        'address': 'IŞIKLI Mahallesi, İZMİR',
        'description': 'Çadırın yanındaki giriş',
        'items': [
          {'name': 'İçme Suyu', 'quantity': 4, 'unit': 'şişe'},
        ],
      }),
      request(1030, {'address': 'ISPARTA'}),
    ];
    const filters = RequestListFilters();
    for (final query in [
      '1042',
      '#ta-1042',
      '  ışıklı ',
      'izmir',
      'I\u0307ZMİR',
      'ÇADIRIN',
      'içme SUYU',
    ]) {
      expect(filters.apply(items, query: query).single.requestId, 1042);
    }
    expect(filters.apply(items, query: 'ısparta').single.requestId, 1030);
    expect(filters.apply(items, query: 'Ankara'), isEmpty);
  });

  test('teslim edilenler varsayılan listede yoktur ve durumla seçilebilir', () {
    final items = [
      request(1, {'status': 'CANCELLED'}),
      request(2, {'status': 'DELIVERED', 'urgency': 'HIGH'}),
      request(3, {'status': 'DELIVERED', 'urgency': 'LOW'}),
      request(4, {'status': 'OPEN', 'urgency': 'HIGH'}),
    ];
    expect(
      const RequestListFilters()
          .apply(items, query: '')
          .map((item) => item.requestId),
      [4, 1],
    );
    const delivered = RequestListFilters(
      status: RequestStatus.delivered,
      urgency: RequestUrgency.high,
    );
    expect(delivered.apply(items, query: '').single.requestId, 2);
  });

  test('aciliyet ve iki tarih yönü sıralanır, eksik tarihler sonda kalır', () {
    final items = [
      request(1, {'urgency': 'MEDIUM', 'created_at': '2026-11-03T08:00:00Z'}),
      request(2, {'urgency': 'CRITICAL', 'created_at': '2026-11-02T08:00:00Z'}),
      request(3, {'urgency': 'MEDIUM', 'created_at': '2026-11-01T08:00:00Z'}),
      request(4, {'urgency': 'HIGH'}),
    ];
    const expected = {
      RequestOrder.urgency: [2, 4, 1, 3],
      RequestOrder.newest: [1, 2, 3, 4],
      RequestOrder.oldest: [3, 2, 1, 4],
    };
    for (final entry in expected.entries) {
      final sorted = RequestListFilters(
        order: entry.key,
      ).apply(items, query: '');
      expect(sorted.map((item) => item.requestId), entry.value);
    }
  });
}
