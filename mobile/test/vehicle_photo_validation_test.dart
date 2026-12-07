import 'package:flutter_test/flutter_test.dart';
import 'package:rental_car/features/add_vehicle/presentation/vehicle_photo_validation.dart';

void main() {
  test('recognizes image formats from their magic bytes', () {
    expect(vehiclePhotoMimeType([0xff, 0xd8, 0xff, 0x00]), 'image/jpeg');
    expect(
      vehiclePhotoMimeType([
        0x89,
        0x50,
        0x4e,
        0x47,
        0x0d,
        0x0a,
        0x1a,
        0x0a,
      ]),
      'image/png',
    );
    expect(
      vehiclePhotoMimeType([
        0x52,
        0x49,
        0x46,
        0x46,
        0x00,
        0x00,
        0x00,
        0x00,
        0x57,
        0x45,
        0x42,
        0x50,
      ]),
      'image/webp',
    );
  });

  test('rejects unknown and incomplete image signatures', () {
    expect(vehiclePhotoMimeType([0xff, 0xd8]), isNull);
    expect(vehiclePhotoMimeType([0x89, 0x50, 0x4e]), isNull);
    expect(vehiclePhotoMimeType(List<int>.filled(12, 0)), isNull);
  });
}
