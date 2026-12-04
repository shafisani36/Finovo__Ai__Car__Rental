import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_theme.dart';
import '../../../../core/network/api_client.dart';
import '../../../add_vehicle/models/add_vehicle_draft.dart';
import '../../../add_vehicle/presentation/screens/vehicle_info_screen.dart';
import '../../../home/presentation/widgets/vehicle_display.dart';
import '../../data/vehicle_details_repository.dart';
import '../../models/vehicle_detail.dart';
import '../vehicle_deletion_flow.dart';

class VehicleDetailsScreen extends StatefulWidget {
  const VehicleDetailsScreen({
    super.key,
    required this.vehicleId,
    required this.onSignIn,
    this.initialBrand,
    this.initialModel,
    this.repository,
    this.onVehicleUpdated,
    this.autoEdit = false,
  });

  final String vehicleId;
  final String? initialBrand;
  final String? initialModel;
  final FutureOr<void> Function() onSignIn;
  final VehicleDetailsRepository? repository;
  final FutureOr<void> Function()? onVehicleUpdated;
  final bool autoEdit;

  @override
  State<VehicleDetailsScreen> createState() => _VehicleDetailsScreenState();
}

class _VehicleDetailsScreenState extends State<VehicleDetailsScreen> {
  late final VehicleDetailsRepository _repository =
      widget.repository ?? ApiVehicleDetailsRepository();
  int _requestId = 0;
  VehicleDetail? _vehicle;
  Object? _error;
  bool _loading = true;
  bool _needsSignIn = false;
  int _activePhoto = 0;
  bool _autoEditStarted = false;
  final _deletionFlow = VehicleDeletionFlow();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _requestId++;
    super.dispose();
  }

  Future<void> _load() async {
    final requestId = ++_requestId;
    if (!apiClient.hasSession) {
      setState(() {
        _loading = false;
        _needsSignIn = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _needsSignIn = false;
      _error = null;
    });
    try {
      final result = await _repository.fetchVehicleById(widget.vehicleId);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _vehicle = result;
        _activePhoto = 0;
      });
      if (widget.autoEdit && !_autoEditStarted) {
        _autoEditStarted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openEdit(result);
        });
      }
    } on Exception catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = error;
        _needsSignIn = error is ApiException && error.statusCode == 401;
      });
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _signIn() async {
    await widget.onSignIn();
    if (mounted && apiClient.hasSession) await _load();
  }

  Future<void> _openEdit(VehicleDetail vehicle) async {
    if (_deletionFlow.isActive) return;
    final saved = await Navigator.of(context).push<bool>(
      CupertinoPageRoute<bool>(
        settings: const RouteSettings(name: editVehicleFlowRouteName),
        builder: (_) =>
            VehicleInfoScreen(draft: AddVehicleDraft.forEdit(vehicle)),
      ),
    );
    if (!mounted || saved != true) return;
    await _load();
    await widget.onVehicleUpdated?.call();
  }

  Future<void> _deleteVehicle() async {
    final vehicle = _vehicle;
    if (vehicle == null) return;
    await _deletionFlow.run(
      context,
      vehicle: VehicleDeletionRequest(
        id: vehicle.id,
        brand: vehicle.brand,
        model: vehicle.model,
        registrationNumber: vehicle.registrationNumber,
        status: vehicle.status,
      ),
      repository: _repository,
      onSuccess: (outcome) {
        if (!mounted) return;
        Navigator.of(context).pop(outcome);
      },
      onUnauthorized: () async {
        await widget.onSignIn();
        if (!mounted) return;
        if (apiClient.hasSession) {
          await _load();
          if (!mounted) return;
        }
      },
      onChanged: () {
        if (mounted) setState(() {});
      },
      confirmationTitle: 'Delete this car?',
      confirmationMessage:
          'Delete ${vehicle.brand} ${vehicle.model}? Cars without linked '
          'history are permanently deleted. Cars with booking, rental, '
          'maintenance, or damage history are marked ARCHIVED instead.',
      confirmationLabel: 'Delete',
    );
    if (!mounted) return;
  }

  String get _vehicleTitle {
    final brand = _vehicle?.brand ?? widget.initialBrand ?? '';
    final model = _vehicle?.model ?? widget.initialModel ?? '';
    return '$brand $model'.trim();
  }

  bool get _isNarrow => MediaQuery.sizeOf(context).width < 600;

  String _displayValue(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? '—' : trimmed;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff5f5fc),
    appBar: AppBar(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: Semantics(
        button: true,
        label: 'Back to Cars',
        child: IconButton(
          tooltip: 'Back to Cars',
          onPressed: _deletionFlow.isActive
              ? null
              : () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          Image.asset('assets/images/logo.png', height: 34),
          const SizedBox(width: 8),
          Text(
            'Finovo',
            style: AppTextStyles.heading6.copyWith(color: AppColors.white),
          ),
        ],
      ),
      actions: const [
        Icon(Icons.notifications_none, size: 20),
        SizedBox(width: 13),
        Padding(
          padding: EdgeInsets.only(right: 14),
          child: CircleAvatar(
            radius: 13,
            backgroundColor: Color(0xff1e3a5f),
            child: Text('NR', style: TextStyle(fontSize: 8)),
          ),
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          _isNarrow ? 0 : 12,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: _error != null
            ? _errorView()
            : _loading && _vehicle == null
            ? _loadingView()
            : _vehicle == null
            ? _loadingView()
            : _details(_vehicle!),
      ),
    ),
  );

  Widget _loadingView() => SizedBox(
    height: MediaQuery.sizeOf(context).height * .65,
    child: const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(strokeWidth: 2),
          SizedBox(height: 12),
          Text('Loading vehicle details...'),
        ],
      ),
    ),
  );

  Widget _errorView() {
    final statusCode = _error is ApiException
        ? (_error! as ApiException).statusCode
        : null;
    final isMissing = statusCode == 404;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .65,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isMissing ? Icons.directions_car_outlined : Icons.cloud_off,
                size: 38,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                isMissing
                    ? 'This car no longer exists'
                    : _needsSignIn
                    ? 'Sign in to view vehicle details'
                    : 'Could not load vehicle details',
                textAlign: TextAlign.center,
                style: AppTextStyles.heading6,
              ),
              const SizedBox(height: 10),
              if (isMissing)
                Semantics(
                  button: true,
                  label: 'Back to Cars',
                  child: Tooltip(
                    message: 'Back to Cars',
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Back to Cars'),
                    ),
                  ),
                )
              else
                TextButton(
                  onPressed: _needsSignIn ? _signIn : _load,
                  child: Text(_needsSignIn ? 'Staff sign in' : 'Retry'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _details(VehicleDetail vehicle) {
    final narrow = _isNarrow;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _breadcrumb(vehicle, narrow: narrow),
        if (!narrow) const SizedBox(height: 8),
        _vehicleHeader(vehicle, narrow: narrow),
        SizedBox(height: narrow ? 12 : 16),
        _PhotoCarousel(
          photos: vehicle.photos,
          activePage: _activePhoto,
          narrow: narrow,
          onPageChanged: (page) => setState(() => _activePhoto = page),
        ),
        SizedBox(height: narrow ? 12 : 16),
        _infoCards(vehicle, narrow: narrow),
        SizedBox(height: narrow ? 12 : 16),
        _specifications(vehicle, narrow: narrow),
        SizedBox(height: narrow ? 12 : 16),
        _notes(vehicle, narrow: narrow),
      ],
    );
  }

  Widget _vehicleHeader(VehicleDetail vehicle, {required bool narrow}) {
    final title = _vehicleTitle.isEmpty ? '—' : _vehicleTitle;
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.heading3.copyWith(fontSize: 22, height: 1),
          ),
          const SizedBox(height: 8),
          VehicleStatusChip(status: vehicle.status ?? 'UNKNOWN'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _editButton(vehicle, height: 44, expanded: true)),
              if (apiClient.canDeleteVehicles) ...[
                const SizedBox(width: 8),
                _deleteButton(height: 44),
              ],
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.heading5.copyWith(fontSize: 17),
              ),
            ),
            const SizedBox(width: 6),
            VehicleStatusChip(status: vehicle.status ?? 'UNKNOWN'),
            const SizedBox(width: 6),
            _editButton(vehicle, height: 44),
            if (apiClient.canDeleteVehicles) ...[
              const SizedBox(width: 5),
              _deleteButton(height: 44),
            ],
          ],
        ),
        const SizedBox(height: 3),
        Text(
          'Keep your fleet organized and up to date.',
          style: AppTextStyles.subtitle3.copyWith(
            fontSize: 10,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _editButton(
    VehicleDetail vehicle, {
    required double height,
    bool expanded = false,
  }) {
    final label = 'Edit ${_vehicleTitle.isEmpty ? 'car' : _vehicleTitle}';
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: SizedBox(
          height: height,
          child: FilledButton.icon(
            onPressed: _deletionFlow.isActive ? null : () => _openEdit(vehicle),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.secondary50,
              foregroundColor: AppColors.textPrimary,
              padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 10),
              minimumSize: Size(44, height),
            ),
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: const Text('Edit'),
          ),
        ),
      ),
    );
  }

  Widget _deleteButton({required double height}) {
    final title = _vehicleTitle.isEmpty ? 'car' : _vehicleTitle;
    final label = 'Delete $title';
    final errorColor = Theme.of(context).colorScheme.error;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: SizedBox(
          key: const Key('delete-vehicle'),
          height: height,
          child: OutlinedButton.icon(
            onPressed: _deletionFlow.isActive ? null : _deleteVehicle,
            style: OutlinedButton.styleFrom(
              foregroundColor: errorColor,
              side: BorderSide(color: errorColor),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: Size(44, height),
            ),
            icon: _deletionFlow.isDeleting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: errorColor,
                    ),
                  )
                : const Icon(Icons.delete_outline, size: 17),
            label: const Text('Delete'),
          ),
        ),
      ),
    );
  }

  Widget _breadcrumb(VehicleDetail vehicle, {required bool narrow}) {
    final name = _displayValue('${vehicle.brand} ${vehicle.model}');
    if (narrow) {
      return SizedBox(
        height: 44,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tooltip(
              message: 'Back to Cars',
              child: Semantics(
                button: true,
                label: 'Back to Cars',
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: InkWell(
                    onTap: _deletionFlow.isActive
                        ? null
                        : () => Navigator.of(context).maybePop(),
                    borderRadius: BorderRadius.circular(4),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Cars',
                          style: AppTextStyles.subtitle3.copyWith(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Icon(
                Icons.chevron_right,
                size: 16,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.subtitle3.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        Tooltip(
          message: 'Back to Cars',
          child: Semantics(
            button: true,
            label: 'Back to Cars',
            child: SizedBox(
              width: 44,
              height: 44,
              child: InkWell(
                onTap: _deletionFlow.isActive
                    ? null
                    : () => Navigator.of(context).maybePop(),
                borderRadius: BorderRadius.circular(4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Cars',
                    style: AppTextStyles.subtitle3.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const Icon(
          Icons.chevron_right,
          size: 16,
          color: AppColors.textSecondary,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.subtitle3.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoCards(VehicleDetail vehicle, {required bool narrow}) {
    if (narrow) {
      return _DetailCard(
        key: const Key('vehicle-summary-card'),
        padding: EdgeInsets.zero,
        child: IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: _SummaryCardCell(
                  label: 'Registration',
                  value: _displayValue(vehicle.registrationNumber),
                ),
              ),
              const VerticalDivider(
                width: 1,
                thickness: 1,
                color: AppColors.divider,
              ),
              Expanded(
                child: _SummaryCardCell(
                  label: 'Category',
                  value: _displayValue(vehicle.category?.name),
                  subtitle: _displayValue(vehicle.brand),
                ),
              ),
              const VerticalDivider(
                width: 1,
                thickness: 1,
                color: AppColors.divider,
              ),
              Expanded(
                child: _SummaryCardCell(
                  label: 'Daily rate',
                  value: vehicle.dailyRate == null
                      ? '—'
                      : '\$${formatVehicleRate(vehicle.dailyRate!, fixedDecimals: true)}',
                  subtitle: 'per day',
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _InfoCard(
            label: 'Registration plate',
            value: _displayValue(vehicle.registrationNumber),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _InfoCard(
            label: 'Category',
            value: _displayValue(vehicle.category?.name),
            subtitle: vehicle.brand.trim().isEmpty
                ? null
                : 'Brand: ${vehicle.brand.trim()}',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _InfoCard(
            label: 'Daily rate',
            value: vehicle.dailyRate == null
                ? '—'
                : '\$${formatVehicleRate(vehicle.dailyRate!, fixedDecimals: true)} /day',
          ),
        ),
      ],
    );
  }

  Widget _specifications(VehicleDetail vehicle, {required bool narrow}) {
    final left = <_SpecValue>[
      _SpecValue(
        Icons.calendar_month_outlined,
        'Year',
        _formatNullable(vehicle.year),
      ),
      _SpecValue(
        Icons.local_gas_station_outlined,
        'Fuel type',
        formatVehicleEnum(vehicle.fuelType),
      ),
      _SpecValue(
        Icons.door_front_door_outlined,
        'Doors',
        _formatNullable(vehicle.doors),
      ),
      _SpecValue(
        Icons.speed_outlined,
        'Mileage',
        formatVehicleMileage(vehicle.mileage),
      ),
    ];
    final right = <_SpecValue>[
      _SpecValue(
        Icons.settings_outlined,
        'Transmission',
        formatVehicleEnum(vehicle.transmission),
      ),
      _SpecValue(
        Icons.event_seat_outlined,
        'Seats',
        _formatNullable(vehicle.seats),
      ),
      _SpecValue(Icons.palette_outlined, 'Color', _displayValue(vehicle.color)),
      _SpecValue(
        Icons.power_settings_new,
        'Catalog',
        vehicle.isPublicCatalog == null
            ? '—'
            : vehicle.isPublicCatalog!
            ? 'Active'
            : 'Inactive',
        indicatorColor: vehicle.isPublicCatalog == null
            ? null
            : vehicle.isPublicCatalog!
            ? const Color(0xff31b878)
            : const Color(0xff9b98a6),
      ),
    ];
    return _DetailCard(
      padding: narrow ? EdgeInsets.zero : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: narrow ? const EdgeInsets.all(16) : EdgeInsets.zero,
            child: Row(
              children: [
                const _CardIcon(icon: Icons.settings_outlined),
                const SizedBox(width: 8),
                if (narrow)
                  Expanded(
                    child: Text(
                      'Specifications',
                      style: AppTextStyles.heading5.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  Text('Specifications', style: AppTextStyles.heading6),
                if (!narrow) ...[
                  const Spacer(),
                  Flexible(
                    child: Text(
                      'Key details about this vehicle',
                      maxLines: 2,
                      softWrap: true,
                      textAlign: TextAlign.right,
                      style: AppTextStyles.subtitle3.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: narrow ? 8 : 10),
          if (narrow)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _SpecColumn(values: [...left, ...right], compact: true),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _SpecColumn(values: left)),
                const SizedBox(
                  height: 150,
                  child: VerticalDivider(
                    width: 14,
                    thickness: 1,
                    color: Color(0xfff0edf2),
                  ),
                ),
                Expanded(child: _SpecColumn(values: right)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _notes(VehicleDetail vehicle, {required bool narrow}) {
    final notes = vehicle.notes?.trim();
    return _DetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _CardIcon(icon: Icons.description_outlined),
              const SizedBox(width: 8),
              Text(
                'Notes',
                style: narrow
                    ? AppTextStyles.heading5.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      )
                    : AppTextStyles.heading6,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xfff6eff8),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              notes == null || notes.isEmpty ? 'No notes added' : notes,
              style: narrow
                  ? AppTextStyles.body2.copyWith(
                      fontSize: 14,
                      height: 1.5,
                      color: AppColors.textPrimary,
                    )
                  : AppTextStyles.subtitle3.copyWith(
                      height: 1.5,
                      color: AppColors.textPrimary,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatNullable(Object? value) => value == null ? '—' : '$value';

class _PhotoCarousel extends StatefulWidget {
  const _PhotoCarousel({
    required this.photos,
    required this.activePage,
    required this.narrow,
    required this.onPageChanged,
  });

  final List<VehicleDetailPhoto> photos;
  final int activePage;
  final bool narrow;
  final ValueChanged<int> onPageChanged;

  @override
  State<_PhotoCarousel> createState() => _PhotoCarouselState();
}

class _PhotoCarouselState extends State<_PhotoCarousel> {
  late final PageController _controller = PageController(
    initialPage: widget.activePage,
  );
  final Set<int> _failedPhotos = {};
  final Set<int> _pendingFailures = {};

  @override
  void didUpdateWidget(covariant _PhotoCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.photos, widget.photos)) {
      _failedPhotos.clear();
      _pendingFailures.clear();
    }
    if (oldWidget.activePage != widget.activePage &&
        _controller.hasClients &&
        (_controller.page?.round() ?? 0) != widget.activePage) {
      _controller.jumpToPage(widget.activePage);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _markPhotoFailed(int index) {
    if (_failedPhotos.contains(index) || !_pendingFailures.add(index)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingFailures.remove(index);
      if (!mounted || !_failedPhotos.add(index)) return;
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final currentPhotoAvailable =
        photos.isNotEmpty && !_failedPhotos.contains(widget.activePage);
    final carousel = Stack(
      fit: StackFit.expand,
      children: [
        if (photos.isEmpty)
          _PhotoPlaceholder(
            message: 'No photo available',
            compact: widget.narrow,
          )
        else
          PageView.builder(
            controller: _controller,
            itemCount: photos.length,
            onPageChanged: widget.onPageChanged,
            itemBuilder: (context, index) => _VehicleNetworkImage(
              url: photos[index].url,
              fit: BoxFit.cover,
              onError: () => _markPhotoFailed(index),
            ),
          ),
        if (photos.isNotEmpty && !currentPhotoAvailable)
          IgnorePointer(
            child: _PhotoPlaceholder(
              message: 'No photo available',
              compact: widget.narrow,
            ),
          ),
        if (currentPhotoAvailable)
          Positioned(
            top: 9,
            left: 9,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xdd2c2a35),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${widget.activePage + 1}/${photos.length}',
                style: AppTextStyles.subtitle3.copyWith(
                  color: AppColors.white,
                  fontSize: 9,
                ),
              ),
            ),
          ),
        if (currentPhotoAvailable && photos.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var index = 0; index < photos.length; index++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: index == widget.activePage ? 14 : 6,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: index == widget.activePage
                          ? AppColors.white
                          : const Color(0x99ffffff),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
              ],
            ),
          ),
        if (currentPhotoAvailable)
          Positioned(
            right: 8,
            bottom: 8,
            child: Tooltip(
              message: 'View larger',
              child: Semantics(
                button: true,
                label: 'View larger photo',
                child: SizedBox(
                  height: 44,
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      CupertinoPageRoute<void>(
                        builder: (_) => _FullScreenPhotoViewer(
                          photos: photos,
                          initialPage: widget.activePage,
                        ),
                      ),
                    ),
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.white,
                      foregroundColor: AppColors.textPrimary,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(44, 44),
                    ),
                    icon: const Icon(Icons.open_in_full, size: 14),
                    label: const Text('View larger'),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    return ClipRRect(
      key: const Key('vehicle-photo-carousel'),
      borderRadius: BorderRadius.circular(13),
      child: SizedBox(
        width: double.infinity,
        child: widget.narrow && currentPhotoAvailable
            ? AspectRatio(aspectRatio: 16 / 9, child: carousel)
            : SizedBox(height: widget.narrow ? 120 : 190, child: carousel),
      ),
    );
  }
}

class _FullScreenPhotoViewer extends StatefulWidget {
  const _FullScreenPhotoViewer({
    required this.photos,
    required this.initialPage,
  });

  final List<VehicleDetailPhoto> photos;
  final int initialPage;

  @override
  State<_FullScreenPhotoViewer> createState() => _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState extends State<_FullScreenPhotoViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.initialPage,
  );
  late final List<TransformationController> _transformations = List.generate(
    widget.photos.length,
    (_) => TransformationController(),
  );
  late int _page = widget.initialPage;
  bool _zoomed = false;

  @override
  void dispose() {
    _controller.dispose();
    for (final transformation in _transformations) {
      transformation.dispose();
    }
    super.dispose();
  }

  void _updateZoomState(int page) {
    if (page != _page) return;
    final isZoomed = _transformations[page].value.getMaxScaleOnAxis() > 1.01;
    if (isZoomed != _zoomed) setState(() => _zoomed = isZoomed);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff111014),
    body: SafeArea(
      child: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.photos.length,
            onPageChanged: (page) {
              _transformations[page].value = Matrix4.identity();
              setState(() {
                _page = page;
                _zoomed = false;
              });
            },
            itemBuilder: (context, index) => Center(
              child: InteractiveViewer(
                transformationController: _transformations[index],
                panEnabled: index == _page && _zoomed,
                minScale: 1,
                maxScale: 5,
                onInteractionUpdate: (_) => _updateZoomState(index),
                onInteractionEnd: (_) => _updateZoomState(index),
                child: _VehicleNetworkImage(
                  url: widget.photos[index].url,
                  fit: BoxFit.contain,
                  background: const Color(0xff111014),
                  foreground: AppColors.white,
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            left: 4,
            child: Semantics(
              button: true,
              label: 'Close photo viewer',
              child: IconButton(
                tooltip: 'Close photo viewer',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: AppColors.white),
              ),
            ),
          ),
          Positioned(
            top: 15,
            right: 16,
            child: Text(
              '${_page + 1}/${widget.photos.length}',
              style: AppTextStyles.subtitle2.copyWith(color: AppColors.white),
            ),
          ),
        ],
      ),
    ),
  );
}

class _VehicleNetworkImage extends StatelessWidget {
  const _VehicleNetworkImage({
    required this.url,
    required this.fit,
    this.background = const Color(0xffe3e3e5),
    this.foreground = AppColors.textSecondary,
    this.onError,
  });

  final String url;
  final BoxFit fit;
  final Color background;
  final Color foreground;
  final VoidCallback? onError;

  @override
  Widget build(BuildContext context) => Image.network(
    url,
    fit: fit,
    errorBuilder: (context, error, stackTrace) {
      onError?.call();
      return _PhotoPlaceholder(background: background, foreground: foreground);
    },
    loadingBuilder: (context, child, progress) => progress == null
        ? child
        : _PhotoPlaceholder(
            background: background,
            foreground: foreground,
            showProgress: true,
          ),
  );
}

class _PhotoPlaceholder extends StatelessWidget {
  const _PhotoPlaceholder({
    this.background = const Color(0xffe3e3e5),
    this.foreground = AppColors.textSecondary,
    this.showProgress = false,
    this.message,
    this.compact = false,
  });

  final Color background;
  final Color foreground;
  final bool showProgress;
  final String? message;
  final bool compact;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: background,
    child: Center(
      child: showProgress
          ? CircularProgressIndicator(
              strokeWidth: 2,
              color: foreground.withValues(alpha: .65),
            )
          : compact && message != null
          ? Row(
              children: [
                Icon(
                  Icons.directions_car_outlined,
                  size: 28,
                  color: foreground,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body2.copyWith(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.directions_car_outlined,
                  size: 52,
                  color: foreground,
                ),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message!,
                    style: AppTextStyles.subtitle3.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ],
            ),
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.label, required this.value, this.subtitle});

  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Container(
    height: 112,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: AppColors.white,
      border: Border.all(color: const Color(0xffe4d8ed)),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.subtitle3.copyWith(
            fontSize: 12,
            height: 1.15,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.subtitle3.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.subtitle3.copyWith(
              fontSize: 9,
              color: AppColors.textPrimary,
            ),
          ),
      ],
    ),
  );
}

class _SummaryCardCell extends StatelessWidget {
  const _SummaryCardCell({
    required this.label,
    required this.value,
    this.subtitle,
  });

  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final valueMaxLines = MediaQuery.textScalerOf(context).scale(16) > 16
        ? 2
        : 1;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.body2.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: valueMaxLines,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.subtitle2.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: valueMaxLines,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.body2.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding ?? const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: const Color(0xffe6e3ec)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0d000000),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: child,
  );
}

class _CardIcon extends StatelessWidget {
  const _CardIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 29,
    height: 29,
    decoration: BoxDecoration(
      color: AppColors.primary10,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Icon(icon, size: 17, color: AppColors.primary),
  );
}

class _SpecValue {
  const _SpecValue(this.icon, this.label, this.value, {this.indicatorColor});

  final IconData icon;
  final String label;
  final String value;
  final Color? indicatorColor;
}

class _SpecColumn extends StatelessWidget {
  const _SpecColumn({required this.values, this.compact = false});

  final List<_SpecValue> values;
  final bool compact;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var index = 0; index < values.length; index++) ...[
        _SpecRow(spec: values[index], compact: compact),
        if (index != values.length - 1)
          Divider(
            height: 1,
            color: compact ? AppColors.divider : const Color(0xfff0edf2),
          ),
      ],
    ],
  );
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.spec, this.compact = false});

  final _SpecValue spec;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return ConstrainedBox(
        key: ValueKey('vehicle-spec-row-${spec.label}'),
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(spec.icon, size: 18, color: AppColors.textPrimary),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Text(
                  spec.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body2.copyWith(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 4,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (spec.indicatorColor != null) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: spec.indicatorColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        spec.value,
                        textAlign: TextAlign.end,
                        softWrap: true,
                        style: AppTextStyles.body2.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(spec.icon, size: 16, color: AppColors.textPrimary),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Text(
                  spec.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.subtitle3.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (spec.indicatorColor != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: spec.indicatorColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                flex: 4,
                child: Text(
                  spec.value,
                  textAlign: TextAlign.right,
                  softWrap: true,
                  style: AppTextStyles.subtitle3.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
