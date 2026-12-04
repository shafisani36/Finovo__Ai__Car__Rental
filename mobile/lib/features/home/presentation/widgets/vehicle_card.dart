import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_theme.dart';
import '../../models/vehicle_list_item.dart';
import 'vehicle_display.dart';

class VehicleCard extends StatelessWidget {
  const VehicleCard({
    super.key,
    required this.vehicle,
    required this.onTap,
    required this.onView,
    required this.onEdit,
    required this.onDelete,
    required this.canDelete,
    this.isBusy = false,
    this.isDeleting = false,
  });

  final VehicleListItem vehicle;
  final VoidCallback onTap;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool canDelete;
  final bool isBusy;
  final bool isDeleting;

  String get _vehicleTitle {
    final parts = [
      vehicle.brand.trim(),
      vehicle.model.trim(),
    ].where((part) => part.isNotEmpty).toList();
    return parts.isEmpty ? '—' : parts.join(' ');
  }

  String _valueOrDash(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty || trimmed == '-' ? '—' : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final title = _vehicleTitle;
    final status = vehicle.status.trim().isEmpty ? '—' : vehicle.status;
    final appearance = vehicleStatusAppearance(status);
    final category = _valueOrDash(vehicle.categoryName);
    final year = vehicle.year > 0 ? '${vehicle.year}' : '—';
    final registration = _valueOrDash(vehicle.registrationNumber);
    final metaStyle = AppTextStyles.subtitle3.copyWith(
      fontSize: 10,
      color: AppColors.textPrimary,
    );
    final viewLabel = 'View $title';
    final editLabel = 'Edit $title';
    final deleteLabel = 'Delete $title';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Material(
          color: AppColors.white,
          child: Semantics(
            button: true,
            label: viewLabel,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            VehicleThumbnail(
                              imageUrl: vehicle.imageUrl,
                              width: 72,
                              height: 56,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.subtitle3
                                              .copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.primary70,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      VehicleStatusChip(status: status),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '$category · $year',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: metaStyle,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    registration,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: metaStyle,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Divider(height: 1, color: AppColors.divider),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '\$${formatVehicleRate(vehicle.dailyRate)} / day',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.subtitle3.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            _VehicleActionButton(
                              label: viewLabel,
                              icon: Icons.visibility_outlined,
                              color: const Color(0xff6b6280),
                              onPressed: isBusy ? null : onView,
                            ),
                            _VehicleActionButton(
                              label: editLabel,
                              icon: Icons.edit_outlined,
                              color: const Color(0xff6b6280),
                              onPressed: isBusy ? null : onEdit,
                            ),
                            if (canDelete)
                              _VehicleActionButton(
                                label: deleteLabel,
                                icon: Icons.delete_outline,
                                color: const Color(0xffdc5555),
                                onPressed: isBusy ? null : onDelete,
                                child: isDeleting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : null,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 4,
                    child: ColoredBox(color: appearance.accentColor),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VehicleActionButton extends StatelessWidget {
  const _VehicleActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
    this.child,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: SizedBox(
        width: 44,
        height: 44,
        child: IconButton(
          tooltip: label,
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          icon: child ?? Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }
}
