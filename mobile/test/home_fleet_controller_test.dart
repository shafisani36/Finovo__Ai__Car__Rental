import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_car/app/theme/app_colors.dart';
import 'package:rental_car/features/add_vehicle/data/add_vehicle_repository.dart';
import 'package:rental_car/features/home/data/home_fleet_repository.dart';
import 'package:rental_car/features/home/models/vehicle_list_item.dart';
import 'package:rental_car/features/home/models/vehicle_stats.dart';
import 'package:rental_car/features/home/presentation/home_fleet_controller.dart';
import 'package:rental_car/features/home/presentation/widgets/cars_list_section.dart';
import 'package:rental_car/features/home/presentation/widgets/vehicle_card.dart';
import 'package:rental_car/features/home/presentation/widgets/vehicle_display.dart';
import 'package:rental_car/features/home/presentation/widgets/vehicle_stats_section.dart';
import 'package:rental_car/features/vehicle_details/data/vehicle_details_repository.dart';
import 'package:rental_car/features/vehicle_details/models/vehicle_detail.dart';
import 'package:rental_car/features/vehicle_details/presentation/screens/vehicle_details_screen.dart';

void main() {
  testWidgets('vehicle thumbnails cache at device-pixel dimensions', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: VehicleThumbnail(
            imageUrl: 'https://example.test/car.jpg',
            width: 72,
            height: 56,
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(
      image.image,
      isA<ResizeImage>()
          .having((provider) => provider.width, 'cache width', 144)
          .having((provider) => provider.height, 'cache height', 112),
    );
  });

  test('filters reset pagination and reset clears every filter', () async {
    final repository = _FakeRepository();
    final controller = HomeFleetController(repository: repository);
    addTearDown(controller.dispose);

    await controller.load();
    await controller.setPage(3);
    expect(controller.page, 3);

    await controller.setCategory('sedan');
    expect(controller.page, 1);
    expect(repository.lastCategoryId, 'sedan');

    await controller.setStatus('RENTED');
    expect(controller.page, 1);
    expect(repository.lastStatus, 'RENTED');

    await controller.setSearch('Corolla');
    expect(controller.page, 1);
    expect(repository.lastSearch, 'Corolla');

    await controller.setPage(2);
    await controller.resetFilters();
    expect(controller.page, 1);
    expect(controller.search, isEmpty);
    expect(controller.categoryId, isNull);
    expect(controller.status, isNull);
    expect(repository.lastSearch, isEmpty);
    expect(repository.lastCategoryId, isNull);
    expect(repository.lastStatus, isNull);
  });

  test('clearing account state removes cached fleet data and filters', () {
    final controller = HomeFleetController(repository: _FakeRepository());
    addTearDown(controller.dispose);
    controller
      ..stats = const VehicleStats(
        total: 1,
        available: 1,
        rented: 0,
        maintenance: 0,
      )
      ..vehicles = const [
        VehicleListItem(
          id: 'car-1',
          brand: 'Toyota',
          model: 'Corolla',
          year: 2024,
          registrationNumber: 'ABC-1234',
          categoryName: 'Sedan',
          dailyRate: 45,
          status: 'AVAILABLE',
          photos: [],
        ),
      ]
      ..categories = const [
        VehicleCategory(id: 'sedan', name: 'Sedan', slug: 'sedan'),
      ]
      ..page = 3
      ..total = 15
      ..totalPages = 3
      ..search = 'Toyota'
      ..categoryId = 'sedan'
      ..status = 'AVAILABLE';

    controller.clearAccountState();

    expect(controller.vehicles, isEmpty);
    expect(controller.stats, isNull);
    expect(controller.categories, isEmpty);
    expect(controller.page, 1);
    expect(controller.total, 0);
    expect(controller.totalPages, 0);
    expect(controller.search, isEmpty);
    expect(controller.categoryId, isNull);
    expect(controller.status, isNull);
  });

  test('pagination window stays bounded for a large page count', () {
    expect(paginationWindow(1, 25), [1, 2, 3, 4, 5]);
    expect(paginationWindow(12, 25), [10, 11, 12, 13, 14]);
    expect(paginationWindow(25, 25), [21, 22, 23, 24, 25]);
  });

  testWidgets('narrow cars section shows cards and opens vehicle details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = HomeFleetController(
      repository: _FakeRepository(
        vehicles: const [
          VehicleListItem(
            id: 'car-1',
            brand: 'Toyota',
            model: 'Corolla',
            year: 2024,
            registrationNumber: 'ABC-1234',
            categoryName: 'Sedan',
            dailyRate: 45,
            status: 'AVAILABLE',
            photos: [],
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);
    await controller.load();

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: CarsListSection(
                controller: controller,
                onSignIn: () {},
                vehicleDetailsRepository: _FakeDetailsRepository(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(VehicleCard), findsOneWidget);
    expect(find.text('Toyota Corolla'), findsOneWidget);
    expect(find.text('Available'), findsOneWidget);
    expect(find.text('Sedan · 2024'), findsOneWidget);
    expect(find.text('Toyota · Sedan · 2024'), findsNothing);
    expect(find.text('ABC-1234'), findsOneWidget);
    expect(find.text('\$45 / day'), findsOneWidget);

    final metaStyle = tester.widget<Text>(find.text('Sedan · 2024')).style;
    final registrationStyle = tester.widget<Text>(find.text('ABC-1234')).style;
    expect(registrationStyle, metaStyle);
    expect(metaStyle?.color, AppColors.textPrimary);
    expect(registrationStyle?.fontFamily, isNot('monospace'));

    final resetFinder = find.widgetWithText(TextButton, 'Reset');
    expect(tester.widget<TextButton>(resetFinder).onPressed, isNull);
    expect(
      tester.widget<Text>(find.text('Reset')).style?.color,
      AppColors.textSecondary,
    );
    await tester.enterText(find.byType(TextField), 'Corolla');
    await tester.pump();
    expect(tester.widget<TextButton>(resetFinder).onPressed, isNotNull);
    expect(
      tester.widget<Text>(find.text('Reset')).style?.color,
      AppColors.primary,
    );
    await tester.tap(resetFinder);
    await tester.pumpAndSettle();
    expect(controller.search, isEmpty);
    expect(controller.page, 1);
    expect(tester.widget<TextButton>(resetFinder).onPressed, isNull);

    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(VehicleCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(VehicleDetailsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide cars section keeps the table layout', (tester) async {
    tester.view.physicalSize = const Size(700, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = HomeFleetController(
      repository: _FakeRepository(
        vehicles: const [
          VehicleListItem(
            id: 'car-1',
            brand: 'Toyota',
            model: 'Corolla',
            year: 2024,
            registrationNumber: 'ABC-1234',
            categoryName: 'Sedan',
            dailyRate: 45,
            status: 'AVAILABLE',
            photos: [],
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);
    await controller.load();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CarsListSection(controller: controller, onSignIn: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pricing'), findsOneWidget);
    expect(find.byType(VehicleCard), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow stats use a visible 2x2 grid at 1.3x text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: const Scaffold(
            body: VehicleStatsSection(
              stats: VehicleStats(
                total: 13,
                available: 8,
                rented: 3,
                maintenance: 2,
              ),
              loading: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in ['Total Cars', 'Available', 'Rented', 'Maintenance']) {
      expect(find.text(label), findsOneWidget);
      expect(tester.getRect(find.text(label)).right, lessThanOrEqualTo(360));
    }
    expect(find.byType(ListView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vehicle card renders em dashes for empty values', (
    tester,
  ) async {
    var tapped = false;
    const vehicle = VehicleListItem(
      id: 'car-empty',
      brand: '',
      model: '',
      year: 0,
      registrationNumber: '',
      categoryName: '',
      dailyRate: 0,
      status: '',
      photos: [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VehicleCard(
            vehicle: vehicle,
            onTap: () => tapped = true,
            onView: () {},
            onEdit: () {},
            onDelete: () {},
            canDelete: false,
          ),
        ),
      ),
    );

    expect(find.text('—'), findsAtLeastNWidgets(4));
    expect(find.text('\$0 / day'), findsNothing);
    await tester.tap(find.byType(VehicleCard));
    expect(tapped, isTrue);
    expect(tester.takeException(), isNull);
  });
}

class _FakeRepository implements HomeFleetRepository {
  _FakeRepository({this.vehicles = const []});

  final List<VehicleListItem> vehicles;
  String? lastSearch;
  String? lastCategoryId;
  String? lastStatus;

  @override
  Future<List<VehicleCategory>> fetchCategories() async => const [];

  @override
  Future<VehicleStats> fetchVehicleStats() async =>
      const VehicleStats(total: 12, available: 7, rented: 3, maintenance: 2);

  @override
  Future<VehicleListPage> fetchVehicles({
    required int page,
    required int limit,
    String? search,
    String? categoryId,
    String? status,
  }) async {
    lastSearch = search;
    lastCategoryId = categoryId;
    lastStatus = status;
    return VehicleListPage(
      vehicles: vehicles,
      pagination: VehiclePagination(
        page: page,
        limit: limit,
        total: 25,
        totalPages: 5,
      ),
    );
  }
}

class _FakeDetailsRepository implements VehicleDetailsRepository {
  @override
  Future<VehicleDetail> fetchVehicleById(String id) async =>
      VehicleDetail.fromJson({
        'id': id,
        'brand': 'Toyota',
        'model': 'Corolla',
        'photos': [],
      });

  @override
  Future<VehicleDeletionResult> deleteVehicle(String id) async =>
      const VehicleDeletionResult(archived: false, message: 'Deleted');
}
