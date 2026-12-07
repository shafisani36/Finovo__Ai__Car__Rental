import 'dart:convert';

class VehicleDetail {
  const VehicleDetail({
    required this.id,
    required this.brand,
    required this.model,
    required this.year,
    required this.registrationNumber,
    required this.category,
    required this.dailyRate,
    required this.status,
    required this.fuelType,
    required this.doors,
    required this.seats,
    required this.mileage,
    required this.transmission,
    required this.color,
    required this.notes,
    required this.isPublicCatalog,
    required this.photos,
    this.weeklyRate,
    this.monthlyRate,
  });

  final String id;
  final String brand;
  final String model;
  final int? year;
  final String? registrationNumber;
  final VehicleDetailCategory? category;
  final double? dailyRate;
  final double? weeklyRate;
  final double? monthlyRate;
  final String? status;
  final String? fuelType;
  final int? doors;
  final int? seats;
  final int? mileage;
  final String? transmission;
  final String? color;
  final String? notes;
  final bool? isPublicCatalog;
  final List<VehicleDetailPhoto> photos;

  factory VehicleDetail.fromJson(
    Map<String, dynamic> json, {
    String? Function(String?)? resolveImageUrl,
  }) {
    final rawCategory = json['category'];
    final rawPhotos = json['photos'];
    final photos = rawPhotos is List
        ? rawPhotos
              .whereType<Map<String, dynamic>>()
              .map(
                (photo) => VehicleDetailPhoto.fromJson(
                  photo,
                  resolveImageUrl: resolveImageUrl,
                ),
              )
              .where((photo) => photo.url.isNotEmpty)
              .toList()
        : <VehicleDetailPhoto>[];
    photos.sort((a, b) {
      if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
      return a.order.compareTo(b.order);
    });

    return VehicleDetail(
      id: _stringValue(json['id']),
      brand: _stringValue(json['brand']),
      model: _stringValue(json['model']),
      year: _intValue(json['year']),
      registrationNumber: _optionalString(json['registrationNumber']),
      category: rawCategory is Map<String, dynamic>
          ? VehicleDetailCategory.fromJson(rawCategory)
          : null,
      dailyRate: _doubleValue(json['dailyRate']),
      weeklyRate: _doubleValue(json['weeklyRate']),
      monthlyRate: _doubleValue(json['monthlyRate']),
      status: _optionalString(json['status']),
      fuelType: _optionalString(json['fuelType']),
      doors: _intValue(json['doors']),
      seats: _intValue(json['seats']),
      mileage: _intValue(json['mileage']),
      transmission: _optionalString(json['transmission']),
      color: _optionalString(json['color']),
      notes: extractVehicleNotes(_optionalString(json['notes'])),
      isPublicCatalog: json['isPublicCatalog'] is bool
          ? json['isPublicCatalog'] as bool
          : null,
      photos: List.unmodifiable(photos),
    );
  }
}

class VehicleDetailCategory {
  const VehicleDetailCategory({
    required this.id,
    required this.name,
    required this.slug,
  });

  final String? id;
  final String? name;
  final String? slug;

  factory VehicleDetailCategory.fromJson(Map<String, dynamic> json) =>
      VehicleDetailCategory(
        id: _optionalString(json['id']),
        name: _optionalString(json['name']),
        slug: _optionalString(json['slug']),
      );
}

class VehicleDetailPhoto {
  const VehicleDetailPhoto({
    required this.url,
    required this.order,
    required this.isPrimary,
    this.caption = '',
  });

  final String url;
  final int order;
  final bool isPrimary;
  final String caption;

  factory VehicleDetailPhoto.fromJson(
    Map<String, dynamic> json, {
    String? Function(String?)? resolveImageUrl,
  }) {
    final rawUrl = _optionalString(json['url']);
    final resolvedUrl = rawUrl == null
        ? null
        : resolveImageUrl == null
        ? rawUrl
        : resolveImageUrl(rawUrl);
    return VehicleDetailPhoto(
      url: resolvedUrl ?? '',
      order: _intValue(json['order']) ?? 0,
      isPrimary: json['isPrimary'] == true,
      caption: _optionalString(json['caption']) ?? '',
    );
  }
}

String formatVehicleEnum(String? value) {
  if (value == null || value.trim().isEmpty) return '—';
  return value
      .trim()
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .split(RegExp(r'\s+'))
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
      )
      .join(' ');
}

String? extractVehicleNotes(String? value) {
  if (value == null) return null;
  Object? current = value.trim();
  for (var depth = 0; depth < 10 && current is String; depth++) {
    final text = current.trim();
    if (!text.startsWith('{') &&
        !text.startsWith('"') &&
        !text.startsWith('[')) {
      break;
    }
    try {
      final parsed = jsonDecode(text);
      if (parsed is Map && parsed.containsKey('notes')) {
        current = parsed['notes'];
      } else if (parsed is String) {
        current = parsed;
      } else {
        break;
      }
    } on FormatException {
      break;
    }
  }
  final notes = current is String ? current.trim() : '';
  return notes.isEmpty ? null : notes;
}

String formatVehicleMileage(int? mileage) {
  if (mileage == null) return '—';
  final digits = mileage.abs().toString();
  final formatted = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) {
      formatted.write(',');
    }
    formatted.write(digits[index]);
  }
  return '${mileage < 0 ? '-' : ''}$formatted km';
}

String _stringValue(Object? value) => value is String ? value : '';

String? _optionalString(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

int? _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value');
}

double? _doubleValue(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}
