import 'request_creation.dart';
import 'work_item.dart';

enum VolunteerDeliveryStatus {
  assigned('ASSIGNED', 'Görev üstlenildi'),
  preparing('PREPARING', 'Hazırlanıyor'),
  inTransit('IN_TRANSIT', 'Yolda'),
  delivered('DELIVERED', 'Teslim edildi'),
  cancelled('CANCELLED', 'İptal edildi');

  const VolunteerDeliveryStatus(this.code, this.label);

  final String code;
  final String label;

  bool get isActive => switch (this) {
    assigned || preparing || inTransit => true,
    delivered || cancelled => false,
  };

  bool get canVolunteerLeave => this == assigned || this == preparing;
}

class VolunteerTask {
  VolunteerTask.available(Map<String, dynamic> json)
    : this._(json, personal: false);

  VolunteerTask.personal(Map<String, dynamic> json)
    : this._(json, personal: true);

  VolunteerTask._(Map<String, dynamic> json, {required bool personal})
    : requestId = requirePositiveInt(json['request_id'], 'request ID'),
      deliveryId = personal
          ? requirePositiveInt(json['id'], 'delivery ID')
          : null,
      status = personal ? _deliveryStatus(json['status']) : null,
      urgency = RequestUrgency.values
          .where((urgency) => urgency.code == json['urgency'])
          .firstOrNull,
      address = json['address'] as String?,
      centerId = json['center_id'] as int?,
      centerName = json['center_name'] as String?,
      peopleNumber = json['people_number'] as int?,
      latitude = json['latitude'] as num?,
      longitude = json['longitude'] as num?,
      distanceKm = personal ? null : json['distance_km'] as num?,
      createdAt = personal ? null : _date(json['created_at']),
      assignedAt = _date(json['assigned_at']),
      preparedAt = _date(json['prepared_at']),
      pickedUpAt = _date(json['picked_up_at']),
      deliveredAt = _date(json['delivered_at']),
      cancelledAt = _date(json['cancelled_at']),
      cancelReason = personal ? json['cancel_reason'] as String? : null,
      supplies = RequestedSupply.parseList(json['items']);

  final int requestId;
  final int? deliveryId;
  final VolunteerDeliveryStatus? status;
  final RequestUrgency? urgency;
  final String? address;
  final int? centerId;
  final String? centerName;
  final int? peopleNumber;
  final num? latitude;
  final num? longitude;
  final num? distanceKm;
  final DateTime? createdAt;
  final DateTime? assignedAt;
  final DateTime? preparedAt;
  final DateTime? pickedUpAt;
  final DateTime? deliveredAt;
  final DateTime? cancelledAt;
  final String? cancelReason;
  final List<RequestedSupply> supplies;

  static VolunteerDeliveryStatus _deliveryStatus(Object? value) =>
      VolunteerDeliveryStatus.values
          .where((status) => status.code == value)
          .firstOrNull ??
      (throw const FormatException('Invalid delivery status'));

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;
}

class VolunteerPickupCenter {
  VolunteerPickupCenter.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      name = json['name'] as String,
      address = json['address'] as String?,
      latitude = json['latitude'] as num?,
      longitude = json['longitude'] as num?;

  final int id;
  final String name;
  final String? address;
  final num? latitude;
  final num? longitude;
}

({int total, int thisMonth}) volunteerCompletionCounts(
  Iterable<VolunteerTask> history,
  DateTime now,
) {
  final current = now.toLocal();
  var total = 0;
  var thisMonth = 0;
  for (final task in history) {
    if (task.status != VolunteerDeliveryStatus.delivered) continue;
    total++;
    final date = task.deliveredAt?.toLocal();
    if (date?.year == current.year && date?.month == current.month) thisMonth++;
  }
  return (total: total, thisMonth: thisMonth);
}
