class RequestedSupply {
  RequestedSupply.fromJson(Map<String, dynamic> json)
    : name = json['name'] as String,
      unit = json['unit'] as String?,
      quantity = json['quantity'] as num;

  final String name;
  final String? unit;
  final num quantity;
}

/// Shared fields from the request and task read views.
class WorkItem {
  WorkItem.fromJson(Map<String, dynamic> json)
    : urgency = json['urgency'] as String,
      status = json['status'] as String?,
      address = json['address'] as String?,
      latitude = json['latitude'] as num?,
      longitude = json['longitude'] as num?,
      center = json['center_name'] as String?,
      createdAt = DateTime.tryParse(json['created_at'] as String? ?? ''),
      supplies = [
        for (final item in json['items'] as List<dynamic>? ?? [])
          RequestedSupply.fromJson(item as Map<String, dynamic>),
      ];

  final String urgency;
  final String? status;
  final String? address;
  final num? latitude;
  final num? longitude;
  final String? center;
  final DateTime? createdAt;
  final List<RequestedSupply> supplies;
}
