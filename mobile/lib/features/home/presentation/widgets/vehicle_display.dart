import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_theme.dart';

class VehicleStatusAppearance {
  const VehicleStatusAppearance({
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    required this.accentColor,
  });

  final String label;
  final Color foregroundColor;
  final Color backgroundColor;
  final Color accentColor;
}

VehicleStatusAppearance vehicleStatusAppearance(String status) =>
    switch (status) {
      'AVAILABLE' => const VehicleStatusAppearance(
        label: 'Available',
        foregroundColor: Color(0xff16845b),
        backgroundColor: Color(0xffe6f7ef),
        accentColor: Color(0xff16845b),
      ),
      'RENTED' => const VehicleStatusAppearance(
        label: 'Rented',
        foregroundColor: Color(0xff2563eb),
        backgroundColor: Color(0xffe7eeff),
        accentColor: Color(0xff2563eb),
      ),
      'MAINTENANCE' => const VehicleStatusAppearance(
        label: 'Maintenance',
        foregroundColor: Color(0xffd97706),
        backgroundColor: Color(0xfffff3df),
        accentColor: Color(0xffd97706),
      ),
      'RESERVED' => const VehicleStatusAppearance(
        label: 'Reserved',
        foregroundColor: Color(0xff2563eb),
        backgroundColor: Color(0xffe7eeff),
        accentColor: AppColors.textSecondary,
      ),
      _ => VehicleStatusAppearance(
        label: status,
        foregroundColor: AppColors.textSecondary,
        backgroundColor: const Color(0xfff2f1f5),
        accentColor: AppColors.textSecondary,
      ),
    };

class VehicleStatusChip extends StatelessWidget {
  const VehicleStatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final appearance = vehicleStatusAppearance(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: appearance.backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        appearance.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.subtitle3.copyWith(
          fontSize: 10,
          color: appearance.foregroundColor,
        ),
      ),
    );
  }
}

class VehicleThumbnail extends StatelessWidget {
  const VehicleThumbnail({
    super.key,
    required this.imageUrl,
    required this.width,
    required this.height,
    this.borderRadius = 7,
  });

  final String? imageUrl;
  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: width,
        height: height,
        color: AppColors.primary10,
        child: imageUrl == null || imageUrl!.isEmpty
            ? const Icon(
                Icons.directions_car_outlined,
                size: 22,
                color: AppColors.textSecondary,
              )
            : Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                cacheWidth: (width * devicePixelRatio).round(),
                cacheHeight: (height * devicePixelRatio).round(),
                errorBuilder: (_, _, _) => const Icon(
                  Icons.directions_car_outlined,
                  size: 22,
                  color: AppColors.textSecondary,
                ),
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

String formatVehicleDailyRate(double? rate) {
  if (rate == null || !rate.isFinite || rate <= 0) return '—';
  return '\$${formatVehicleRate(rate)} / day';
}
