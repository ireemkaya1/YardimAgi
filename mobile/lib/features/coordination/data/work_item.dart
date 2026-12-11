int requirePositiveInt(Object? value, String field) {
  if (value is int && value > 0) return value;
  throw FormatException('Invalid $field');
}

class RequestedSupply {
  RequestedSupply.fromJson(Map<String, dynamic> json)
    : categoryId = switch (json['category_id']) {
        final int value when value > 0 => value,
        _ => null,
      },
      code = json['code'] as String?,
      name = _supplyName(json['name']),
      unit = json['unit'] as String?,
      quantity = requirePositiveInt(json['quantity'], 'supply quantity');

  final int? categoryId;
  final String? code;
  final String name;
  final String? unit;
  final num quantity;

  static List<RequestedSupply> parseList(Object? value) {
    if (value == null) return const [];
    if (value is! List) throw const FormatException('Invalid supplies');
    return List.unmodifiable([
      for (final item in value)
        if (item is Map<String, dynamic>)
          RequestedSupply.fromJson(item)
        else
          throw const FormatException('Invalid supply'),
    ]);
  }

  static String _supplyName(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException('Invalid supply name');
  }
}

/// Summary fields from the attendant request read views.
class WorkItem {
  WorkItem.fromJson(Map<String, dynamic> json)
    : requestId = requirePositiveInt(json['id'], 'request ID'),
      urgency = json['urgency'] as String,
      status = json['status'] as String?,
      address = json['address'] as String?,
      description = json['description'] as String?,
      peopleNumber = json['people_number'] as int?,
      latitude = json['latitude'] as num?,
      longitude = json['longitude'] as num?,
      center = json['center_name'] as String?,
      createdAt = DateTime.tryParse(json['created_at'] as String? ?? ''),
      supplies = RequestedSupply.parseList(json['items']);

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
