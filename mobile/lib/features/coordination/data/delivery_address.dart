import 'package:latlong2/latlong.dart';

typedef ManualDeliveryAddress = ({
  String? street,
  String? neighborhood,
  String? district,
  String? province,
  String? buildingNumber,
});

extension ManualDeliveryAddressText on ManualDeliveryAddress {
  String get label {
    final number = _nonEmpty(buildingNumber);
    final inlineNumber = _inlineBuildingNumber(street);
    return _joinParts([
      street,
      if (number != null &&
          (inlineNumber == null ||
              inlineNumber != _formatBuildingNumber(number)))
        _numberPrefix.hasMatch(_turkishLowerCase(number))
            ? number
            : 'No: $number',
      neighborhood,
      district,
      province,
    ]);
  }

  String get searchQuery => _joinParts([label, 'Türkiye']);
}

class ResolvedDeliveryAddress {
  const ResolvedDeliveryAddress({
    this.street,
    this.thoroughfare,
    this.buildingNumber,
    this.neighborhood,
    this.locality,
    this.district,
    this.province,
  });

  final String? street;
  final String? thoroughfare;
  final String? buildingNumber;
  final String? neighborhood;
  final String? locality;
  final String? district;
  final String? province;

  String get label {
    final number = _formatBuildingNumber(buildingNumber);
    final streetName = _nonEmpty(thoroughfare);
    final streetLine = number != null && streetName != null
        ? _inlineBuildingNumber(streetName) != null
              ? streetName
              : _joinParts([streetName, 'No: $number'])
        : _nonEmpty(street) ?? streetName;
    return _joinParts([streetLine, neighborhood, locality, district, province]);
  }
}

typedef ConfirmedDeliveryLocation = ({LatLng point, String address});

bool isDeliveryPoint(LatLng point) =>
    point.latitude.isFinite &&
    point.latitude.abs() <= 90 &&
    point.longitude.isFinite &&
    point.longitude.abs() <= 180;

final _whitespace = RegExp(r'\s+');
final _numberPrefix = RegExp(
  r'^(?:(?:dış\s+kapı|bina|kapı)\s+)?(?:numarası|numara|no\.?)(?:\s*:\s*|\s+|(?=[0-9]))',
);
final _buildingIdentifier = RegExp(
  r'^[0-9]+(?:\s*[A-ZÇĞİÖŞÜ])?(?:\s*[-/]\s*[0-9]+(?:\s*[A-ZÇĞİÖŞÜ])?)*$',
);
final _streetWithNumber = RegExp(
  r'^.+\s(?:sokak|sokağı|sk\.?|cadde|caddesi|cd\.?)[\s,]+(.+)$',
);

// Only used to avoid repeating a number when formatting a single address.
String? _inlineBuildingNumber(String? street) => _formatBuildingNumber(
  _streetWithNumber
      .firstMatch(_turkishLowerCase(street?.trim() ?? ''))
      ?.group(1),
);

String? _formatBuildingNumber(String? value) {
  if (value == null) return null;
  final formatted = _turkishLowerCase(value.trim())
      .replaceFirst(_numberPrefix, '')
      .trim()
      .replaceAll('i', 'İ')
      .replaceAll('ı', 'I')
      .toUpperCase();
  return _buildingIdentifier.hasMatch(formatted)
      ? formatted.replaceAll(_whitespace, '')
      : null;
}

String _turkishLowerCase(String value) =>
    value.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

String _joinParts(List<String?> parts) =>
    {for (final part in parts) ?_nonEmpty(part)}.join(', ');
