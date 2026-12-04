import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/widgets/custom_confirmation_dialog.dart';
import '../data/vehicle_details_repository.dart';

enum VehicleDeletionOutcome { deleted, archived, alreadyDeleted }

String vehicleDeletionSuccessMessage(VehicleDeletionOutcome outcome) =>
    switch (outcome) {
      VehicleDeletionOutcome.deleted => 'Car deleted.',
      VehicleDeletionOutcome.archived =>
        'Car archived to protect its historical records.',
      VehicleDeletionOutcome.alreadyDeleted =>
        'This car was already deleted. The list has been refreshed.',
    };

class VehicleDeletionRequest {
  const VehicleDeletionRequest({
    required this.id,
    required this.brand,
    required this.model,
    required this.registrationNumber,
    required this.status,
  });

  final String id;
  final String brand;
  final String model;
  final String? registrationNumber;
  final String? status;
}

class VehicleDeletionFlow {
  bool _active = false;
  bool _deleting = false;

  bool get isActive => _active;
  bool get isDeleting => _deleting;

  Future<VehicleDeletionOutcome?> run(
    BuildContext context, {
    required VehicleDeletionRequest vehicle,
    required VehicleDetailsRepository repository,
    required FutureOr<void> Function(VehicleDeletionOutcome) onSuccess,
    required FutureOr<void> Function() onUnauthorized,
    required VoidCallback onChanged,
    bool showRentedWarning = false,
    String confirmationTitle = 'Delete or archive car?',
    String? confirmationMessage,
    String confirmationLabel = 'Delete car',
  }) async {
    if (_active || !apiClient.canDeleteVehicles) return null;

    _active = true;
    onChanged();
    try {
      final registrationNumber = vehicle.registrationNumber?.trim();
      final rentedWarning = showRentedWarning && vehicle.status == 'RENTED'
          ? '\n\nWarning: This car is currently marked RENTED. Check its '
                'active rental before deleting.'
          : '';
      final message =
          confirmationMessage ??
          'Delete ${vehicle.brand} ${vehicle.model} (registration '
              '${registrationNumber == null || registrationNumber.isEmpty ? '—' : registrationNumber})? '
              'Cars with booking, rental, maintenance, or damage history are '
              'archived instead of permanently deleted.';
      final confirmed = await showCustomConfirmationDialog(
        context,
        title: confirmationTitle,
        message: '$message$rentedWarning',
        confirmLabel: confirmationLabel,
        isDestructive: true,
        icon: Icons.delete_outline,
      );
      if (!context.mounted) return null;
      if (!confirmed) return null;

      _deleting = true;
      onChanged();
      final result = await repository.deleteVehicle(vehicle.id);
      if (!context.mounted) return null;

      final outcome = result.archived
          ? VehicleDeletionOutcome.archived
          : VehicleDeletionOutcome.deleted;
      await onSuccess(outcome);
      if (!context.mounted) return null;
      return outcome;
    } on VehicleDeletionException catch (error) {
      if (!context.mounted) return null;
      switch (error.kind) {
        case VehicleDeletionFailure.notFound:
          await onSuccess(VehicleDeletionOutcome.alreadyDeleted);
          if (!context.mounted) return null;
          return VehicleDeletionOutcome.alreadyDeleted;
        case VehicleDeletionFailure.blocked:
          _showError(context, error.message);
        case VehicleDeletionFailure.forbidden:
          _showError(context, "You don't have permission to delete this car.");
        case VehicleDeletionFailure.unauthorized:
          _showError(context, 'Your staff session expired. Sign in again.');
          await onUnauthorized();
          if (!context.mounted) return null;
        case VehicleDeletionFailure.network:
          _showError(
            context,
            error.message,
            onRetry: () => unawaited(
              run(
                context,
                vehicle: vehicle,
                repository: repository,
                onSuccess: onSuccess,
                onUnauthorized: onUnauthorized,
                onChanged: onChanged,
                showRentedWarning: showRentedWarning,
                confirmationTitle: confirmationTitle,
                confirmationMessage: confirmationMessage,
                confirmationLabel: confirmationLabel,
              ),
            ),
          );
        case VehicleDeletionFailure.other:
          _showError(context, error.message);
      }
      return null;
    } on FormatException catch (error) {
      if (!context.mounted) return null;
      _showError(context, error.message);
      return null;
    } finally {
      _active = false;
      _deleting = false;
      if (context.mounted) onChanged();
    }
  }

  void _showError(
    BuildContext context,
    String message, {
    VoidCallback? onRetry,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: onRetry == null
            ? null
            : SnackBarAction(label: 'Retry', onPressed: onRetry),
      ),
    );
  }
}
