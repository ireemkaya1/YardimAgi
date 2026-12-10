class RequestedSupply {
  RequestedSupply.fromJson(Map<String, dynamic> json)
    : categoryId = switch (json['category_id']) {
        final int value when value > 0 => value,
        _ => null,
      },
      code = json['code'] as String?,
      name = json['name'] as String,
      unit = json['unit'] as String?,
      quantity = json['quantity'] as num;

  final int? categoryId;
  final String? code;
  final String name;
  final String? unit;
  final num quantity;
}

/// Summary fields from the attendant request read views.
class WorkItem {
  WorkItem.fromJson(Map<String, dynamic> json)
    : requestId = json['id'] as int?,
      urgency = json['urgency'] as String,
      status = json['status'] as String?,
      address = json['address'] as String?,
      description = json['description'] as String?,
      peopleNumber = json['people_number'] as int?,
      latitude = json['latitude'] as num?,
      longitude = json['longitude'] as num?,
      center = json['center_name'] as String?,
      createdAt = DateTime.tryParse(json['created_at'] as String? ?? ''),
      supplies = [
        for (final item in json['items'] as List<dynamic>? ?? [])
          RequestedSupply.fromJson(item as Map<String, dynamic>),
      ];

  final int? requestId;
  final String urgency;
  final String? status;
  final String? address;
  final String? description;
  final int? peopleNumber;
  final num? latitude;
  final num? longitude;
  final String? center;
  final DateTime? createdAt;
  final List<RequestedSupply> supplies;
}
