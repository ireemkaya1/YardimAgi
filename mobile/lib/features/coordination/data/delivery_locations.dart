import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'delivery_address.dart';

export 'delivery_address.dart' show isDeliveryPoint;

final deliveryLocationsProvider = Provider((ref) => DeliveryLocations());

class LocationIssue implements Exception {
  const LocationIssue(this.message);
  final String message;
}

class DeliveryLocations {
  Future<List<LatLng>> lookup(String address) async {
    final results = await geocoding
        .locationFromAddress(address)
        .timeout(const Duration(seconds: 12));
    return {
      for (final result in results) LatLng(result.latitude, result.longitude),
    }.where(isDeliveryPoint).toList();
  }

  Future<ResolvedDeliveryAddress?> reverseLookup(LatLng point) async {
    try {
      final results = await geocoding
          .placemarkFromCoordinates(point.latitude, point.longitude)
          .timeout(const Duration(seconds: 4));
      if (results.isEmpty) return null;
      final place = results.first;
      return ResolvedDeliveryAddress(
        street: place.street,
        thoroughfare: place.thoroughfare,
        buildingNumber: place.subThoroughfare,
        neighborhood: place.subLocality,
        locality: place.locality,
        district: place.subAdministrativeArea,
        province: place.administrativeArea,
      );
    } catch (_) {
      return null;
    }
  }

  Future<LatLng> currentPoint() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationIssue(
        'Konum hizmetleri kapalı. Ayarlardan açabilir veya haritadan seçebilirsiniz.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const LocationIssue(
        'Konum izni verilmedi. Ayarlardan izin verebilir veya haritadan seçebilirsiniz.',
      );
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        timeLimit: Duration(seconds: 15),
      ),
    );
    final point = LatLng(position.latitude, position.longitude);
    if (!isDeliveryPoint(point)) {
      throw const LocationIssue('Geçerli bir cihaz konumu alınamadı.');
    }
    return point;
  }
}
