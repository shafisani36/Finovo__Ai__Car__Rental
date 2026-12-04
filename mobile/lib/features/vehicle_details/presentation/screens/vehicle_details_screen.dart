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
import '../../../../core/widgets/custom_confirmation_dialog.dart';

enum VehicleDeletionOutcome { deleted, archived, alreadyDeleted }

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
  bool _deleteFlowActive = false;
  bool _deleting = false;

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
    if (_deleteFlowActive || _deleting) return;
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
    if (_deleteFlowActive ||
        _deleting ||
        vehicle == null ||
        !apiClient.canDeleteVehicles) {
      return;
    }

    setState(() => _deleteFlowActive = true);
    var leavingScreen = false;
    try {
      final registrationNumber = vehicle.registrationNumber?.trim();
      final confirmed = await showCustomConfirmationDialog(
        context,
        title: 'Delete or archive car?',
        message:
            'Delete ${vehicle.brand} ${vehicle.model} (registration '
            '${registrationNumber == null || registrationNumber.isEmpty ? '—' : registrationNumber})? '
            'Cars with booking, rental, maintenance, or damage history are '
            'archived instead of permanently deleted.',
        confirmLabel: 'Delete car',
        isDestructive: true,
        icon: Icons.delete_outline,
      );
      if (!mounted) return;
      if (!confirmed) return;

      setState(() => _deleting = true);
      final result = await _repository.deleteVehicle(widget.vehicleId);
      if (!mounted) return;
      leavingScreen = true;
      Navigator.of(context).pop(
        result.archived
            ? VehicleDeletionOutcome.archived
            : VehicleDeletionOutcome.deleted,
      );
    } on VehicleDeletionException catch (error) {
      if (!mounted) return;
      switch (error.kind) {
        case VehicleDeletionFailure.notFound:
          leavingScreen = true;
          Navigator.of(context).pop(VehicleDeletionOutcome.alreadyDeleted);
        case VehicleDeletionFailure.blocked:
          _showDeletionError(error.message);
        case VehicleDeletionFailure.forbidden:
          _showDeletionError("You don't have permission to delete this car.");
        case VehicleDeletionFailure.unauthorized:
          _showDeletionError('Your staff session expired. Sign in again.');
          await widget.onSignIn();
          if (!mounted) return;
          if (apiClient.hasSession) {
            await _load();
            if (!mounted) return;
          }
        case VehicleDeletionFailure.network:
          _showDeletionError(error.message, retryable: true);
        case VehicleDeletionFailure.other:
          _showDeletionError(error.message);
      }
    } on FormatException catch (error) {
      if (!mounted) return;
      _showDeletionError(error.message);
    } finally {
      if (mounted && !leavingScreen) {
        setState(() {
          _deleting = false;
          _deleteFlowActive = false;
        });
      }
    }
  }

  void _showDeletionError(String message, {bool retryable = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: retryable
            ? SnackBarAction(
                label: 'Retry',
                onPressed: () => unawaited(_deleteVehicle()),
              )
            : null,
      ),
    );
  }

  String get _vehicleTitle {
    final brand = _vehicle?.brand ?? widget.initialBrand ?? '';
    final model = _vehicle?.model ?? widget.initialModel ?? '';
    return '$brand $model'.trim();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          backgroundColor: const Color(0xfff5f5fc),
          appBar: AppBar(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: _deleteFlowActive
                  ? null
                  : () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back),
            ),
            titleSpacing: 0,
            title: Row(
              children: [
                Image.asset('assets/images/logo.png', height: 34),
                const SizedBox(width: 8),
                Text(
                  'Finovo',
                  style: AppTextStyles.heading6.copyWith(
                    color: AppColors.white,
                  ),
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
              padding: const EdgeInsets.fromLTRB(15, 12, 15, 24),
              child: _error != null
                  ? _errorView()
                  : _loading && _vehicle == null
                  ? _loadingView()
                  : _vehicle == null
                  ? _loadingView()
                  : _details(_vehicle!),
            ),
          ),
        ),
        if (_deleting) ...[
          const ModalBarrier(dismissible: false, color: Color(0x66000000)),
          Center(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(strokeWidth: 2),
                    SizedBox(height: 12),
                    Text('Deleting or archiving vehicle...'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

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
                OutlinedButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Back to Cars'),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _breadcrumb(vehicle),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                _vehicleTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.heading5.copyWith(fontSize: 17),
              ),
            ),
            const SizedBox(width: 6),
            VehicleStatusChip(status: vehicle.status ?? 'UNKNOWN'),
            const SizedBox(width: 6),
            SizedBox(
              height: 34,
              child: FilledButton.icon(
                onPressed: _deleteFlowActive ? null : () => _openEdit(vehicle),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.secondary50,
                  foregroundColor: AppColors.textPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                ),
                icon: const Icon(Icons.edit_outlined, size: 14),
                label: const Text('Edit', style: TextStyle(fontSize: 11)),
              ),
            ),
            if (apiClient.canDeleteVehicles) ...[
              const SizedBox(width: 5),
              SizedBox(
                key: const Key('delete-vehicle'),
                height: 34,
                child: OutlinedButton.icon(
                  onPressed: _deleteFlowActive ? null : _deleteVehicle,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                  ),
                  icon: const Icon(Icons.delete_outline, size: 14),
                  label: const Text('Delete', style: TextStyle(fontSize: 11)),
                ),
              ),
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
        const SizedBox(height: 12),
        _PhotoCarousel(
          photos: vehicle.photos,
          activePage: _activePhoto,
          onPageChanged: (page) => setState(() => _activePhoto = page),
        ),
        const SizedBox(height: 10),
        _infoCards(vehicle),
        const SizedBox(height: 12),
        _specifications(vehicle),
        const SizedBox(height: 10),
        _notes(vehicle),
      ],
    );
  }

  Widget _breadcrumb(VehicleDetail vehicle) {
    final name = '${vehicle.brand} ${vehicle.model}'.trim();
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 5,
      children: [
        InkWell(
          onTap: () => Navigator.of(context).maybePop(),
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              'Cars',
              style: AppTextStyles.subtitle3.copyWith(
                fontSize: 9,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
        const Icon(
          Icons.chevron_right,
          size: 13,
          color: AppColors.textSecondary,
        ),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.subtitle3.copyWith(
            fontSize: 9,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _infoCards(VehicleDetail vehicle) => Row(
    children: [
      Expanded(
        child: _InfoCard(
          icon: Icons.badge_outlined,
          label: 'REGISTRATION PLATE',
          value: vehicle.registrationNumber ?? '—',
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: _InfoCard(
          icon: Icons.directions_car_outlined,
          label: 'CATEGORY',
          value: vehicle.category?.name ?? '—',
          subtitle: vehicle.brand,
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: _InfoCard(
          icon: Icons.payments_outlined,
          label: 'DAILY RATE',
          value: vehicle.dailyRate == null
              ? '—'
              : '\$${formatVehicleRate(vehicle.dailyRate!, fixedDecimals: true)}',
          subtitle: vehicle.dailyRate == null ? null : '/day',
        ),
      ),
    ],
  );

  Widget _specifications(VehicleDetail vehicle) {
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
      _SpecValue(Icons.palette_outlined, 'Color', vehicle.color ?? '—'),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _CardIcon(icon: Icons.settings_outlined),
              const SizedBox(width: 8),
              Text('Specifications', style: AppTextStyles.heading6),
              const Spacer(),
              Flexible(
                child: Text(
                  'Key details about this vehicle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: AppTextStyles.subtitle3.copyWith(
                    fontSize: 8,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 280) {
                return Column(
                  children: [
                    _SpecColumn(values: left),
                    const Divider(height: 12),
                    _SpecColumn(values: right),
                  ],
                );
              }
              return Row(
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
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _notes(VehicleDetail vehicle) {
    final notes = vehicle.notes?.trim();
    return _DetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _CardIcon(icon: Icons.description_outlined),
              const SizedBox(width: 8),
              Text('Notes', style: AppTextStyles.heading6),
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
              style: AppTextStyles.subtitle3.copyWith(
                fontSize: 10,
                height: 1.5,
                color: AppColors.textSecondary,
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
    required this.onPageChanged,
  });

  final List<VehicleDetailPhoto> photos;
  final int activePage;
  final ValueChanged<int> onPageChanged;

  @override
  State<_PhotoCarousel> createState() => _PhotoCarouselState();
}

class _PhotoCarouselState extends State<_PhotoCarousel> {
  late final PageController _controller = PageController(
    initialPage: widget.activePage,
  );

  @override
  void didUpdateWidget(covariant _PhotoCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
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

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: SizedBox(
        height: 190,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photos.isEmpty)
              const _PhotoPlaceholder()
            else
              PageView.builder(
                controller: _controller,
                itemCount: photos.length,
                onPageChanged: widget.onPageChanged,
                itemBuilder: (context, index) => _VehicleNetworkImage(
                  url: photos[index].url,
                  fit: BoxFit.cover,
                ),
              ),
            if (photos.isNotEmpty)
              Positioned(
                top: 9,
                left: 9,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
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
            if (photos.length > 1)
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
            if (photos.isNotEmpty)
              Positioned(
                right: 8,
                bottom: 8,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.open_in_full, size: 12),
                  label: const Text(
                    'View larger',
                    style: TextStyle(fontSize: 9),
                  ),
                ),
              ),
          ],
        ),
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
            child: IconButton(
              tooltip: 'Close photo viewer',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close, color: AppColors.white),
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
  });

  final String url;
  final BoxFit fit;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Image.network(
    url,
    fit: fit,
    errorBuilder: (context, error, stackTrace) =>
        _PhotoPlaceholder(background: background, foreground: foreground),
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
  });

  final Color background;
  final Color foreground;
  final bool showProgress;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: background,
    child: Center(
      child: showProgress
          ? CircularProgressIndicator(
              strokeWidth: 2,
              color: foreground.withValues(alpha: .65),
            )
          : Icon(Icons.directions_car_outlined, size: 52, color: foreground),
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.label,
    required this.value,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Container(
    height: 70,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.white,
      border: Border.all(color: const Color(0xffe4d8ed)),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: AppColors.primary),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.subtitle3.copyWith(
                  fontSize: 6,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const Spacer(),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.subtitle3.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.subtitle3.copyWith(
              fontSize: 7,
              color: AppColors.textSecondary,
            ),
          ),
      ],
    ),
  );
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(11),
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
  const _SpecColumn({required this.values});

  final List<_SpecValue> values;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var index = 0; index < values.length; index++) ...[
        _SpecRow(spec: values[index]),
        if (index != values.length - 1)
          const Divider(height: 1, color: Color(0xfff0edf2)),
      ],
    ],
  );
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.spec});

  final _SpecValue spec;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(spec.icon, size: 13, color: AppColors.textPrimary),
        const SizedBox(width: 5),
        Expanded(
          flex: 5,
          child: Text(
            spec.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.subtitle3.copyWith(
              fontSize: 9,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 4),
        if (spec.indicatorColor != null) ...[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: spec.indicatorColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
        ],
        Flexible(
          flex: 4,
          child: Text(
            spec.value,
            textAlign: TextAlign.right,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.subtitle3.copyWith(
              fontSize: 9,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );
}
