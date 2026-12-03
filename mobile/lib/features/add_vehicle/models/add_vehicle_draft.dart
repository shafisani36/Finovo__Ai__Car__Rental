import 'package:flutter/foundation.dart';

import '../data/add_vehicle_repository.dart';
import '../../vehicle_details/models/vehicle_detail.dart';

const addVehicleFlowRouteName = '/home-add-vehicle';
const editVehicleFlowRouteName = '/home-edit-vehicle';

class AddVehicleDraft {
  AddVehicleDraft();

  factory AddVehicleDraft.forEdit(VehicleDetail vehicle) {
    final draft = AddVehicleDraft()
      ..isEdit = true
      ..vehicleId = vehicle.id
      ..originalVehicle = vehicle
      ..brand = vehicle.brand
      ..model = vehicle.model
      ..year = vehicle.year ?? DateTime.now().year
      ..registrationNumber = vehicle.registrationNumber ?? ''
      ..transmission = vehicle.transmission ?? 'AUTOMATIC'
      ..fuelType = vehicle.fuelType ?? 'PETROL'
      ..seats = vehicle.seats ?? 5
      ..doors = vehicle.doors ?? 4
      ..color = vehicle.color ?? ''
      ..mileage = (vehicle.mileage ?? 0).toString()
      ..dailyRate = vehicle.dailyRate?.toString() ?? ''
      ..weeklyRate = vehicle.weeklyRate?.toString() ?? ''
      ..monthlyRate = vehicle.monthlyRate?.toString() ?? ''
      ..status = vehicle.status ?? 'AVAILABLE'
      ..notes = vehicle.notes ?? ''
      ..isPublicCatalog = vehicle.isPublicCatalog ?? true;

    final category = vehicle.category;
    if (category?.id != null &&
        category?.name != null &&
        category?.slug != null) {
      draft.category = VehicleCategory(
        id: category!.id!,
        name: category.name!,
        slug: category.slug!,
      );
    }

    final orderedPhotos =
        vehicle.photos
            .map(
              (photo) => VehiclePhotoReference(
                url: photo.url,
                caption: photo.caption,
                isPrimary: photo.isPrimary,
                order: photo.order,
              ),
            )
            .toList()
          ..sort((first, second) => first.order.compareTo(second.order));
    draft.existingPhotos.addAll(orderedPhotos);
    final primaryIndex = draft.existingPhotos.indexWhere(
      (photo) => photo.isPrimary,
    );
    draft.primaryPhotoIndex = primaryIndex < 0 ? 0 : primaryIndex;
    final available = <String>['Daily'];
    if (vehicle.weeklyRate != null) available.add('Weekly');
    if (vehicle.monthlyRate != null) available.add('Monthly');
    draft.availableFor = available.join(',');
    return draft;
  }

  bool isEdit = false;
  String? vehicleId;
  VehicleDetail? originalVehicle;
  bool hasUnsavedChanges = false;
  final ValueNotifier<bool> discardPermission = ValueNotifier(false);
  bool get discardConfirmed => discardPermission.value;
  set discardConfirmed(bool value) => discardPermission.value = value;
  bool photosChanged = false;

  String? brand;
  String model = '';
  int year = DateTime.now().year;
  String registrationNumber = '';
  VehicleCategory? category;

  String transmission = 'AUTOMATIC';
  String fuelType = 'PETROL';
  int seats = 5;
  int doors = 4;
  String color = '';
  String mileage = '';

  String dailyRate = '';
  String weeklyRate = '';
  String monthlyRate = '';
  String availableFor = 'Daily';
  String status = 'AVAILABLE';

  final List<PickedVehiclePhoto> photos = [];
  final List<VehiclePhotoReference> existingPhotos = [];
  int primaryPhotoIndex = 0;
  List<VehiclePhotoReference>? uploadedPhotos;
  String notes = '';
  bool isPublicCatalog = true;

  int get totalPhotoCount => existingPhotos.length + photos.length;

  Uint8List? get primaryPhotoBytes => primaryPhotoIndex < existingPhotos.length
      ? null
      : photos.isEmpty
      ? null
      : photos[primaryPhotoIndex - existingPhotos.length].bytes;

  String? get primaryPhotoUrl => primaryPhotoIndex < existingPhotos.length
      ? existingPhotos[primaryPhotoIndex].url
      : null;
}
