import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_theme.dart';
import '../../../../core/network/api_client.dart';
import '../../models/vehicle_list_item.dart';
import '../home_fleet_controller.dart';
import 'vehicle_card.dart';
import 'home_layout_breakpoints.dart';
import 'vehicle_display.dart';
import '../../../vehicle_details/data/vehicle_details_repository.dart';
import '../../../vehicle_details/presentation/vehicle_deletion_flow.dart';
import '../../../vehicle_details/presentation/screens/vehicle_details_screen.dart';

class CarsListSection extends StatefulWidget {
  const CarsListSection({
    super.key,
    required this.controller,
    required this.onSignIn,
    this.vehicleDetailsRepository,
  });

  final HomeFleetController controller;
  final FutureOr<void> Function() onSignIn;
  final VehicleDetailsRepository? vehicleDetailsRepository;

  @override
  State<CarsListSection> createState() => _CarsListSectionState();
}

class _CarsListSectionState extends State<CarsListSection> {
  static const double _carColumnWidth = 164;
  static const _statuses = <(String, String)>[
    ('ALL', 'All statuses'),
    ('AVAILABLE', 'Available'),
    ('RENTED', 'Rented'),
    ('MAINTENANCE', 'Maintenance'),
    ('RESERVED', 'Reserved'),
  ];

  late final VehicleDetailsRepository _vehicleRepository =
      widget.vehicleDetailsRepository ?? ApiVehicleDetailsRepository();
  final _deletionFlow = VehicleDeletionFlow();
  final _searchController = TextEditingController();
  Timer? _searchTimer;
  String? _busyVehicleId;

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _searchChanged(String value) {
    _searchTimer?.cancel();
    setState(() {});
    _searchTimer = Timer(const Duration(milliseconds: 400), () {
      _searchTimer = null;
      widget.controller.setSearch(value);
    });
  }

