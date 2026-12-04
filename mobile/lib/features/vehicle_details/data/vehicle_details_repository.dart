import '../../../core/network/api_client.dart';
import '../../home/data/home_fleet_repository.dart';
import '../models/vehicle_detail.dart';

enum VehicleDeletionFailure {
  notFound,
  blocked,
  forbidden,
  unauthorized,
  network,
  other,
}

class VehicleDeletionException implements Exception {
  const VehicleDeletionException(this.kind, this.message);

  final VehicleDeletionFailure kind;
  final String message;

  @override
  String toString() => message;
}

class VehicleDeletionResult {
  const VehicleDeletionResult({required this.archived, required this.message});

  final bool archived;
  final String message;
}

abstract interface class VehicleDetailsRepository {
  Future<VehicleDetail> fetchVehicleById(String id);

  Future<VehicleDeletionResult> deleteVehicle(String id);
}

class ApiVehicleDetailsRepository implements VehicleDetailsRepository {
  ApiVehicleDetailsRepository({ApiClient? client})
    : _client = client ?? apiClient;

  final ApiClient _client;

  @override
  Future<VehicleDeletionResult> deleteVehicle(String id) async {
    try {
      final payload = await _client.delete(
        '/vehicles/${Uri.encodeComponent(id)}',
      );
      final archived = payload['archived'];
      final message = payload['message'];
      if (archived is! bool || message is! String) {
        throw const FormatException(
          'The server returned an invalid vehicle deletion response.',
        );
      }
      return VehicleDeletionResult(archived: archived, message: message);
    } on ApiException catch (error) {
      final kind = switch (error.statusCode) {
        404 => VehicleDeletionFailure.notFound,
        409 => VehicleDeletionFailure.blocked,
        403 => VehicleDeletionFailure.forbidden,
        401 => VehicleDeletionFailure.unauthorized,
        null => VehicleDeletionFailure.network,
        _ => VehicleDeletionFailure.other,
      };
      throw VehicleDeletionException(kind, error.message);
    }
  }

  @override
  Future<VehicleDetail> fetchVehicleById(String id) async {
    final payload = await _client.get('/vehicles/${Uri.encodeComponent(id)}');
    final vehicle = payload['vehicle'];
    if (vehicle is! Map<String, dynamic>) {
      throw const FormatException(
        'The server returned invalid vehicle details.',
      );
    }
    return VehicleDetail.fromJson(
      vehicle,
      resolveImageUrl: (value) => resolveVehicleImageUrl(_client, value),
    );
  }
}
