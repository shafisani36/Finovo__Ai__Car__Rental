import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_car/app/theme/app_theme.dart';
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/add_vehicle/data/add_vehicle_repository.dart';
import 'package:rental_car/features/home/data/home_fleet_repository.dart';
import 'package:rental_car/features/home/models/vehicle_list_item.dart';
import 'package:rental_car/features/home/models/vehicle_stats.dart';
import 'package:rental_car/features/home/presentation/home_fleet_controller.dart';
import 'package:rental_car/features/home/presentation/widgets/cars_list_section.dart';
import 'package:rental_car/features/vehicle_details/data/vehicle_details_repository.dart';
import 'package:rental_car/features/vehicle_details/models/vehicle_detail.dart';

void main() {
  testWidgets('canceling list deletion does nothing', (tester) async {
    apiClient.setAccessToken(_tokenWithRoles(['ADMIN']));
    final fleet = _FakeFleetRepository(vehicles: [_vehicle()]);
    final deletion = _FakeDeletionRepository();
    final controller = await _pumpCarsList(tester, fleet, deletion);
    addTearDown(controller.dispose);

    await _openDeleteDialog(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(deletion.deleteCalls, 0);
    expect(controller.vehicles, hasLength(1));
  });

  testWidgets('confirming list deletion calls delete once', (tester) async {
    apiClient.setAccessToken(_tokenWithRoles(['ADMIN']));
    final fleet = _FakeFleetRepository(vehicles: [_vehicle()]);
    final deletion = _FakeDeletionRepository()
      ..deleteError = const VehicleDeletionException(
        VehicleDeletionFailure.blocked,
        'Vehicle has linked records.',
      );
    final controller = await _pumpCarsList(tester, fleet, deletion);
    addTearDown(controller.dispose);

    await _openDeleteDialog(tester);
    await tester.tap(find.text('Delete car'));
    await tester.pumpAndSettle();

    expect(deletion.deleteCalls, 1);
    expect(controller.vehicles, hasLength(1));
    expect(find.text('Vehicle has linked records.'), findsOneWidget);
    expect(fleet.vehicleCalls, 1);
    expect(fleet.metricsCalls, 1);
  });

  testWidgets('double-tapping list deletion calls delete once', (tester) async {
    apiClient.setAccessToken(_tokenWithRoles(['ADMIN']));
    final fleet = _FakeFleetRepository(vehicles: [_vehicle()]);
    final deletion = _FakeDeletionRepository()
      ..deleteCompleter = Completer<VehicleDeletionResult>();
    final controller = await _pumpCarsList(tester, fleet, deletion);
    addTearDown(controller.dispose);

    final deleteButton = find.byTooltip('Delete car');
    await tester.tap(deleteButton);
    await tester.tap(deleteButton, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Delete or archive car?'), findsOneWidget);

    await tester.tap(find.text('Delete car'));
    await tester.pump();
    await tester.tap(deleteButton, warnIfMissed: false);
    await tester.pump();
    expect(deletion.deleteCalls, 1);

    deletion.deleteCompleter!.completeError(
      const VehicleDeletionException(
        VehicleDeletionFailure.blocked,
        'Vehicle has linked records.',
      ),
    );
    await tester.pumpAndSettle();
    expect(deletion.deleteCalls, 1);
  });

  testWidgets('archived success refreshes list and metrics and corrects page', (
    tester,
  ) async {
    apiClient.setAccessToken(_tokenWithRoles(['FLEET_MANAGER']));
    final vehicles = List.generate(6, (index) => _vehicle(index: index));
    final fleet = _FakeFleetRepository(vehicles: vehicles);
    final deletion = _FakeDeletionRepository()
      ..deleteResult = const VehicleDeletionResult(
        archived: true,
        message: 'Vehicle archived to protect historical operational records',
      );
    final controller = await _pumpCarsList(tester, fleet, deletion);
    addTearDown(controller.dispose);
    await controller.setPage(2);
    await tester.pumpAndSettle();
    expect(controller.vehicles, hasLength(1));

    await _openDeleteDialog(tester);
    expect(find.textContaining('marked RENTED'), findsOneWidget);
    final deleteButton = find.byTooltip('Delete car');
    expect(tester.getSize(deleteButton).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(deleteButton).height, greaterThanOrEqualTo(48));
    await tester.tap(find.text('Delete car'));
    await tester.pumpAndSettle();

    expect(deletion.deleteCalls, 1);
    expect(fleet.vehicleCalls, greaterThanOrEqualTo(4));
    expect(fleet.metricsCalls, 3);
    expect(controller.page, 1);
    expect(controller.vehicles, hasLength(5));
    expect(
      controller.vehicles.any((vehicle) => vehicle.id == 'car-5'),
      isFalse,
    );
    expect(controller.stats?.total, 4);
    expect(
      find.text('Car archived to protect its historical records.'),
      findsOneWidget,
    );
  });
}

Future<HomeFleetController> _pumpCarsList(
  WidgetTester tester,
  _FakeFleetRepository fleet,
  _FakeDeletionRepository deletion,
) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final controller = HomeFleetController(repository: fleet);
  await controller.load();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: CarsListSection(
            controller: controller,
            onSignIn: () async {},
            vehicleDetailsRepository: deletion,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _openDeleteDialog(WidgetTester tester) async {
  final deleteButton = find.byTooltip('Delete car');
  expect(deleteButton, findsOneWidget);
  await tester.tap(deleteButton);
  await tester.pumpAndSettle();
}

VehicleListItem _vehicle({int index = 0}) => VehicleListItem(
  id: 'car-$index',
  brand: 'Toyota',
  model: index == 5 ? 'Camry' : 'Corolla',
  year: 2024,
  registrationNumber: 'ABC-$index',
  categoryName: 'Sedan',
  dailyRate: 45,
  status: index == 5 ? 'RENTED' : 'AVAILABLE',
  photos: const [],
);

String _tokenWithRoles(List<String> roles) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'roles': roles})))
      .replaceAll('=', '');
  return 'e30.$payload.signature';
}