  Future<void> _openVehicleDetails(
    VehicleListItem vehicle, {
    bool autoEdit = false,
  }) async {
    final outcome = await Navigator.of(context).push<VehicleDeletionOutcome>(
      CupertinoPageRoute<VehicleDeletionOutcome>(
        builder: (_) => VehicleDetailsScreen(
          vehicleId: vehicle.id,
          initialBrand: vehicle.brand,
          initialModel: vehicle.model,
          onSignIn: widget.onSignIn,
          repository: _vehicleRepository,
          onVehicleUpdated: widget.controller.load,
          autoEdit: autoEdit,
        ),
      ),
    );
    if (!mounted || outcome == null) return;
    if (outcome == VehicleDeletionOutcome.archived) {
      widget.controller.excludeArchivedVehicle(vehicle);
    }

    await widget.controller.load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(vehicleDeletionSuccessMessage(outcome))),
    );
  }

  Future<void> _deleteListVehicle(VehicleListItem vehicle) async {
    await _deletionFlow.run(
      context,
      vehicle: VehicleDeletionRequest(
        id: vehicle.id,
        brand: vehicle.brand,
        model: vehicle.model,
        registrationNumber: vehicle.registrationNumber,
        status: vehicle.status,
      ),
      repository: _vehicleRepository,
      onSuccess: (outcome) async {
        if (!mounted) return;
        if (outcome == VehicleDeletionOutcome.archived) {
          widget.controller.excludeArchivedVehicle(vehicle);
        }
        await widget.controller.load();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(vehicleDeletionSuccessMessage(outcome))),
        );
      },
      onUnauthorized: () async {
        await widget.onSignIn();
        if (!mounted) return;
        if (apiClient.hasSession) {
          await widget.controller.load();
          if (!mounted) return;
        }
      },
      onChanged: () {
        if (!mounted) return;
        setState(() {
          _busyVehicleId = _deletionFlow.isActive ? vehicle.id : null;
        });
      },
      showRentedWarning: true,
    );
    if (!mounted) return;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        if (_searchTimer == null &&
            _searchController.text != controller.search) {
          _searchController.value = TextEditingValue(
            text: controller.search,
            selection: TextSelection.collapsed(
              offset: controller.search.length,
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < homeMobileBreakpoint;
            return Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x10000000),
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _buildFilters(controller, isNarrow: isNarrow),
                  const SizedBox(height: 10),
                  if (controller.loading && controller.vehicles.isEmpty)
                    _buildLoadingState(isNarrow)
                  else if (controller.error != null)
                    _buildError(controller)
                  else if (controller.vehicles.isEmpty)
                    _buildEmptyState(controller)
                  else ...[
                    if (controller.loading)
                      const LinearProgressIndicator(minHeight: 2),
                    if (isNarrow)
                      _buildCards(controller)
                    else
                      _buildTable(controller),
                    const SizedBox(height: 8),
                    _buildFooter(controller),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFilters(
    HomeFleetController controller, {
    required bool isNarrow,
  }) {
    final categories = controller.categories;
    final resetEnabled =
        controller.hasActiveFilters || (isNarrow && _searchTimer != null);
    final resetColor = resetEnabled
        ? AppColors.primary
        : AppColors.textSecondary;
    return Column(
      children: [
        TextField(
          controller: _searchController,
          onChanged: _searchChanged,
          style: AppTextStyles.subtitle3,
          decoration: InputDecoration(
            hintText: 'Search by brand, model, or registration number...',
            hintStyle: AppTextStyles.subtitle3.copyWith(
              color: AppColors.textSecondary,
              fontSize: 10,
            ),
            prefixIcon: const Icon(Icons.search, size: 17),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 34,
              minHeight: 36,
            ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 9,
              vertical: 10,
            ),
            filled: true,
            fillColor: const Color(0xfffaf9fb),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: Color(0xffebe5ed)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: Color(0xffebe5ed)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: controller.categoryId ?? '',
                isExpanded: true,
                style: AppTextStyles.subtitle3.copyWith(fontSize: 10),
                decoration: _filterDecoration(),
                items: [
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text(
                      'All categories',
                      overflow: TextOverflow.ellipsis,
                      style: _filterTextStyle,
                    ),
                  ),
                  for (final category in categories)
                    DropdownMenuItem<String>(
                      value: category.id,
                      child: Text(
                        category.name,
                        overflow: TextOverflow.ellipsis,
                        style: _filterTextStyle,
                      ),
                    ),
                ],
                onChanged: (value) =>
                    controller.setCategory(value == '' ? null : value),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: controller.status ?? 'ALL',
                isExpanded: true,
                style: AppTextStyles.subtitle3.copyWith(fontSize: 10),
                decoration: _filterDecoration(),
                items: [
                  for (final status in _statuses)
                    DropdownMenuItem<String>(
                      value: status.$1,
                      child: Text(
                        status.$2,
                        overflow: TextOverflow.ellipsis,
                        style: _filterTextStyle,
                      ),
                    ),
                ],
                onChanged: (value) =>
                    controller.setStatus(value == 'ALL' ? null : value),
              ),
            ),
            const SizedBox(width: 4),
            if (isNarrow)
              TextButton.icon(
                onPressed: resetEnabled
                    ? () => _resetFilters(controller)
                    : null,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  minimumSize: Size.zero,
                  foregroundColor: AppColors.primary,
                  disabledForegroundColor: AppColors.textSecondary,
                ),
                icon: Icon(Icons.refresh, size: 14, color: resetColor),
                label: Text(
                  'Reset',
                  style: AppTextStyles.subtitle3.copyWith(
                    fontSize: 10,
                    color: resetColor,
                  ),
                ),
              )
            else
              TextButton.icon(
                onPressed: controller.hasActiveFilters
                    ? () => _resetFilters(controller)
                    : null,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  minimumSize: Size.zero,
                ),
                icon: const Icon(Icons.refresh, size: 14),
                label: const Text('Reset', style: TextStyle(fontSize: 10)),
              ),
          ],
        ),
      ],
    );
  }

  void _resetFilters(HomeFleetController controller) {
    _searchTimer?.cancel();
    _searchTimer = null;
    controller.resetFilters();
  }

  Widget _buildLoadingState(bool isNarrow) {
    if (!isNarrow) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Column(
          children: [
            CircularProgressIndicator(strokeWidth: 2),
            SizedBox(height: 10),
            Text('Loading cars...'),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (var index = 0; index < 3; index++)
          Container(
            height: 124,
            margin: const EdgeInsets.symmetric(vertical: 5),
            padding: const EdgeInsets.all(12),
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
                  width: 72,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.primary10,
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 130,
                        height: 13,
                        color: AppColors.primary10,
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 165,
                        height: 10,
                        color: AppColors.primary10,
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 95,
                        height: 10,
                        color: AppColors.primary10,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  InputDecoration _filterDecoration() => InputDecoration(
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xffebe5ed)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xffebe5ed)),
    ),
  );

  Widget _buildTable(HomeFleetController controller) {
    return Column(
      children: [
        _tableRow(
          car: const Text('Car', style: _tableHeaderStyle),
          body: const [
            _TableCell(label: 'Category', width: 100),
            _TableCell(label: 'Year', width: 62),
            _TableCell(label: 'Reg.', width: 100),
            _TableCell(label: 'Pricing', width: 90),
            _TableCell(label: 'Status', width: 108),
            _TableCell(label: 'Actions', width: 112),
          ],
          isHeader: true,
        ),
        for (var index = 0; index < controller.vehicles.length; index++)
          _vehicleRow(controller.vehicles[index], index),
      ],
    );
  }

  Widget _vehicleRow(VehicleListItem vehicle, int index) {
    final color = index.isEven ? const Color(0xfff8f2f9) : AppColors.white;
    return _tableRow(
      car: _carCell(vehicle),
      body: [
        _TableCell(
          width: 100,
          child: Text(
            vehicle.categoryName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        _TableCell(width: 62, child: Text('${vehicle.year}')),
        _TableCell(
          width: 100,
          child: Text(
            vehicle.registrationNumber,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        ),
        _TableCell(
          width: 90,
          child: Text(
            formatVehicleDailyRate(vehicle.dailyRate),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        _TableCell(
          width: 108,
          child: Align(
            alignment: Alignment.centerLeft,
            child: VehicleStatusChip(status: vehicle.status),
          ),
        ),
        _TableCell(width: 152, child: _actions(vehicle)),
      ],
      backgroundColor: color,
    );
  }

  Widget _buildCards(HomeFleetController controller) {
    return Column(
      children: [
        for (final vehicle in controller.vehicles)
          VehicleCard(
            key: ValueKey('vehicle-card-${vehicle.id}'),
            vehicle: vehicle,
            onTap: () => _openVehicleDetails(vehicle),
            onView: () => _openVehicleDetails(vehicle),
            onEdit: () => _openVehicleDetails(vehicle, autoEdit: true),
            onDelete: () => _deleteListVehicle(vehicle),
            canDelete: apiClient.canDeleteVehicles,
            isBusy: _deletionFlow.isActive && _busyVehicleId == vehicle.id,
            isDeleting:
                _deletionFlow.isDeleting && _busyVehicleId == vehicle.id,
          ),
      ],
    );
  }

  Widget _tableRow({
    required Widget car,
    required List<_TableCell> body,
    bool isHeader = false,
    Color? backgroundColor,
  }) {
    return Container(
      height: isHeader ? 38 : 57,
      decoration: BoxDecoration(
        color: backgroundColor ?? (isHeader ? const Color(0xfffaf9fb) : null),
        border: const Border(bottom: BorderSide(color: Color(0xfff0edf2))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _carColumnWidth,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: car,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final cell in body)
                    SizedBox(
                      width: cell.width,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child:
                            cell.child ??
                            Text(cell.label, style: _tableHeaderStyle),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _carCell(VehicleListItem vehicle) {
    return Row(
      children: [
        VehicleThumbnail(imageUrl: vehicle.imageUrl, width: 45, height: 34),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                vehicle.model,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.subtitle3.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary70,
                ),
              ),
              Text(
                vehicle.brand,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.subtitle3.copyWith(
                  fontSize: 9,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actions(VehicleListItem vehicle) {
    final isBusy = _deletionFlow.isActive && _busyVehicleId == vehicle.id;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            tooltip: 'View car',
            onPressed: isBusy ? null : () => _openVehicleDetails(vehicle),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            icon: const Icon(
              Icons.visibility_outlined,
              size: 14,
              color: Color(0xff6b6280),
            ),
          ),
        ),
        SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            tooltip: 'Edit car',
            onPressed: isBusy
                ? null
                : () => _openVehicleDetails(vehicle, autoEdit: true),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            icon: const Icon(
              Icons.edit_outlined,
              size: 14,
              color: Color(0xff6b6280),
            ),
          ),
        ),
        if (apiClient.canDeleteVehicles)
          SizedBox(
            key: Key('delete-car-${vehicle.id}'),
            width: 48,
            height: 48,
            child: IconButton(
              tooltip: 'Delete car',
              onPressed: isBusy ? null : () => _deleteListVehicle(vehicle),
              padding: EdgeInsets.zero,
              icon: _deletionFlow.isDeleting && isBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: Color(0xffdc5555),
                    ),
            ),
          ),
      ],
    );
  }

  Widget _buildFooter(HomeFleetController controller) {
    final start = controller.total == 0
        ? 0
        : (controller.page - 1) * HomeFleetController.pageSize + 1;
    final end = (controller.page * HomeFleetController.pageSize).clamp(
      0,
      controller.total,
    );
    final pages = paginationWindow(controller.page, controller.totalPages);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(
          'Showing $start-$end of ${controller.total} cars',
          style: AppTextStyles.subtitle3.copyWith(
            fontSize: 9,
            color: AppColors.textSecondary,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PageButton(
              icon: Icons.chevron_left,
              tooltip: 'Previous page',
              enabled: controller.page > 1 && !controller.loading,
              onPressed: () => controller.setPage(controller.page - 1),
            ),
            const SizedBox(width: 5),
            for (final value in pages)
              Padding(
                padding: const .symmetric(horizontal: 2),
                child: _PageButton(
                  label: '$value',
                  selected: value == controller.page,
                  enabled: !controller.loading,
                  onPressed: () => controller.setPage(value),
                ),
              ),
            const SizedBox(width: 5),
            _PageButton(
              icon: Icons.chevron_right,
              tooltip: 'Next page',
              enabled:
                  controller.page < controller.totalPages &&
                  !controller.loading,
              onPressed: () => controller.setPage(controller.page + 1),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyState(HomeFleetController controller) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          const Icon(
            Icons.directions_car_outlined,
            size: 34,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 8),
          Text('No cars found', style: AppTextStyles.heading6),
          if (controller.hasActiveFilters)
            TextButton(
              onPressed: controller.resetFilters,
              child: const Text('Reset filters'),
            ),
        ],
      ),
    );
  }

  Widget _buildError(HomeFleetController controller) {
    final signInRequired = controller.requiresSignIn;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_outlined, color: Color(0xffb54a4a)),
          const SizedBox(height: 8),
          Text(
            signInRequired
                ? 'Your staff session expired. Sign in again.'
                : 'Could not load cars. Please try again.',
            textAlign: TextAlign.center,
            style: AppTextStyles.subtitle3,
          ),
          TextButton(
            onPressed: signInRequired ? widget.onSignIn : controller.load,
            child: Text(signInRequired ? 'Sign in' : 'Retry'),
          ),
        ],
      ),
    );
  }
}

