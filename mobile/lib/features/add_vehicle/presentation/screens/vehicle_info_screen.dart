import 'package:material_ui/material_ui.dart';
import 'package:rental_car/features/add_vehicle/data/add_vehicle_repository.dart';
import 'package:rental_car/features/add_vehicle/models/add_vehicle_draft.dart';
import 'package:rental_car/core/widgets/app_dropdown_field.dart';
import 'package:rental_car/core/widgets/app_text_field.dart';
import 'package:rental_car/features/add_vehicle/presentation/widgets/form_card.dart';

import '../widgets/add_vehicle_scaffold.dart';
import 'specifications_screen.dart';

class VehicleInfoScreen extends StatefulWidget {
  const VehicleInfoScreen({super.key, required this.draft});

  final AddVehicleDraft draft;

  @override
  State<VehicleInfoScreen> createState() => _VehicleInfoScreenState();
}

class _VehicleInfoScreenState extends State<VehicleInfoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _modelController = TextEditingController();
  final _registrationController = TextEditingController();
  final _repository = AddVehicleRepository();

  static const _brands = ['Toyota', 'Honda', 'Suzuki', 'Hyundai', 'Kia'];
  late final List<int> _years = List.generate(
    DateTime.now().year + 2 - 1970,
    (i) => DateTime.now().year + 1 - i,
  );

  late String? _brand = widget.draft.brand;
  late int _year = widget.draft.year;
  late Future<List<VehicleCategory>> _categories;
  bool _isLoadingCategories = true;
  bool _confirmingDiscard = false;

  @override
  void initState() {
    super.initState();
    _modelController.text = widget.draft.model;
    _registrationController.text = widget.draft.registrationNumber;
    _categories = _requestCategories();
  }

  Future<List<VehicleCategory>> _requestCategories() {
    return _repository.getCategories().whenComplete(() {
      if (!mounted) return;
      setState(() => _isLoadingCategories = false);
    });
  }

  void _retryCategories() {
    setState(() {
      _isLoadingCategories = true;
      _categories = _requestCategories();
    });
  }

  @override
  void dispose() {
    widget.draft.discardPermission.dispose();
    _modelController.dispose();
    _registrationController.dispose();
    super.dispose();
  }

  void _onContinue() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    widget.draft
      ..brand = _brand
      ..model = _modelController.text.trim()
      ..year = _year
      ..registrationNumber = _registrationController.text.trim();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SpecificationsScreen(draft: widget.draft),
      ),
    );
  }

  Future<void> _confirmDiscard() async {
    if (_confirmingDiscard) return;
    if (!_hasEnteredData || widget.draft.discardConfirmed) {
      Navigator.of(context).pop();
      return;
    }

    _confirmingDiscard = true;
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
    _confirmingDiscard = false;
    if (discard == true && mounted) {
      _allowDiscard();
    }
  }

  bool get _hasEnteredData {
    if (widget.draft.isEdit) return widget.draft.hasUnsavedChanges;
    return _brand != null ||
        widget.draft.category != null ||
        _modelController.text.trim().isNotEmpty ||
        _registrationController.text.trim().isNotEmpty ||
        _year != widget.draft.year;
  }

  void _allowDiscard() {
    widget.draft.discardConfirmed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.draft.discardPermission,
      builder: (context, discardAllowed, _) {
        return AddVehicleScaffold(
          title: 'Vehicle Info',
          step: 1,
          canPop: !_hasEnteredData || discardAllowed,
          onBack: _confirmDiscard,
          primaryLabel: _isLoadingCategories
              ? 'Loading categories...'
              : 'Continue to Specifications',
          onPrimary: _onContinue,
          isSubmitting: _isLoadingCategories,
          child: FormCard(
            title: 'Identification',
            subtitle: 'Basic information about the vehicle',
            icon: Icons.article_outlined,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppDropdownField<String>(
                    label: 'Brand',
                    required: true,
                    hint: 'Select brand',
                    items: _brand != null && !_brands.contains(_brand)
                        ? [..._brands, _brand!]
                        : _brands,
                    value: _brand,
                    onChanged: (v) => setState(() {
                      _brand = v;
                      if (widget.draft.isEdit) {
                        widget.draft.brand = v;
                        widget.draft.hasUnsavedChanges = true;
                      }
                    }),
                  ),
                  const SizedBox(height: 12),
                  FutureBuilder<List<VehicleCategory>>(
                    future: _categories,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Could not load vehicle categories.',
                              style: TextStyle(color: Colors.red.shade700),
                            ),
                            TextButton(
                              onPressed: _retryCategories,
                              child: const Text('Try again'),
                            ),
                          ],
                        );
                      }
                      final categories =
                          snapshot.data ?? const <VehicleCategory>[];
                      final selected = categories
                          .where(
                            (category) =>
                                category.id == widget.draft.category?.id,
                          )
                          .firstOrNull;
                      return AppDropdownField<VehicleCategory>(
                        label: 'Category',
                        required: true,
                        hint:
                            snapshot.connectionState == ConnectionState.waiting
                            ? 'Loading categories...'
                            : 'Select category',
                        items: categories,
                        value: selected,
                        itemLabel: (category) => category.name,
                        enabled:
                            snapshot.connectionState == ConnectionState.done,
                        onChanged: (value) => setState(() {
                          widget.draft.category = value;
                          if (widget.draft.isEdit) {
                            widget.draft.hasUnsavedChanges = true;
                          }
                        }),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Model',
                    required: true,
                    hint: 'e.g. Corolla',
                    maxLength: 100,
                    controller: _modelController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {
                      if (widget.draft.isEdit) {
                        widget.draft.model = _modelController.text;
                        widget.draft.hasUnsavedChanges = true;
                      }
                    }),
                    validator: (value) {
                      final model = value?.trim() ?? '';
                      if (model.isEmpty) return 'Model is required';
                      if (model.length > 64) {
                        return 'Model must be 64 characters or fewer';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  AppDropdownField<int>(
                    label: 'Year',
                    required: true,
                    items: _years,
                    value: _year,
                    onChanged: (v) => setState(() {
                      _year = v ?? _year;
                      if (widget.draft.isEdit) {
                        widget.draft.year = _year;
                        widget.draft.hasUnsavedChanges = true;
                      }
                    }),
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Registration Number',
                    required: true,
                    hint: 'e.g. ABC-1234',
                    maxLength: 50,
                    controller: _registrationController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {
                      if (widget.draft.isEdit) {
                        widget.draft.registrationNumber =
                            _registrationController.text;
                        widget.draft.hasUnsavedChanges = true;
                      }
                    }),
                    validator: (value) {
                      final registration = value?.trim() ?? '';
                      if (registration.isEmpty) {
                        return 'Registration number is required';
                      }
                      if (registration.length > 32) {
                        return 'Registration number must be 32 characters or fewer';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
