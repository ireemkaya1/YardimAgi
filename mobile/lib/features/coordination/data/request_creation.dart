class AidCategory {
  AidCategory.fromJson(Map<String, dynamic> json)
    : code = json['code'] as String,
      name = json['name'] as String,
      unit = json['unit'] as String?;

  final String code;
  final String name;
  final String? unit;

  String get label => unit == null || unit!.isEmpty ? name : '$name ($unit)';
}

enum RequestUrgency {
  low('LOW', 'Düşük'),
  medium('MEDIUM', 'Orta'),
  high('HIGH', 'Yüksek'),
  critical('CRITICAL', 'Kritik');

  const RequestUrgency(this.code, this.label);
  final String code;
  final String label;
}

class RequestDraft {
  const RequestDraft({
    required this.latitude,
    required this.longitude,
    required this.quantities,
    required this.people,
    required this.urgency,
    required this.address,
    required this.description,
    this.contactName,
    this.contactPhone,
  });

  final double latitude;
  final double longitude;
  final Map<String, int> quantities;
  final int people;
  final RequestUrgency urgency;
  final String? address;
  final String? description;
  final String? contactName;
  final String? contactPhone;

  Map<String, Object?> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'items': [
      for (final entry in quantities.entries)
        {'category_code': entry.key, 'quantity': entry.value},
    ],
    'people_number': people,
    'urgency': urgency.code,
    'address': address,
    'description': description,
    'contact_name': contactName,
    'contact_phone': contactPhone,
  };
}
