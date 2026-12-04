import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/vehicle_details/data/vehicle_details_repository.dart';
import 'package:rental_car/features/vehicle_details/models/vehicle_detail.dart';
import 'package:rental_car/features/vehicle_details/presentation/screens/vehicle_details_screen.dart';
import 'package:rental_car/core/widgets/custom_confirmation_dialog.dart';

void main() {
  testWidgets('hides deletion for roles that cannot delete vehicles', (
    tester,
  ) async {
    apiClient.setAccessToken(_tokenWithRoles(['OPERATOR']));
    await _pumpDetails(tester, _DeleteRepository());

    expect(find.byKey(const Key('delete-vehicle')), findsNothing);
  });

  testWidgets('canceling the delete confirmation does nothing', (tester) async {
    apiClient.setAccessToken(_tokenWithRoles(['ADMIN']));
    final repository = _DeleteRepository();
    await _pumpDetails(tester, repository);

    await tester.tap(find.byKey(const Key('delete-vehicle')));
    await tester.pumpAndSettle();
    expect(find.text('Delete this car?'), findsOneWidget);
    expect(
      find.textContaining('Delete Toyota Camry? Cars without linked history'),
      findsOneWidget,
    );
    expect(_dialogButton('Delete'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(repository.deleteCalls, 0);
  });

  testWidgets('delete confirmation explains the conditional archive', (
    tester,
  ) async {
    apiClient.setAccessToken(_tokenWithRoles(['ADMIN']));
    final repository = _DeleteRepository();
    await _pumpDetails(tester, repository);

    await tester.tap(find.byKey(const Key('delete-vehicle')));
    await tester.pumpAndSettle();

    expect(find.text('Delete this car?'), findsOneWidget);
    expect(
      find.textContaining(
        'Cars without linked history are permanently deleted.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Cars with booking, rental, maintenance, or damage history are marked ARCHIVED instead.',
      ),
      findsOneWidget,
    );
    expect(_dialogButton('Delete'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('confirming deletion calls the repository exactly once', (
    tester,
  ) async {
    apiClient.setAccessToken(_tokenWithRoles(['FLEET_MANAGER']));
    final repository = _DeleteRepository()
      ..deleteError = const VehicleDeletionException(
        VehicleDeletionFailure.blocked,
        'Vehicle has linked records.',
      );
    await _pumpDetails(tester, repository);

    await tester.tap(find.byKey(const Key('delete-vehicle')));
    await tester.pumpAndSettle();
    await tester.tap(_dialogButton('Delete'));
    await tester.pumpAndSettle();

    expect(repository.deleteCalls, 1);
    expect(find.text('Vehicle has linked records.'), findsOneWidget);
  });

  testWidgets('double-tapping delete still calls the repository once', (
    tester,
  ) async {
    apiClient.setAccessToken(_tokenWithRoles(['SUPER_ADMIN']));
    final repository = _DeleteRepository()
      ..deleteCompleter = Completer<VehicleDeletionResult>();
    await _pumpDetails(tester, repository);

    final deleteButton = find.byKey(const Key('delete-vehicle'));
    await tester.tap(deleteButton);
    await tester.tap(deleteButton, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Delete this car?'), findsOneWidget);

    await tester.tap(_dialogButton('Delete'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
      isNull,
    );
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton).first).onPressed,
      isNull,
    );
    await tester.tap(deleteButton, warnIfMissed: false);
    await tester.pump();
    expect(repository.deleteCalls, 1);

    repository.deleteCompleter!.completeError(
      const VehicleDeletionException(
        VehicleDeletionFailure.blocked,
        'Vehicle has linked records.',
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.deleteCalls, 1);
  });
}

Future<void> _pumpDetails(
  WidgetTester tester,
  _DeleteRepository repository,
) async {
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
}

String _tokenWithRoles(List<String> roles) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'roles': roles})))
      .replaceAll('=', '');
  return 'e30.$payload.signature';
}

Finder _dialogButton(String label) => find.descendant(
  of: find.byType(CustomConfirmationDialog),
  matching: find.text(label),
);

class _DeleteRepository implements VehicleDetailsRepository {
  int deleteCalls = 0;
  VehicleDeletionException? deleteError;
  Completer<VehicleDeletionResult>? deleteCompleter;

  @override
  Future<VehicleDetail> fetchVehicleById(String id) async =>
      const VehicleDetail(
        id: 'car-1',
        brand: 'Toyota',
        model: 'Camry',
        year: 2023,
        registrationNumber: 'ABC-1234',
        category: null,
        dailyRate: 45,
        status: 'AVAILABLE',
        fuelType: null,
        doors: 4,
        seats: 5,
        mileage: 15000,
        transmission: 'AUTOMATIC',
        color: 'White',
        notes: null,
        isPublicCatalog: true,
        photos: [],
      );

  @override
  Future<VehicleDeletionResult> deleteVehicle(String id) {
    deleteCalls++;
    final completer = deleteCompleter;
    if (completer != null) return completer.future;
    final error = deleteError;
    if (error != null) return Future.error(error);
    return Future.value(
      const VehicleDeletionResult(
        archived: false,
        message: 'Vehicle deleted permanently',
      ),
    );
  }
}