class _FakeFleetRepository implements HomeFleetRepository {
  _FakeFleetRepository({required this.vehicles});

  final List<VehicleListItem> vehicles;
  int vehicleCalls = 0;
  int metricsCalls = 0;

  @override
  Future<List<VehicleCategory>> fetchCategories() async => const [];

  @override
  Future<VehicleStats> fetchVehicleStats() async {
    metricsCalls++;
    return VehicleStats(
      total: metricsCalls == 1 ? 6 : 4,
      available: 2,
      rented: 1,
      maintenance: 1,
    );
  }

  @override
  Future<VehicleListPage> fetchVehicles({
    required int page,
    required int limit,
    String? search,
    String? categoryId,
    String? status,
  }) async {
    vehicleCalls++;
    final start = (page - 1) * limit;
    final pageVehicles = start >= vehicles.length
        ? const <VehicleListItem>[]
        : vehicles.skip(start).take(limit).toList();
    final totalPages = vehicles.isEmpty
        ? 0
        : (vehicles.length + limit - 1) ~/ limit;
    return VehicleListPage(
      vehicles: pageVehicles,
      pagination: VehiclePagination(
        page: page,
        limit: limit,
        total: vehicles.length,
        totalPages: totalPages,
      ),
    );
  }
}

class _FakeDeletionRepository implements VehicleDetailsRepository {
  int deleteCalls = 0;
  VehicleDeletionException? deleteError;
  VehicleDeletionResult deleteResult = const VehicleDeletionResult(
    archived: false,
    message: 'Vehicle deleted permanently',
  );
  Completer<VehicleDeletionResult>? deleteCompleter;

  @override
  Future<VehicleDetail> fetchVehicleById(String id) async =>
      throw UnimplementedError();

  @override
  Future<VehicleDeletionResult> deleteVehicle(String id) {
    deleteCalls++;
    final completer = deleteCompleter;
    if (completer != null) return completer.future;
    final error = deleteError;
    if (error != null) return Future.error(error);
    return Future.value(deleteResult);
  }
}
