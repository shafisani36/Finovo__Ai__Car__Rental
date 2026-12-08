import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rental_car/app/theme/app_theme.dart';
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/add_vehicle/data/add_vehicle_repository.dart';
import 'package:rental_car/features/add_vehicle/models/add_vehicle_draft.dart';
import 'package:rental_car/features/add_vehicle/presentation/screens/review_publish_screen.dart';
import 'package:rental_car/features/vehicle_details/models/vehicle_detail.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'expired session at tap shows sign-in action without submitting',
    (tester) async {
      final client = _client(
        _ScriptedHttpClient((_) async => _loginResponse()),
      );
      final repository = _StubAddVehicleRepository();
      final draft = _addDraft();
      await _pumpReview(tester, client, repository, draft);

      await tester.tap(find.text('Save & Publish Car'));
      await tester.pumpAndSettle();

      expect(find.byType(MaterialBanner), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(repository.createCalls, 0);
      expect(repository.uploadCalls, 0);
    },
  );

  testWidgets(
    '401 and failed refresh allow sign-in and retry with same draft',
    (tester) async {
      final requests = <String>[];
      final httpClient = _ScriptedHttpClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.url.path.endsWith('/auth/login')) return _loginResponse();
        if (request.url.path.endsWith('/auth/refresh')) {
          return _unauthorizedResponse();
        }
        if (request.url.path.endsWith('/vehicles/vehicle-1') &&
            request.method == 'PUT') {
          final updateCount = requests
              .where((entry) => entry == 'PUT /api/v1/vehicles/vehicle-1')
              .length;
          if (updateCount == 1) return _unauthorizedResponse();
          return _successResponse();
        }
        throw StateError(
          'Unexpected request: ${request.method} ${request.url}',
        );
      });
      final client = _client(httpClient)..setAccessToken('expired-access');
      final draft = _editDraft();
      await _pumpReview(
        tester,
        client,
        AddVehicleRepository(client: client),
        draft,
      );

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(client.hasSession, isFalse);
      expect(find.byType(MaterialBanner), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(requests, [
        'PUT /api/v1/vehicles/vehicle-1',
        'POST /api/v1/auth/refresh',
      ]);

      await _signIn(tester);
      expect(find.text('Toyota Corolla (2024)'), findsAtLeastNWidgets(2));
      expect(client.hasSession, isTrue);

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm staff account'), findsOneWidget);
      await tester.tap(find.text('Continue with draft'));
      await tester.pumpAndSettle();

      expect(
        requests.where((entry) => entry == 'PUT /api/v1/vehicles/vehicle-1'),
        hasLength(2),
      );
      expect(requests, contains('POST /api/v1/auth/login'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('canceling sign-in returns to the unchanged draft', (
    tester,
  ) async {
    final client = _client(_ScriptedHttpClient((_) async => _loginResponse()));
    final draft = _addDraft();
    await _pumpReview(tester, client, _StubAddVehicleRepository(), draft);

    await tester.tap(find.text('Save & Publish Car'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Fleet staff sign in'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Toyota Corolla (2025)'), findsAtLeastNWidgets(2));
    expect(find.text('Sign in'), findsNothing);
    expect(draft.model, 'Corolla');
    expect(client.hasSession, isFalse);
  });

  testWidgets('rapid taps start only one save request', (tester) async {
    final client = _client(_ScriptedHttpClient((_) async => _loginResponse()))
      ..setAccessToken('active-access');
    final completion = Completer<Map<String, dynamic>>();
    final repository = _StubAddVehicleRepository(
      onCreate: () => completion.future,
    );
    await _pumpReview(tester, client, repository, _addDraft());

    await tester.tap(find.text('Save & Publish Car'));
    await tester.pump();
    expect(repository.createCalls, 1);
    await tester.tap(find.text('Publishing...'));
    await tester.pump();
    expect(repository.createCalls, 1);

    completion.complete(_successPayload());
    await tester.pumpAndSettle();
  });
}

Future<void> _pumpReview(
  WidgetTester tester,
  ApiClient client,
  AddVehicleRepository repository,
  AddVehicleDraft draft,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: const Key('open-review'),
              onPressed: () {
                Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    settings: RouteSettings(
                      name: draft.isEdit
                          ? editVehicleFlowRouteName
                          : addVehicleFlowRouteName,
                    ),
                    builder: (_) => ReviewPublishScreen(
                      draft: draft,
                      client: client,
                      repository: repository,
                    ),
                  ),
                );
              },
              child: const Text('Open review'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open-review')));
  await tester.pumpAndSettle();
}

Future<void> _signIn(WidgetTester tester) async {
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byType(TextFormField).at(0),
    'staff@example.test',
  );
  await tester.enterText(find.byType(TextFormField).at(1), 'password');
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

AddVehicleDraft _addDraft() => AddVehicleDraft()
  ..brand = 'Toyota'
  ..model = 'Corolla'
  ..year = 2025
  ..registrationNumber = 'ABC-1234'
  ..category = const VehicleCategory(
    id: 'category-sedan',
    name: 'Sedan',
    slug: 'sedan',
  )
  ..dailyRate = '45'
  ..mileage = '15000';

AddVehicleDraft _editDraft() {
  const category = VehicleDetailCategory(
    id: 'category-sedan',
    name: 'Sedan',
    slug: 'sedan',
  );
  const vehicle = VehicleDetail(
    id: 'vehicle-1',
    brand: 'Toyota',
    model: 'Corolla',
    year: 2024,
    registrationNumber: 'ABC-1234',
    category: category,
    dailyRate: 45,
    status: 'AVAILABLE',
    fuelType: 'PETROL',
    doors: 4,
    seats: 5,
    mileage: 15000,
    transmission: 'AUTOMATIC',
    color: null,
    notes: null,
    isPublicCatalog: true,
    photos: [],
  );
  return AddVehicleDraft.forEdit(vehicle)
    ..dailyRate = '55'
    ..hasUnsavedChanges = true;
}

ApiClient _client(http.Client transport) => ApiClient(
  client: transport,
  baseUri: Uri.parse('https://api.example.test/api/v1'),
  sessionStorage: _MemorySessionStorage(),
);

http.StreamedResponse _loginResponse() => _response(200, {
  'accessToken': 'fresh-access',
  'user': {
    'roles': ['ADMIN'],
  },
});

http.StreamedResponse _unauthorizedResponse() => _response(401, {
  'success': false,
  'error': {'message': 'Unauthorized'},
});

http.StreamedResponse _successResponse() => _response(200, _successPayload());

Map<String, dynamic> _successPayload() => {
  'success': true,
  'vehicle': {'id': 'vehicle-1'},
};

http.StreamedResponse _response(int statusCode, Map<String, dynamic> body) =>
    http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      statusCode,
      headers: const {'content-type': 'application/json'},
    );

