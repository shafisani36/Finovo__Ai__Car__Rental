import 'dart:convert';

import 'add_vehicle_draft.dart';

Map<String, Object?> buildEditVehiclePayload(AddVehicleDraft draft) {
  final original = draft.originalVehicle;
  if (original == null) {
    throw const FormatException('The original vehicle details are missing.');
  }

  final payload = <String, Object?>{};
  _putIfChanged(payload, 'brand', draft.brand?.trim(), original.brand);
  _putIfChanged(payload, 'model', draft.model.trim(), original.model);
  _putIfChanged(payload, 'year', draft.year, original.year);
  _putIfChanged(
    payload,
    'registrationNumber',
    draft.registrationNumber.trim(),
    original.registrationNumber,
  );
  final categoryId = draft.category?.id;
  if (categoryId == null) {
    throw const FormatException('Select a vehicle category before saving.');
  }
  _putIfChanged(payload, 'categoryId', categoryId, original.category?.id);
  _putIfChanged(
    payload,
    'transmission',
    draft.transmission,
    original.transmission,
  );
  _putIfChanged(payload, 'fuelType', draft.fuelType, original.fuelType);
  _putIfChanged(payload, 'seats', draft.seats, original.seats);
  _putIfChanged(payload, 'doors', draft.doors, original.doors);
  final mileage = int.tryParse(draft.mileage.trim());
  if (mileage == null || mileage < 0) {
    throw const FormatException('Enter a valid whole-number mileage.');
  }
  _putIfChanged(payload, 'mileage', mileage, original.mileage);

  final color = cleanVehicleColor(draft.color);
  _putIfChanged(
    payload,
    'color',
    color.isEmpty ? null : color,
    cleanVehicleColor(original.color ?? ''),
  );

  final dailyRate = _parseRate(draft.dailyRate, required: true);
  final weeklyRate = _isAvailable(draft, 'Weekly')
      ? _parseRate(draft.weeklyRate, required: false)
      : null;
  final monthlyRate = _isAvailable(draft, 'Monthly')
      ? _parseRate(draft.monthlyRate, required: false)
      : null;
  final pricingChanged =
      dailyRate != original.dailyRate ||
      weeklyRate != original.weeklyRate ||
      monthlyRate != original.monthlyRate;
  if (pricingChanged) {
    if (dailyRate == null) {
      throw const FormatException('Enter a valid daily rate.');
    }
    if (weeklyRate != null && weeklyRate <= 0 ||
        monthlyRate != null && monthlyRate <= 0) {
      throw const FormatException('Enter valid weekly and monthly rates.');
    }
    payload['dailyRate'] = dailyRate;
    payload['weeklyRate'] = weeklyRate;
    payload['monthlyRate'] = monthlyRate;
  }

  _putIfChanged(payload, 'status', draft.status, original.status);
  _putIfChanged(
    payload,
    'isPublicCatalog',
    draft.isPublicCatalog,
    original.isPublicCatalog,
  );
  final notes = draft.notes.trim();
  _putIfChanged(payload, 'notes', notes.isEmpty ? null : notes, original.notes);

  if (draft.photosChanged) {
    if (draft.totalPhotoCount < 4 || draft.totalPhotoCount > 6) {
      throw const FormatException('Keep between 4 and 6 vehicle photos.');
    }
    final allPhotos = <Map<String, Object?>>[];
    var order = 0;
    for (final photo in draft.existingPhotos) {
      allPhotos.add({
        'url': photo.url,
        'caption': photo.caption,
        'isPrimary': order == draft.primaryPhotoIndex,
        'order': order++,
      });
    }
    for (final photo in draft.photos) {
      allPhotos.add({
        'data': 'data:${photo.mimeType};base64,${base64Encode(photo.bytes)}',
        'caption': photo.name.length > 128
            ? photo.name.substring(0, 128)
            : photo.name,
        'isPrimary': order == draft.primaryPhotoIndex,
        'order': order++,
      });
    }
    payload['photos'] = allPhotos;
  }

  return payload;
}

String cleanVehicleColor(String value) =>
    value.trim().replaceAll(RegExp(r'^[,.;:!?-]+|[,.;:!?-]+$'), '').trim();

bool _isAvailable(AddVehicleDraft draft, String duration) => draft.availableFor
    .split(',')
    .map((value) => value.trim())
    .contains(duration);

double? _parseRate(String value, {required bool required}) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    if (required) throw const FormatException('Enter a daily rate.');
    return null;
  }
  final rate = double.tryParse(trimmed);
  if (rate == null || !rate.isFinite || rate <= 0) {
    throw FormatException(
      required
          ? 'Enter a valid daily rate.'
          : 'Enter a valid ${required ? 'rental' : 'weekly or monthly'} rate.',
    );
  }
  return rate;
}

void _putIfChanged(
  Map<String, Object?> payload,
  String key,
  Object? value,
  Object? original,
) {
  if (value != original) payload[key] = value;
}
