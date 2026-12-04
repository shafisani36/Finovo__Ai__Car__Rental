import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_car/app/theme/app_colors.dart';
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/home/presentation/widgets/vehicle_display.dart';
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
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: VehicleDetailsScreen(
            vehicleId: 'car-1',
            initialBrand: 'Toyota',
            initialModel: 'Camry',
            onSignIn: () async {},
            repository: _FakeDetailsRepository(
              vehicle: _testVehicle(photos: const []),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Specifications'), findsOneWidget);
    expect(find.text('No notes added'), findsOneWidget);
    expect(find.text('No photo available'), findsOneWidget);
    expect(find.text('View larger'), findsNothing);
    expect(find.byType(PageView), findsNothing);
    expect(find.byType(VerticalDivider), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.byKey(const Key('vehicle-photo-carousel'))).dy,
      lessThanOrEqualTo(265),
    );
    expect(
      tester.getSize(find.byKey(const Key('vehicle-photo-carousel'))).height,
      120,
    );
    final specLabels = [
      'Year',
      'Fuel type',
      'Doors',
      'Mileage',
      'Transmission',
      'Seats',
      'Color',
      'Catalog',
    ];
    final labelOffsets = specLabels
        .map((label) => tester.getTopLeft(find.text(label)).dy)
        .toList();
    for (var index = 1; index < labelOffsets.length; index++) {
      expect(labelOffsets[index], greaterThan(labelOffsets[index - 1]));
    }

    final registrationLabel = tester.widget<Text>(find.text('Registration'));
    expect(registrationLabel.style?.fontSize, 12);
    expect(registrationLabel.style?.color, AppColors.textPrimary);
    expect(registrationLabel.maxLines, 1);
    expect(find.text('ABC-1234'), findsOneWidget);
    expect(find.text('Sedan'), findsOneWidget);
    expect(find.text('Toyota'), findsOneWidget);
    expect(find.text('\$45.00'), findsOneWidget);
    expect(find.text('per day'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('vehicle-summary-card'))).height,
      lessThan(170),
    );
    final summaryLabelContrast =
        1.05 / (AppColors.textPrimary.computeLuminance() + 0.05);
    expect(summaryLabelContrast, greaterThanOrEqualTo(4.5));
    final yearValue = tester.widget<Text>(find.text('2023'));
    expect(yearValue.textAlign, TextAlign.end);
    expect(
      tester.getSize(find.byKey(const Key('vehicle-spec-row-Year'))).height,
      44,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('long title wraps above the separate phone actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const title = 'Mercedes-Benz Extremely Long Model Name Touring Edition';
    apiClient.setAccessToken(_tokenWithRoles(['ADMIN']));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: VehicleDetailsScreen(
            vehicleId: 'car-long',
            onSignIn: () async {},
            repository: _FakeDetailsRepository(
              vehicle: _testVehicle(
                brand: 'Mercedes-Benz',
                model: 'Extremely Long Model Name Touring Edition',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleFinder = find.text(title);
    final titleWidget = tester.widget<Text>(titleFinder.last);
    final titleRect = tester.getRect(titleFinder.last);
    final editButton = find.byType(FilledButton).first;
    final deleteButton = find.byType(OutlinedButton).first;
    expect(titleWidget.maxLines, 3);
    expect(titleRect.height, greaterThan(40));
    expect(titleRect.right, lessThanOrEqualTo(344));
    expect(
      tester.getTopLeft(find.byType(VehicleStatusChip).first).dy,
      greaterThan(titleRect.bottom - 4),
    );
    expect(tester.getTopLeft(editButton).dy, greaterThan(titleRect.bottom));
    expect(tester.getTopLeft(deleteButton).dy, greaterThan(titleRect.bottom));
    expect(tester.getSize(editButton).height, 44);
    expect(tester.getSize(deleteButton).height, 44);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no-photo state hides carousel controls', (tester) async {
    apiClient.setAccessToken('widget-test-token');
    await tester.pumpWidget(
      MaterialApp(
        home: VehicleDetailsScreen(
          vehicleId: 'car-no-photo',
          onSignIn: () async {},
          repository: _FakeDetailsRepository(
            vehicle: _testVehicle(photos: const []),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No photo available'), findsOneWidget);
    expect(find.text('1/0'), findsNothing);
    expect(find.text('View larger'), findsNothing);
    expect(find.byType(PageView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed photo hides carousel controls', (tester) async {
    apiClient.setAccessToken('widget-test-token');
    await tester.pumpWidget(
      MaterialApp(
        home: VehicleDetailsScreen(
          vehicleId: 'car-failed-photo',
          onSignIn: () async {},
          repository: _FakeDetailsRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No photo available'), findsOneWidget);
    expect(find.text('1/2'), findsNothing);
    expect(find.text('View larger'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _FakeDetailsRepository implements VehicleDetailsRepository {
  _FakeDetailsRepository({this._vehicle});

  final VehicleDetail? _vehicle;

  @override
  Future<VehicleDeletionResult> deleteVehicle(String id) async =>
      const VehicleDeletionResult(
        archived: false,
        message: 'Vehicle deleted permanently',
      );

  @override
  Future<VehicleDetail> fetchVehicleById(String id) async =>
      _vehicle ?? _testVehicle(id: id);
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

VehicleDetail _testVehicle({
  String id = 'car-1',
  String brand = 'Toyota',
  String model = 'Camry',
  List<VehicleDetailPhoto> photos = const [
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
}) => VehicleDetail(
  id: id,
  brand: brand,
  model: model,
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
  photos: photos,
);

String _tokenWithRoles(List<String> roles) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'roles': roles})))
      .replaceAll('=', '');
  return 'e30.$payload.signature';
}
