import 'package:material_ui/material_ui.dart';
import 'package:rental_car/app/theme/app_colors.dart';
import 'package:rental_car/app/theme/app_text_theme.dart';
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/core/widgets/custom_confirmation_dialog.dart';
import 'package:rental_car/features/add_vehicle/data/add_vehicle_repository.dart';
import 'package:rental_car/features/add_vehicle/models/add_vehicle_draft.dart';
import 'package:rental_car/features/add_vehicle/models/edit_vehicle_payload.dart';
import 'package:rental_car/features/add_vehicle/presentation/widgets/form_card.dart';
import 'package:rental_car/features/auth/presentation/staff_login_screen.dart';

import '../widgets/add_vehicle_scaffold.dart';

class ReviewPublishScreen extends StatefulWidget {
  const ReviewPublishScreen({
    super.key,
    required this.draft,
    this.client,
    this.repository,
  });

  final AddVehicleDraft draft;
  final ApiClient? client;
  final AddVehicleRepository? repository;

  @override
  State<ReviewPublishScreen> createState() => _ReviewPublishScreenState();
}

class _ReviewPublishScreenState extends State<ReviewPublishScreen> {
  late final ApiClient _client = widget.client ?? apiClient;
  late final AddVehicleRepository _repository =
      widget.repository ?? AddVehicleRepository(client: _client);
  bool _isSubmitting = false;
  bool _confirmAccountBeforeRetry = false;

