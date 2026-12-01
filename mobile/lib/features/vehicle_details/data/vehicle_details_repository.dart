import '../../../core/network/api_client.dart';
import '../../home/data/home_fleet_repository.dart';
import '../models/vehicle_detail.dart';

abstract interface class VehicleDetailsRepository {
  Future<VehicleDetail> fetchVehicleById(String id);
}

class ApiVehicleDetailsRepository implements VehicleDetailsRepository {
  ApiVehicleDetailsRepository({ApiClient? client})
    : _client = client ?? apiClient;

  final ApiClient _client;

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
