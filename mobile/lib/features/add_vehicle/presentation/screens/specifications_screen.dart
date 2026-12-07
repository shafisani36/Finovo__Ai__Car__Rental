import 'package:material_ui/material_ui.dart';
import 'package:rental_car/core/widgets/choice_row.dart';
import 'package:rental_car/core/widgets/app_dropdown_field.dart';
import 'package:rental_car/core/widgets/app_field_label.dart';
import 'package:rental_car/core/widgets/app_text_field.dart';
import 'package:rental_car/features/add_vehicle/models/add_vehicle_draft.dart';
import 'package:rental_car/features/add_vehicle/models/edit_vehicle_payload.dart';
import 'package:rental_car/features/add_vehicle/presentation/widgets/form_card.dart';

import '../../../../app/theme/app_colors.dart';
import '../widgets/add_vehicle_scaffold.dart';
import 'pricing_screen.dart';

class SpecificationsScreen extends StatefulWidget {
  const SpecificationsScreen({super.key, required this.draft});

  final AddVehicleDraft draft;

  @override
  State<SpecificationsScreen> createState() => _SpecificationsScreenState();
}

class _SpecificationsScreenState extends State<SpecificationsScreen> {
  static const _colors = [
    'Black',
    'White',
    'Silver',
    'Gray',
    'Red',
    'Blue',
    'Green',
    'Yellow',
    'Orange',
    'Brown',
    'Beige',
    'Gold',
    'Purple',
    'Other',
  ];

  final _formKey = GlobalKey<FormState>();
  late final _colorController = TextEditingController(text: widget.draft.color);
  late final _mileageController = TextEditingController(
    text: widget.draft.mileage,
  );
  late String _transmission = widget.draft.transmission;
  late String _fuelType = widget.draft.fuelType;
  late int _seats = widget.draft.seats;
  late int _doors = widget.draft.doors;

  @override
  void dispose() {
    _colorController.dispose();
    _mileageController.dispose();
    super.dispose();
  }

  void _onContinue() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    _saveDraft();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PricingScreen(draft: widget.draft)),
    );
  }

  void _saveDraft() {
    widget.draft
      ..transmission = _transmission
      ..fuelType = _fuelType
      ..seats = _seats
      ..doors = _doors
      ..color = cleanVehicleColor(_colorController.text)
      ..mileage = _mileageController.text.trim();
  }

  void _goBack() {
    _saveDraft();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AddVehicleScaffold(
      title: 'Specifications',
      step: 2,
      onBack: _goBack,
      onSystemPop: _saveDraft,
      primaryLabel: 'Continue to Pricing',
      onPrimary: _onContinue,
      child: Form(
        key: _formKey,
        child: FormCard(
          title: 'Specifications',
          subtitle: 'Technical details and features',
          icon: Icons.settings_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppFieldLabel('Transmission', required: true),
              ChoiceRow(
                labels: const ['Automatic', 'Manual'],
                selected: _transmission == 'AUTOMATIC' ? 0 : 1,
                onSelect: (index) => setState(() {
                  _transmission = index == 0 ? 'AUTOMATIC' : 'MANUAL';
                  if (widget.draft.isEdit) {
                    widget.draft.transmission = _transmission;
                  }
                  _markChanged();
                }),
              ),
              const SizedBox(height: 12),
              const AppFieldLabel('Fuel Type', required: true),
              ChoiceRow(
                labels: const ['Petrol', 'Diesel', 'Hybrid', 'Electric'],
                selected: [
                  'PETROL',
                  'DIESEL',
                  'HYBRID',
                  'ELECTRIC',
                ].indexOf(_fuelType),
                onSelect: (index) => setState(() {
                  _fuelType = ['PETROL', 'DIESEL', 'HYBRID', 'ELECTRIC'][index];
                  if (widget.draft.isEdit) {
                    widget.draft.fuelType = _fuelType;
                  }
                  _markChanged();
                }),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Counter(
                      label: 'Seats',
                      value: _seats,
                      minimum: 1,
                      maximum: 20,
                      onChanged: (value) => setState(() {
                        _seats = value;
                        if (widget.draft.isEdit) {
                          widget.draft.seats = value;
                        }
                        _markChanged();
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Counter(
                      label: 'Doors',
                      value: _doors,
                      minimum: 1,
                      maximum: 10,
                      onChanged: (value) => setState(() {
                        _doors = value;
                        if (widget.draft.isEdit) {
                          widget.draft.doors = value;
                        }
                        _markChanged();
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppDropdownField(
                label: "Color",
                required: false,
                hint: "Select Color",
                items: _colors,
                value: _colors.contains(_colorController.text)
                    ? _colorController.text
                    : null,
                onChanged: (value) => setState(() {
                  _colorController.text = value ?? '';
                  if (widget.draft.isEdit) {
                    widget.draft.color = cleanVehicleColor(value ?? '');
                  }
                  _markChanged();
                }),
              ),
              const SizedBox(height: 12),
              AppTextField(
                hint: "e.g. 15000",
                label: "Mileage",
                helperText: "Max 50 chars",
                required: true,
                controller: _mileageController,
                keyboardType: .numberWithOptions(decimal: true),
                textInputAction: .done,
                maxLength: 50,
                onChanged: (value) {
                  if (widget.draft.isEdit) widget.draft.mileage = value;
                  _markChanged();
                },
                validator: (value) {
                  final mileage = int.tryParse(value?.trim() ?? '');

                  if (mileage == null || mileage < 0) {
                    return 'Enter a whole number greater than or equal to 0';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _markChanged() {
    if (widget.draft.isEdit) widget.draft.hasUnsavedChanges = true;
  }
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.label,
    required this.value,
    required this.minimum,
    required this.maximum,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int minimum;
  final int maximum;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(label, required: true),
        Container(
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xffe1e1e5)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                tooltip: 'Decrease $label',
                onPressed: value > minimum ? () => onChanged(value - 1) : null,
                icon: const Icon(Icons.remove, size: 16),
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
              ),
              Text('$value'),
              IconButton(
                tooltip: 'Increase $label',
                onPressed: value < maximum ? () => onChanged(value + 1) : null,
                icon: const Icon(Icons.add, size: 16),
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