  Future<void> _publish() async {
    if (_isSubmitting) return;
    if (!_client.hasSession) {
      _showSessionExpiredBanner();
      return;
    }

    if (_confirmAccountBeforeRetry) {
      final confirmed = await showCustomConfirmationDialog(
        context,
        title: 'Confirm staff account',
        message:
            'The signed-in account may be different. Continue with this '
            'existing vehicle draft and its photos?',
        confirmLabel: 'Continue with draft',
      );
      if (!mounted || !confirmed) return;
      _confirmAccountBeforeRetry = false;
    }

    setState(() => _isSubmitting = true);
    try {
      final draft = widget.draft;
      final category = draft.category;
      if (category == null) {
        throw const ApiException(
          'Select a vehicle category before publishing.',
        );
      }
      final brand = draft.brand;
      if (brand == null || brand.isEmpty) {
        throw const ApiException('Select a vehicle brand before publishing.');
      }
      final response = draft.isEdit
          ? await _repository.updateVehicle(
              draft.vehicleId ??
                  (throw const ApiException('The vehicle id is missing.')),
              buildEditVehiclePayload(draft),
            )
          : await _createVehicle(draft, brand, category.id);
      if (!mounted || response == null) return;
      if (response['success'] != true || response['vehicle'] is! Map) {
        throw const ApiException(
          'The server did not confirm the vehicle save.',
        );
      }

      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      final flowRoute = draft.isEdit
          ? editVehicleFlowRouteName
          : addVehicleFlowRouteName;
      if (draft.isEdit) {
        draft.discardConfirmed = true;
        navigator.popUntil((route) => route.settings.name == flowRoute);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          navigator.pop(true);
        });
      } else {
        navigator.popUntil((route) => route.settings.name == flowRoute);
        navigator.pop(true);
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            draft.isEdit
                ? 'Vehicle changes saved successfully.'
                : 'Vehicle published successfully.',
          ),
          backgroundColor: const Color(0xff198754),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 401 || !_client.hasSession) {
        _showSessionExpiredBanner();
      } else {
        _showMessage(error.message);
      }
    } on FormatException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<Map<String, dynamic>?> _createVehicle(
    AddVehicleDraft draft,
    String brand,
    String categoryId,
  ) async {
    final uploadedPhotos = draft.uploadedPhotos ??= await _repository
        .uploadPhotos(draft.photos);
    if (!mounted) return null;
    final weeklyRate = draft.weeklyRate.trim().isEmpty
        ? null
        : double.parse(draft.weeklyRate.trim());
    final monthlyRate = draft.monthlyRate.trim().isEmpty
        ? null
        : double.parse(draft.monthlyRate.trim());
    return _repository.createVehicle(
      brand: brand.trim(),
      model: draft.model.trim(),
      year: draft.year,
      registrationNumber: draft.registrationNumber.trim(),
      categoryId: categoryId,
      transmission: draft.transmission,
      fuelType: draft.fuelType,
      seats: draft.seats,
      doors: draft.doors,
      mileage: int.parse(draft.mileage.trim()),
      color: draft.color.trim().isEmpty ? null : draft.color.trim(),
      dailyRate: double.parse(draft.dailyRate.trim()),
      weeklyRate: weeklyRate,
      monthlyRate: monthlyRate,
      pricingMethod: draft.availableFor == 'Monthly' ? 'monthly' : 'daily',
      status: draft.status,
      isPublicCatalog: draft.isPublicCatalog,
      notes: draft.notes.trim().isEmpty ? null : draft.notes.trim(),
      photos: uploadedPhotos,
    );
  }

  Future<void> _openSignIn() async {
    ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
    final signedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            StaffLoginScreen(continueToAddVehicle: false, client: _client),
      ),
    );
    if (!mounted) return;
    if (signedIn == true && _client.hasSession) {
      _confirmAccountBeforeRetry = true;
    }
  }

  Future<void> _cancel() async {
    final draft = widget.draft;
    if (!draft.isEdit) {
      Navigator.popUntil(context, (route) => route.isFirst);
      return;
    }
    if (!draft.hasUnsavedChanges) {
      draft.discardConfirmed = true;
      final navigator = Navigator.of(context);
      navigator.popUntil(
        (route) => route.settings.name == editVehicleFlowRouteName,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        navigator.pop();
      });
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your unsaved vehicle changes will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (!mounted || discard != true) return;
    draft.discardConfirmed = true;
    final navigator = Navigator.of(context);
    navigator.popUntil(
      (route) => route.settings.name == editVehicleFlowRouteName,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigator.pop();
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
    );
  }

  void _showSessionExpiredBanner() {
    final messenger = ScaffoldMessenger.of(context)
      ..hideCurrentMaterialBanner();
    messenger.showMaterialBanner(
      MaterialBanner(
        content: Text(
          widget.draft.isEdit
              ? 'Your staff session expired. Sign in to save your changes.'
              : 'Your staff session expired. Sign in to publish this vehicle.',
        ),
        actions: [
          TextButton(onPressed: _openSignIn, child: const Text('Sign in')),
        ],
      ),
    );
  }

  String _rate(String value) => value.isEmpty ? '—' : value;

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final photoBytes = draft.primaryPhotoBytes;
    final photoUrl = draft.primaryPhotoUrl;
    return AddVehicleScaffold(
      title: draft.isEdit ? 'Review & Save' : 'Review & Publish',
      step: 5,
      canPop: !_isSubmitting,
      backButtonEnabled: !_isSubmitting,
      onBack: () => Navigator.of(context).pop(),
      primaryLabel: _isSubmitting
          ? (draft.isEdit ? 'Saving...' : 'Publishing...')
          : (draft.isEdit ? 'Save Changes' : 'Save & Publish Car'),
      onPrimary: _publish,
      isSubmitting: _isSubmitting,
      secondaryLabel: 'Cancel',
      onSecondary: _cancel,
      child: Column(
        children: [
          FormCard(
            title: "Live Catalog Preview",
            subtitle: "Please preview before publishing",
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Color(0xffEDEDEF),
              ),
              child: Padding(
                padding: const .all(8.0),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: photoBytes != null
                          ? Image.memory(
                              photoBytes,
                              width: 74,
                              height: 70,
                              fit: BoxFit.cover,
                            )
                          : photoUrl != null
                          ? Image.network(
                              photoUrl,
                              width: 74,
                              height: 70,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.broken_image_outlined),
                            )
                          : Container(
                              width: 74,
                              height: 70,
                              color: AppColors.primary10,
                              child: const Icon(
                                Icons.directions_car,
                                size: 38,
                                color: AppColors.gray,
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${draft.brand ?? ''} ${draft.model} (${draft.year})',
                            style: AppTextStyles.heading6,
                          ),
                          Text(
                            draft.category?.name ?? '',
                            style: AppTextStyles.subtitle3,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${_rate(draft.dailyRate)} / day',
                            style: AppTextStyles.subtitle3.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          FormCard(
            title: 'Vehicle Summary',
            subtitle: 'Please verify all specifications',
            icon: Icons.checklist_outlined,
            child: Column(
              children: [
                _summaryRow(
                  'Vehicle',
                  '${draft.brand ?? ''} ${draft.model} (${draft.year})',
                ),
                _summaryRow(
                  'Specs',
                  '${_transmissionLabel(draft.transmission)} · '
                      '${_fuelLabel(draft.fuelType)} · ${draft.seats} seats · '
                      '${draft.doors} doors',
                ),
                _summaryRow(
                  'Pricing',
                  '${_rate(draft.dailyRate)}/day · '
                      '${_rate(draft.weeklyRate)}/week · '
                      '${_rate(draft.monthlyRate)}/month',
                ),
                _summaryRow('Registration', draft.registrationNumber),
                _summaryRow('Category', draft.category?.name ?? '—'),
                _summaryRow('Color', draft.color.isEmpty ? '—' : draft.color),
                _summaryRow('Mileage', draft.mileage),
                _summaryRow('Photos', '${draft.totalPhotoCount}'),
                _summaryRow(
                  'Notes',
                  draft.notes.trim().isEmpty ? '—' : draft.notes.trim(),
                ),
                _summaryRow('Status', _statusLabel(draft.status)),
                _summaryRow(
                  'Available For',
                  draft.availableFor.replaceAll(',', ' · '),
                ),
                _summaryRow(
                  'Public Catalog',
                  draft.isPublicCatalog ? 'Shown' : 'Hidden',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _transmissionLabel(String value) =>
      value == 'AUTOMATIC' ? 'Automatic' : 'Manual';

  String _fuelLabel(String value) => switch (value) {
    'DIESEL' => 'Diesel',
    'HYBRID' => 'Hybrid',
    'ELECTRIC' => 'Electric',
    _ => 'Petrol',
  };

  String _statusLabel(String value) => switch (value) {
    'RENTED' => 'Rented',
    'MAINTENANCE' => 'Maintenance',
    _ => 'Available',
  };

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(
            label,
            style: AppTextStyles.subtitle3.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTextStyles.subtitle3,
            ),
          ),
        ],
      ),
    );
  }
}
