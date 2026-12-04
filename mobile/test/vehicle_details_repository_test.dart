import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/vehicle_details/data/vehicle_details_repository.dart';
import 'package:rental_car/features/vehicle_details/models/vehicle_detail.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parses detail fields, mixed rates and photo ordering', () {
    final detail = VehicleDetail.fromJson({
      'id': 'car-1',
      'brand': 'Toyota',
      'model': 'Camry',
      'year': '2023',
      'registrationNumber': 'ABC-1234',
      'category': {'id': 'category-1', 'name': 'Sedan', 'slug': 'sedan'},
      'dailyRate': '45.50',
      'weeklyRate': 250,
      'monthlyRate': null,
      'status': 'AVAILABLE',
      'fuelType': 'UNLEADED_PLUS',
      'doors': 4,
      'seats': '5',
      'mileage': '15000',
      'transmission': 'UNKNOWN_GEARBOX',
      'color': 'White',
      'notes': '{"notes":"  Fleet notes  ","extraSpecs":{"luggage":3}}',
      'isPublicCatalog': true,
      'photos': [
        {'url': '/uploads/late.jpg', 'order': 2, 'isPrimary': false},
        {'url': '/uploads/main.jpg', 'order': 1, 'isPrimary': true},
        {'url': '/uploads/early.jpg', 'order': 0, 'isPrimary': false},
      ],
    }, resolveImageUrl: (value) => 'https://fleet.example.test$value');

    expect(detail.dailyRate, 45.5);
    expect(detail.weeklyRate, 250);
    expect(detail.monthlyRate, isNull);
    expect(detail.category?.slug, 'sedan');
    expect(detail.seats, 5);
    expect(detail.photos.map((photo) => photo.url), [
      'https://fleet.example.test/uploads/main.jpg',
      'https://fleet.example.test/uploads/early.jpg',
      'https://fleet.example.test/uploads/late.jpg',
    ]);
    expect(detail.photos.first.isPrimary, isTrue);
    expect(detail.notes, 'Fleet notes');
    expect(formatVehicleEnum(detail.fuelType), 'Unleaded Plus');
    expect(formatVehicleEnum(detail.transmission), 'Unknown Gearbox');
    expect(formatVehicleMileage(detail.mileage), '15,000 km');
  });

  test('null specs and empty or missing photos are safe', () {
    final detail = VehicleDetail.fromJson({
      'id': 'car-2',
      'brand': 'Honda',
      'model': 'Civic',
      'dailyRate': 50,
      'weeklyRate': null,
      'monthlyRate': null,
      'photos': [],
    });

    expect(detail.year, isNull);
    expect(detail.registrationNumber, isNull);
    expect(detail.category, isNull);
    expect(detail.fuelType, isNull);
    expect(detail.doors, isNull);
    expect(detail.seats, isNull);
    expect(detail.mileage, isNull);
    expect(detail.transmission, isNull);
    expect(detail.color, isNull);
    expect(detail.notes, isNull);
    expect(detail.isPublicCatalog, isNull);
    expect(detail.photos, isEmpty);
    expect(formatVehicleEnum(null), '—');
    expect(formatVehicleMileage(null), '—');
  });

  test(
    'fetches the vehicle by id and resolves its relative photo URLs',
    () async {
      final transport = _MockClient([
        http.Response(
          jsonEncode({
            'success': true,
            'vehicle': {
              'id': 'car/1',
              'brand': 'Toyota',
              'model': 'Camry',
              'dailyRate': 45,
              'photos': [
                {'url': '/uploads/front.jpg', 'order': 0, 'isPrimary': true},
              ],
            },
          }),
          200,
        ),
      ]);
      final repository = ApiVehicleDetailsRepository(
        client: ApiClient(
          client: transport,
          baseUri: Uri.parse('http://192.168.100.2:5000/api/v1'),
        ),
      );

      final result = await repository.fetchVehicleById('car/1');

      expect(result.id, 'car/1');
      expect(
        result.photos.single.url,
        'http://192.168.100.2:5000/uploads/front.jpg',
      );
      expect(transport.requests.single.url.path, '/api/v1/vehicles/car%2F1');
    },
  );

  test('propagates the 404 response for a missing vehicle', () async {
    final repository = _repository([
      http.Response(
        jsonEncode({
          'success': false,
          'error': {'code': 'NOT_FOUND', 'message': 'Vehicle not found'},
        }),
        404,
      ),
    ]);

    await expectLater(
      repository.fetchVehicleById('missing'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'statusCode', 404)
            .having((error) => error.message, 'message', 'Vehicle not found'),
      ),
    );
  });

  test('propagates non-404 backend errors', () async {
    final repository = _repository([
      http.Response(
        jsonEncode({
          'success': false,
          'error': {'message': 'Service unavailable'},
        }),
        503,
      ),
    ]);

    await expectLater(
      repository.fetchVehicleById('car-1'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'statusCode', 503)
            .having((error) => error.message, 'message', 'Service unavailable'),
      ),
    );
  });

  test('deletes a vehicle and parses the backend result', () async {
    final transport = _MockClient([
      http.Response(
        jsonEncode({
          'success': true,
          'message': 'Vehicle deleted permanently',
          'archived': false,
        }),
        200,
      ),
    ]);
    final repository = ApiVehicleDetailsRepository(
      client: ApiClient(
        client: transport,
        baseUri: Uri.parse('https://api.example.test/api/v1'),
      ),
    );

    final result = await repository.deleteVehicle('car/1');

    expect(result.archived, isFalse);
    expect(result.message, 'Vehicle deleted permanently');
    expect(transport.requests.single.method, 'DELETE');
    expect(transport.requests.single.url.path, '/api/v1/vehicles/car%2F1');
  });

  test('maps a missing vehicle to a typed not-found error', () async {
    final repository = _repository([
      http.Response(
        jsonEncode({
          'success': false,
          'error': {'code': 'NOT_FOUND', 'message': 'Vehicle not found'},
        }),
        404,
      ),
    ]);

    await expectLater(
      repository.deleteVehicle('missing'),
      throwsA(
        isA<VehicleDeletionException>()
            .having(
              (error) => error.kind,
              'kind',
              VehicleDeletionFailure.notFound,
            )
            .having((error) => error.message, 'message', 'Vehicle not found'),
      ),
    );
  });

  test('maps a conflict to a typed blocked error', () async {
    final repository = _repository([
      http.Response(
        jsonEncode({
          'success': false,
          'error': {
            'code': 'IN_USE',
            'message': 'This record is linked to other records.',
          },
        }),
        409,
      ),
    ]);

    await expectLater(
      repository.deleteVehicle('car-1'),
      throwsA(
        isA<VehicleDeletionException>()
            .having(
              (error) => error.kind,
              'kind',
              VehicleDeletionFailure.blocked,
            )
            .having(
              (error) => error.message,
              'message',
              'This record is linked to other records.',
            ),
      ),
    );
  });

  test('maps forbidden deletion to a typed permission error', () async {
    final repository = _repository([
      http.Response(
        jsonEncode({
          'success': false,
          'error': {'code': 'FORBIDDEN', 'message': 'Access denied'},
        }),
        403,
      ),
    ]);

    await expectLater(
      repository.deleteVehicle('car-1'),
      throwsA(
        isA<VehicleDeletionException>()
            .having(
              (error) => error.kind,
              'kind',
              VehicleDeletionFailure.forbidden,
            )
            .having((error) => error.message, 'message', 'Access denied'),
      ),
    );
  });

  test('maps an expired session to a typed unauthorized error', () async {
    final repository = _repository([
      http.Response(
        jsonEncode({
          'success': false,
          'error': {'code': 'UNAUTHORIZED', 'message': 'Sign in again'},
        }),
        401,
      ),
    ]);

    await expectLater(
      repository.deleteVehicle('car-1'),
      throwsA(
        isA<VehicleDeletionException>()
            .having(
              (error) => error.kind,
              'kind',
              VehicleDeletionFailure.unauthorized,
            )
            .having((error) => error.message, 'message', 'Sign in again'),
      ),
    );
  });

  test('maps transport failures to a typed network error', () async {
    final repository = ApiVehicleDetailsRepository(
      client: ApiClient(
        client: _FailingClient(),
        baseUri: Uri.parse('https://api.example.test/api/v1'),
      ),
    );

    await expectLater(
      repository.deleteVehicle('car-1'),
      throwsA(
        isA<VehicleDeletionException>()
            .having(
              (error) => error.kind,
              'kind',
              VehicleDeletionFailure.network,
            )
            .having(
              (error) => error.message,
              'message',
              startsWith('Could not reach the Finovo server:'),
            ),
      ),
    );
  });
}

ApiVehicleDetailsRepository _repository(List<http.Response> responses) =>
    ApiVehicleDetailsRepository(
      client: ApiClient(
        client: _MockClient(responses),
        baseUri: Uri.parse('https://api.example.test/api/v1'),
      ),
    );

class _MockClient extends http.BaseClient {
  _MockClient(this._responses);

  final List<http.Response> _responses;
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().bytesToString();
    requests.add(
      http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..body = body,
    );
    final response = _responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
    );
  }
}

class _FailingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw http.ClientException('offline');
  }
}