class _TableCell {
  const _TableCell({this.label = '', required this.width, this.child});

  final String label;
  final double width;
  final Widget? child;
}

const _tableHeaderStyle = TextStyle(
  fontFamily: AppTextStyles.fontFamily,
  fontSize: 10,
  fontWeight: FontWeight.w600,
  color: AppColors.textPrimary,
);

const _filterTextStyle = TextStyle(
  fontFamily: AppTextStyles.fontFamily,
  fontSize: 10,
  color: AppColors.textPrimary,
);

class _PageButton extends StatelessWidget {
  const _PageButton({
    this.icon,
    this.label,
    this.tooltip,
    this.selected = false,
    required this.enabled,
    required this.onPressed,
  });

  final IconData? icon;
  final String? label;
  final String? tooltip;
  final bool selected;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.zero,
    child: SizedBox(
      width: 44,
      height: 44,
      child: TextButton(
        onPressed: enabled ? onPressed : null,
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(44, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: selected ? AppColors.white : AppColors.primary,
          backgroundColor: selected ? AppColors.primary : AppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
            side: BorderSide(
              color: selected ? AppColors.primary : const Color(0xffe9e5ed),
            ),
          ),
        ),
        child: icon == null
            ? Text(
                label ?? '',
                style: AppTextStyles.subtitle3.copyWith(fontSize: 10),
              )
            : Tooltip(message: tooltip ?? '', child: Icon(icon, size: 15)),
      ),
    ),
  );
}
