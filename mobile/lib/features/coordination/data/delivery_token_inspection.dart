import 'request_detail.dart';
import 'work_item.dart';

enum DeliveryQrPurpose { pickup, dropoff }

enum DeliveryQrProblem { used, revoked, expired, unknown }

class DeliveryTokenInspection {
  DeliveryTokenInspection.fromJson(Map<String, dynamic> json)
    : deliveryId = _positiveId(json['delivery_id']),
      requestId = _positiveId(json['request_id']),
      purpose = switch (json['purpose']) {
        'PICKUP' => DeliveryQrPurpose.pickup,
        'DROPOFF' => DeliveryQrPurpose.dropoff,
        _ => null,
      },
      isUsable = switch (json['is_usable']) {
        final bool value => value,
        _ => null,
      },
      problem = switch (json['problem']) {
        'kullanilmis' => DeliveryQrProblem.used,
        'iptal_edilmis' => DeliveryQrProblem.revoked,
        'suresi_dolmus' => DeliveryQrProblem.expired,
        null => null,
        _ => DeliveryQrProblem.unknown,
      },
      expiresAt = DateTime.tryParse(_text(json['expires_at']) ?? ''),
      deliveryStatus = RequestStatus.fromCode(_text(json['delivery_status'])),
      centerId = _positiveId(json['center_id']),
      centerName = _text(json['center_name']),
      address = _text(json['address']),
      latitude = _finiteNumber(json['latitude']),
      longitude = _finiteNumber(json['longitude']),
      items = _parseItems(json['items']),
      totalUnits = switch (json['total_units']) {
        final int value when value >= 0 => value,
        _ => null,
      },
      volunteerId = _positiveId(json['volunteer_id']),
      volunteerName = _text(json['volunteer_name']);

  final int? deliveryId;
  final int? requestId;
  final DeliveryQrPurpose? purpose;
  final bool? isUsable;
  final DeliveryQrProblem? problem;
  final DateTime? expiresAt;
  final RequestStatus? deliveryStatus;
  final int? centerId;
  final String? centerName;
  final String? address;
  final double? latitude;
  final double? longitude;
  final List<RequestedSupply> items;
  final int? totalUnits;
  final int? volunteerId;
  final String? volunteerName;

  static int? _positiveId(Object? value) =>
      value is int && value > 0 ? value : null;

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static double? _finiteNumber(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;

  static List<RequestedSupply> _parseItems(Object? value) {
    if (value == null) return const [];
    if (value is! List) throw const FormatException('Invalid inspection items');
    return List.unmodifiable(
      value.map((item) {
        if (item is! Map<String, dynamic> ||
            _text(item['name']) == null ||
            _finiteNumber(item['quantity']) == null ||
            (item['quantity'] as num) <= 0) {
          throw const FormatException('Invalid inspection item');
        }
        return RequestedSupply.fromJson({
          'category_id': item['category_id'],
          'code': _text(item['code']),
          'name': _text(item['name']),
          'unit': _text(item['unit']),
          'quantity': item['quantity'],
        });
      }),
    );
  }
}