class _ScriptedHttpClient extends http.BaseClient {
  _ScriptedHttpClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

class _MemorySessionStorage implements SessionStorage {
  final values = <String, String>{};

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

class _StubAddVehicleRepository extends AddVehicleRepository {
  _StubAddVehicleRepository({this.onCreate}) : super();

  final Future<Map<String, dynamic>> Function()? onCreate;
  int uploadCalls = 0;
  int createCalls = 0;

  @override
  Future<List<VehiclePhotoReference>> uploadPhotos(
    List<PickedVehiclePhoto> photos,
  ) async {
    uploadCalls++;
    return [
      for (var index = 0; index < photos.length; index++)
        VehiclePhotoReference(
          url: '/uploads/photo-$index.jpg',
          caption: photos[index].name,
          isPrimary: index == 0,
          order: index,
        ),
    ];
  }

  @override
  Future<Map<String, dynamic>> createVehicle({
    required String brand,
    required String model,
    required int year,
    required String registrationNumber,
    required String categoryId,
    required String transmission,
    required String fuelType,
    required int seats,
    required int doors,
    required int mileage,
    required String? color,
    required double dailyRate,
    required double? weeklyRate,
    required double? monthlyRate,
    required String pricingMethod,
    required String status,
    required bool isPublicCatalog,
    required String? notes,
    required List<VehiclePhotoReference> photos,
  }) {
    createCalls++;
    return onCreate?.call() ?? Future.value(_successPayload());
  }
}
