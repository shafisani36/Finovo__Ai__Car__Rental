import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_theme.dart';
import '../../models/vehicle_stats.dart';
import 'home_layout_breakpoints.dart';

class VehicleStatsSection extends StatelessWidget {
  const VehicleStatsSection({
    super.key,
    required this.stats,
    required this.loading,
  });

  final VehicleStats? stats;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final values = [
      _VehicleStat(
        value: stats?.total,
        label: 'Total Cars',
        icon: Icons.directions_car_outlined,
        iconColor: AppColors.primary,
        iconBackgroundColor: AppColors.primary10,
      ),
      _VehicleStat(
        value: stats?.available,
        label: 'Available',
        icon: Icons.check_circle_outline,
        iconColor: const Color(0xff0f9f68),
        iconBackgroundColor: const Color(0xffe6f7ef),
      ),
      _VehicleStat(
        value: stats?.rented,
        label: 'Rented',
        icon: Icons.access_time,
        iconColor: const Color(0xff2563eb),
        iconBackgroundColor: const Color(0xffe7eeff),
      ),
      _VehicleStat(
        value: stats?.maintenance,
        label: 'Maintenance',
        icon: Icons.build_outlined,
        iconColor: const Color(0xffd97706),
        iconBackgroundColor: const Color(0xfffff3df),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < homeMobileBreakpoint) {
          return SizedBox(
            height: 154,
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(child: _statCard(values[0], compact: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _statCard(values[1], compact: true)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(child: _statCard(values[2], compact: true)),
                      const SizedBox(width: 8),
                      Expanded(child: _statCard(values[3], compact: true)),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return SizedBox(
          height: 66,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) =>
                SizedBox(width: 140, child: _statCard(values[index])),
          ),
        );
      },
    );
  }

  Widget _statCard(_VehicleStat stat, {bool compact = false}) => _StatCard(
    stat: stat,
    loading: loading && stats == null,
    compact: compact,
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.stat,
    required this.loading,
    this.compact = false,
  });

  final _VehicleStat stat;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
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
      child: Row(
        children: [
          Container(
            width: compact ? 36 : 40,
            height: compact ? 36 : 40,
            decoration: BoxDecoration(
              color: stat.iconBackgroundColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              stat.icon,
              size: compact ? 14 : 16,
              color: stat.iconColor,
            ),
          ),
          SizedBox(width: compact ? 6 : 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loading ? '...' : '${stat.value ?? '-'}',
                  style: AppTextStyles.heading6.copyWith(fontSize: 18),
                ),
                Text(
                  stat.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.subtitle3.copyWith(
                    fontSize: compact ? 11 : null,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VehicleStat {
  const _VehicleStat({
    required this.value,
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.iconBackgroundColor,
  });

  final int? value;
  final String label;
  final IconData icon;
  final Color iconColor;
  final Color iconBackgroundColor;
}
