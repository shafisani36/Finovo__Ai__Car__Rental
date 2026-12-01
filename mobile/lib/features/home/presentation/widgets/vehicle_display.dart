import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_theme.dart';

class VehicleStatusChip extends StatelessWidget {
  const VehicleStatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final appearance = switch (status) {
      'AVAILABLE' => (
        'Available',
        const Color(0xff16845b),
        const Color(0xffe6f7ef),
      ),
      'RENTED' => ('Rented', const Color(0xff2563eb), const Color(0xffe7eeff)),
      'MAINTENANCE' => (
        'Maintenance',
        const Color(0xffd97706),
        const Color(0xfffff3df),
      ),
      'RESERVED' => (
        'Reserved',
        const Color(0xff2563eb),
        const Color(0xffe7eeff),
      ),
      _ => (status, AppColors.textSecondary, const Color(0xfff2f1f5)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: appearance.$3,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        appearance.$1,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.subtitle3.copyWith(
          fontSize: 10,
          color: appearance.$2,
        ),
      ),
    );
  }
}

String formatVehicleRate(double rate, {bool fixedDecimals = false}) {
  if (fixedDecimals) return rate.toStringAsFixed(2);
  return rate == rate.roundToDouble()
      ? rate.toStringAsFixed(0)
      : rate.toStringAsFixed(2);
}
