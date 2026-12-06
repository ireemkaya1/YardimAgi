import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'delivery_address.dart';
import 'volunteer_task.dart';

double? haversineKm(LatLng from, LatLng to) {
  if (!isDeliveryPoint(from) || !isDeliveryPoint(to)) return null;
  const earthRadiusKm = 6371.0088;
  const radiansPerDegree = math.pi / 180;
  final deltaLat = (to.latitude - from.latitude) * radiansPerDegree;
  final deltaLon = (to.longitude - from.longitude) * radiansPerDegree;
  final sinLat = math.sin(deltaLat / 2);
  final sinLon = math.sin(deltaLon / 2);
  final a =
      (sinLat * sinLat +
              math.cos(from.latitude * radiansPerDegree) *
                  math.cos(to.latitude * radiansPerDegree) *
                  sinLon *
                  sinLon)
          .clamp(0.0, 1.0);
  return 2 * earthRadiusKm * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

Map<int, double> volunteerCenterDistances(
  LatLng point,
  Iterable<VolunteerPickupCenter> centers,
) => {
  for (final center in centers)
    if ((center.latitude, center.longitude) case (final lat?, final lon?))
      center.id: ?haversineKm(point, LatLng(lat.toDouble(), lon.toDouble())),
};

({List<VolunteerTask> tasks, int unresolved}) withinPickupRadius(
  Iterable<VolunteerTask> tasks,
  Map<int, double> centerDistances,
  double radiusKm,
) {
  final matches = <VolunteerTask>[];
  var unresolved = 0;
  for (final task in tasks) {
    final distance = centerDistances[task.centerId];
    if (distance == null) {
      unresolved++;
    } else if (distance <= radiusKm) {
      matches.add(task);
    }
  }
  return (tasks: matches, unresolved: unresolved);
}
