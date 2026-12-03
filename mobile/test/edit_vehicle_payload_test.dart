import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_car/features/add_vehicle/data/add_vehicle_repository.dart';
import 'package:rental_car/features/add_vehicle/models/add_vehicle_draft.dart';
import 'package:rental_car/features/add_vehicle/models/edit_vehicle_payload.dart';
import 'package:rental_car/features/vehicle_details/models/vehicle_detail.dart';

void main() {
  test('prefills the edit draft from vehicle details', () {
    final draft = AddVehicleDraft.forEdit(_vehicle());

    expect(draft.isEdit, isTrue);
    expect(draft.vehicleId, 'car-1');
    expect(draft.brand, 'Toyota');
    expect(draft.model, 'Camry');
    expect(draft.year, 2023);
    expect(draft.registrationNumber, 'ABC-1234');
    expect(draft.category?.id, 'category-1');
    expect(draft.transmission, 'MANUAL');
    expect(draft.fuelType, 'HYBRID');
    expect(draft.seats, 5);
    expect(draft.doors, 4);
    expect(draft.color, 'Blue');
    expect(draft.mileage, '22000');
    expect(draft.weeklyRate, '250.0');
    expect(draft.availableFor, 'Daily,Weekly');
    expect(draft.status, 'MAINTENANCE');
    expect(draft.isPublicCatalog, isFalse);
    expect(draft.notes, 'Existing notes');
    expect(draft.existingPhotos, hasLength(4));
    expect(draft.primaryPhotoIndex, 1);
  });

  test(
    'sends null for weekly and monthly rates when their options are cleared',
    () {
      final draft = AddVehicleDraft.forEdit(_vehicle())..availableFor = 'Daily';

      final payload = buildEditVehiclePayload(draft);

      expect(payload['weeklyRate'], isNull);
      expect(payload['monthlyRate'], isNull);
      expect(payload['dailyRate'], 45.0);
      expect(payload.values, isNot(contains('')));
      expect(payload.values, isNot(contains(0)));
    },
  );

  test('maps trimmed form changes to the partial update payload', () {
    final draft = AddVehicleDraft.forEdit(_vehicle())
      ..brand = ' Honda '
      ..model = ' Civic '
      ..registrationNumber = ' XY-123 '
      ..mileage = '23000'
      ..color = ' Silver,.; '
      ..weeklyRate = '275'
      ..availableFor = 'Daily,Weekly'
      ..status = 'AVAILABLE'
      ..notes = '  Updated notes  '
      ..isPublicCatalog = true
      ..photosChanged = true
      ..primaryPhotoIndex = 0;
    draft.photos.add(
      PickedVehiclePhoto(
        bytes: Uint8List.fromList([1, 2, 3]),
        name: 'new.jpg',
        mimeType: 'image/jpeg',
      ),
    );

    final payload = buildEditVehiclePayload(draft);
    final photos = payload['photos']! as List<Map<String, Object?>>;

    expect(payload['brand'], 'Honda');
    expect(payload['model'], 'Civic');
    expect(payload['registrationNumber'], 'XY-123');
    expect(payload['mileage'], 23000);
    expect(payload['color'], 'Silver');
    expect(payload['weeklyRate'], 275.0);
    expect(payload['monthlyRate'], isNull);
    expect(payload['notes'], 'Updated notes');
    expect(payload['status'], 'AVAILABLE');
    expect(payload['isPublicCatalog'], isTrue);
    expect(photos, hasLength(5));
    expect(photos.first['isPrimary'], isTrue);
    expect(photos.last['data'], 'data:image/jpeg;base64,AQID');
    expect(payload.containsKey('availableFor'), isFalse);
  });
}

VehicleDetail _vehicle() => VehicleDetail.fromJson({
  'id': 'car-1',
  'brand': 'Toyota',
  'model': 'Camry',
  'year': 2023,
  'registrationNumber': 'ABC-1234',
  'category': {'id': 'category-1', 'name': 'Sedan', 'slug': 'sedan'},
  'transmission': 'MANUAL',
  'fuelType': 'HYBRID',
  'seats': 5,
  'doors': 4,
  'color': 'Blue',
  'mileage': 22000,
  'dailyRate': 45,
  'weeklyRate': 250,
  'monthlyRate': null,
  'status': 'MAINTENANCE',
  'notes': 'Existing notes',
  'isPublicCatalog': false,
  'photos': [
    {'url': '/one.jpg', 'order': 0, 'isPrimary': false},
    {'url': '/two.jpg', 'order': 1, 'isPrimary': true},
    {'url': '/three.jpg', 'order': 2, 'isPrimary': false},
    {'url': '/four.jpg', 'order': 3, 'isPrimary': false},
  ],
});
