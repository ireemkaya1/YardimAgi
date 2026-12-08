import 'request_creation.dart';
import 'work_item.dart';

enum RequestStatus {
  open('OPEN', 'Açık'),
  matched('MATCHED', 'Eşleşti'),
  assigned('ASSIGNED', 'Atandı'),
  preparing('PREPARING', 'Hazırlanıyor'),
  inTransit('IN_TRANSIT', 'Yolda'),
  delivered('DELIVERED', 'Teslim edildi'),
  cancelled('CANCELLED', 'İptal edildi');

  const RequestStatus(this.code, this.label);

  final String code;
  final String label;

  static RequestStatus? fromCode(String? code) =>
      values.where((status) => status.code == code).firstOrNull;
}

class RequestDetail {
  RequestDetail.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      status = RequestStatus.fromCode(json['status'] as String?),
      urgency = RequestUrgency.values
          .where((urgency) => urgency.code == json['urgency'])
          .firstOrNull,
      peopleNumber = json['people_number'] as int?,
      items = List.unmodifiable([
        for (final item in json['items'] as List<dynamic>? ?? [])
          RequestedSupply.fromJson(item as Map<String, dynamic>),
      ]),
      address = _text(json['address']),
      latitude = (json['latitude'] as num?)?.toDouble(),
      longitude = (json['longitude'] as num?)?.toDouble(),
      description = _text(json['description']),
      contactName = _text(json['contact_name']),
      contactPhone = _text(json['contact_phone']),
      createdByName = _text(json['created_by_name']),
      createdAt = DateTime.tryParse(json['created_at'] as String? ?? ''),
      matchedCenterName = _text(json['matched_center_name']),
      matchedDistanceKm = json['matched_distance_km'] as num?,
      volunteerName = _text(json['volunteer_name']),
      deliveryId = _positiveId(json['delivery_id']),
      deliveryStatus = RequestStatus.fromCode(
        json['delivery_status'] as String?,
      ),
      cancelReason = _text(json['cancel_reason']);

  final int id;
  final RequestStatus? status;
  final RequestUrgency? urgency;
  final int? peopleNumber;
  final List<RequestedSupply> items;
  final String? address;
  final double? latitude;
  final double? longitude;
  final String? description;
  final String? contactName;
  final String? contactPhone;
  final String? createdByName;
  final DateTime? createdAt;
  final String? matchedCenterName;
  final num? matchedDistanceKm;
  final String? volunteerName;
  final int? deliveryId;
  final RequestStatus? deliveryStatus;
  final String? cancelReason;

  static int? _positiveId(Object? value) =>
      value is int && value > 0 ? value : null;

  static String? _text(Object? value) {
    final text = (value as String?)?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}
