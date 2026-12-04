import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:rental_car/app/theme/app_theme.dart';
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/add_vehicle/data/add_vehicle_repository.dart';
import 'package:rental_car/features/auth/presentation/staff_login_screen.dart';
import 'package:rental_car/features/home/data/home_fleet_repository.dart';
import 'package:rental_car/features/home/models/vehicle_list_item.dart';
import 'package:rental_car/features/home/models/vehicle_stats.dart';
import 'package:rental_car/features/home/presentation/screens/home_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cancel keeps the user signed in on the same screen', (
    tester,
  ) async {
    final transport = _FakeHttpClient((request) async => _response(request));
    final sessionStorage = _MemorySessionStorage();
    final client = await _signedInClient(transport, sessionStorage);

    await _pumpHome(tester, client);
    await _openSignOutDialog(tester);

    expect(find.text('Sign out?'), findsOneWidget);
    expect(
      find.text('You will need to sign in again to manage your fleet.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(StaffLoginScreen), findsNothing);
    expect(client.hasSession, isTrue);
    expect(sessionStorage.values, contains('finovo_session_cookies'));
    expect(transport.requests, hasLength(1));
  });

  testWidgets('confirm clears session and replaces the whole stack', (
    tester,
  ) async {
    final requests = <http.BaseRequest>[];
    final transport = _FakeHttpClient((request) async {
      requests.add(request);
      return _response(request);
    });
    final sessionStorage = _MemorySessionStorage();
    final client = await _signedInClient(transport, sessionStorage);
    final navigatorKey = GlobalKey<NavigatorState>();

    await _pumpHome(tester, client, navigatorKey: navigatorKey);
    await _openSignOutDialog(tester);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(find.byType(StaffLoginScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(navigatorKey.currentState!.canPop(), isFalse);
    expect(client.hasSession, isFalse);
    expect(sessionStorage.values, isEmpty);
    expect(requests, hasLength(2));
    expect(requests.last.method, 'POST');
    expect(requests.last.url.path, '/api/v1/auth/logout');
    expect(
      requests.last.headers['cookie'],
      'finovo_session=session-cookie; finovo_refresh=refresh-cookie',
    );
  });

  testWidgets('local sign-out completes when backend logout throws', (
    tester,
  ) async {
    final transport = _FakeHttpClient((request) async {
      if (request.url.path.endsWith('/auth/logout')) {
        throw http.ClientException('offline', request.url);
      }
      return _response(
        request,
        headers: {
          'set-cookie':
              'finovo_session=session-cookie; Path=/, '
              'finovo_refresh=refresh-cookie; Path=/',
        },
      );
    });
    final sessionStorage = _MemorySessionStorage();
    final client = await _signedInClient(transport, sessionStorage);
    final navigatorKey = GlobalKey<NavigatorState>();

    await _pumpHome(tester, client, navigatorKey: navigatorKey);
    await _openSignOutDialog(tester);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(find.byType(StaffLoginScreen), findsOneWidget);
    expect(navigatorKey.currentState!.canPop(), isFalse);
    expect(client.hasSession, isFalse);
    expect(sessionStorage.values, isEmpty);
  });
}

Future<ApiClient> _signedInClient(
  _FakeHttpClient transport,
  _MemorySessionStorage sessionStorage,
) async {
  final client = ApiClient(
    client: transport,
    baseUri: Uri.parse('https://api.example.test/api/v1'),
    sessionStorage: sessionStorage,
  );
  await client.get('/seed');
  client.setAccessToken('access-token');
  await client.persistSession();
  return client;
}

Future<void> _pumpHome(
  WidgetTester tester,
  ApiClient client, {
  GlobalKey<NavigatorState>? navigatorKey,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      navigatorKey: navigatorKey,
      home: HomeScreen(client: client, repository: _EmptyFleetRepository()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openSignOutDialog(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.menu));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Log out'));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pumpAndSettle();
}

http.StreamedResponse _response(
  http.BaseRequest request, {
  Map<String, String>? headers,
}) => http.StreamedResponse(
  Stream<List<int>>.value(utf8.encode('{}')),
  200,
  request: request,
  headers:
      headers ??
      {
        'content-type': 'application/json',
        'set-cookie':
            'finovo_session=session-cookie; Path=/, '
            'finovo_refresh=refresh-cookie; Path=/',
      },
);

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requests.add(request);
    return handler(request);
  }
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

class _EmptyFleetRepository implements HomeFleetRepository {
  @override
  Future<List<VehicleCategory>> fetchCategories() async => const [];

  @override
  Future<VehicleStats> fetchVehicleStats() async =>
      const VehicleStats(total: 0, available: 0, rented: 0, maintenance: 0);

  @override
  Future<VehicleListPage> fetchVehicles({
    required int page,
    required int limit,
    String? search,
    String? categoryId,
    String? status,
  }) async => VehicleListPage(
    vehicles: const <VehicleListItem>[],
    pagination: VehiclePagination(
      page: page,
      limit: limit,
      total: 0,
      totalPages: 0,
    ),
  );
}
