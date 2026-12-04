import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/vehicle_details/data/vehicle_details_repository.dart';
import 'package:rental_car/features/vehicle_details/models/vehicle_detail.dart';
import 'package:rental_car/features/vehicle_details/presentation/screens/vehicle_details_screen.dart';

void main() {
  testWidgets('vehicle details can retry after a load error', (tester) async {
    apiClient.setAccessToken('widget-test-token');
    final repository = _RetryDetailsRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: VehicleDetailsScreen(
          vehicleId: 'car-1',
          onSignIn: () async {},
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not load vehicle details'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Specifications'), findsOneWidget);
    expect(repository.calls, 2);
  });

  testWidgets('vehicle details screen fits a 360 pixel width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    apiClient.setAccessToken('widget-test-token');
    await tester.pumpWidget(
      MaterialApp(
        home: VehicleDetailsScreen(
          vehicleId: 'car-1',
          initialBrand: 'Toyota',
          initialModel: 'Camry',
          onSignIn: () async {},
          repository: _FakeDetailsRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Specifications'), findsOneWidget);
    expect(find.text('No notes added'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    await tester.drag(find.byType(PageView).first, const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    await tester.tap(find.text('View larger'));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    final pageView = find.byType(PageView).last;
    await tester.drag(pageView, const Offset(250, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.byTooltip('Close photo viewer'));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeDetailsRepository implements VehicleDetailsRepository {
  @override
  Future<VehicleDeletionResult> deleteVehicle(String id) async =>
      const VehicleDeletionResult(
        archived: false,
        message: 'Vehicle deleted permanently',
      );

  @override
  Future<VehicleDetail> fetchVehicleById(String id) async => VehicleDetail(
    id: id,
    brand: 'Toyota',
    model: 'Camry',
    year: 2023,
    registrationNumber: 'ABC-1234',
    category: const VehicleDetailCategory(
      id: 'sedan',
      name: 'Sedan',
      slug: 'sedan',
    ),
    dailyRate: 45,
    weeklyRate: null,
    monthlyRate: null,
    status: 'AVAILABLE',
    fuelType: 'PETROL',
    doors: 4,
    seats: 5,
    mileage: 15000,
    transmission: 'AUTOMATIC',
    color: 'White',
    notes: null,
    isPublicCatalog: true,
    photos: const [
      VehicleDetailPhoto(
        url: 'https://test.invalid/first.jpg',
        order: 0,
        isPrimary: true,
      ),
      VehicleDetailPhoto(
        url: 'https://test.invalid/second.jpg',
        order: 1,
        isPrimary: false,
      ),
    ],
  );
}

class _RetryDetailsRepository implements VehicleDetailsRepository {
  var calls = 0;

  @override
  Future<VehicleDeletionResult> deleteVehicle(String id) async =>
      const VehicleDeletionResult(
        archived: false,
        message: 'Vehicle deleted permanently',
      );

  @override
  Future<VehicleDetail> fetchVehicleById(String id) async {
    calls++;
    if (calls == 1) throw const ApiException('offline');
    return _FakeDetailsRepository().fetchVehicleById(id);
  }
}
