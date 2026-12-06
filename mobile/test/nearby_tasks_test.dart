import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yardim_agi/features/coordination/data/nearby_task_distances.dart';
import 'package:yardim_agi/features/coordination/data/request_creation.dart';
import 'package:yardim_agi/features/coordination/data/volunteer_task.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_task_filters.dart';

VolunteerTask _task(
  int id,
  int? centerId, {
  String urgency = 'HIGH',
  String address = 'Çınar Mahallesi',
  num? distance,
}) => VolunteerTask.available({
  'request_id': id,
  'center_id': centerId,
  'match_id': id + 100,
  'urgency': urgency,
  'distance_km': distance,
  'address': address,
});

void main() {
  test(
    'Haversine handles known, identical, antipodal and invalid coordinates',
    () {
      const origin = LatLng(0, 0);
      expect(
        haversineKm(origin, const LatLng(0, 1)),
        closeTo(111.19508, 0.00001),
      );
      expect(haversineKm(origin, origin), 0);
      expect(
        haversineKm(origin, const LatLng(0, 180)),
        closeTo(20015.11444, 0.00001),
      );
      expect(
        haversineKm(const LatLng(0, 179), const LatLng(0, -179)),
        closeTo(222.39016, 0.00001),
      );
      for (final invalid in [
        const LatLng(90.01, 0),
        const LatLng(0, 181),
        const LatLng(double.nan, 0),
        const LatLng(0, double.infinity),
      ]) {
        expect(haversineKm(origin, invalid), isNull);
        expect(haversineKm(invalid, origin), isNull);
      }
    },
  );

  test('only the actual center ID can resolve a valid distance', () {
    VolunteerPickupCenter center(int id, num? latitude, num? longitude) =>
        VolunteerPickupCenter.fromJson({
          'id': id,
          'name': 'Merkez',
          'latitude': latitude,
          'longitude': longitude,
        });
    final distances = volunteerCenterDistances(const LatLng(0, 0), [
      center(7, 0, 1),
      center(8, 91, 0),
      center(9, null, 0),
      center(11, 0, 0),
    ]);
    expect(distances.keys, unorderedEquals([7, 11]));
    expect(distances[7], closeTo(111.19508, 0.00001));
    expect(distances[11], 0);
    final tasks = [
      _task(1, 11, distance: 5),
      _task(2, 2),
      _task(3, 8),
      _task(4, null),
    ];
    final result = withinPickupRadius(tasks, distances, 10);
    expect(result.tasks.single.requestId, 1);
    expect(result.tasks.single.distanceKm, 5);
    expect(result.unresolved, 3);
  });

  test(
    'radius includes the boundary, excludes slightly longer distances and respects each option',
    () {
      final tasks = [for (var id = 1; id <= 6; id++) _task(id, id)];
      const distances = {
        1: 10.0,
        2: 10.00001,
        3: 25.0,
        4: 50.0,
        5: 100.0,
        6: 100.00001,
      };
      for (final (radius, count) in [
        (10.0, 1),
        (25.0, 3),
        (50.0, 4),
        (100.0, 5),
      ]) {
        final result = withinPickupRadius(tasks, distances, radius);
        expect(
          result.tasks.map((task) => task.requestId),
          List.generate(count, (index) => index + 1),
        );
        expect(result.unresolved, 0);
      }
    },
  );

  test(
    'nearest sorting uses full precision, puts unknowns last and combines search with urgency and radius',
    () {
      final tasks = [
        _task(1, null),
        _task(2, 8, distance: 1),
        _task(3, 12, distance: 99),
        _task(4, 15, urgency: 'LOW'),
        _task(5, 16, address: 'Işıklı'),
        _task(6, 17),
      ];
      const distances = {8: 10.003, 12: 10.002, 15: 0.0, 16: 1.0, 17: 40.0};
      const filters = VolunteerTaskFilters(
        urgency: RequestUrgency.high,
        order: VolunteerTaskOrder.nearestCenter,
      );
      final sorted = filters.apply(
        tasks,
        personal: false,
        query: 'ÇINAR',
        centerDistances: distances,
      );
      expect(sorted.map((task) => task.requestId), [3, 2, 6, 1]);
      final filtered = withinPickupRadius(sorted, distances, 25);
      expect(filtered.tasks.map((task) => task.requestId), [3, 2]);
      expect(filtered.unresolved, 1);
      expect(
        filters
            .apply(tasks, personal: false, query: 'ÇINAR')
            .map((task) => task.requestId),
        [1, 2, 3, 6],
      );
    },
  );
}
