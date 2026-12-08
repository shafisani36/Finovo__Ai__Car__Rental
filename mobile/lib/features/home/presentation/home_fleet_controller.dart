import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../add_vehicle/data/add_vehicle_repository.dart';
import '../data/home_fleet_repository.dart';
import '../models/vehicle_list_item.dart';
import '../models/vehicle_stats.dart';

class HomeFleetController extends ChangeNotifier {
  HomeFleetController({required this.repository});

  static const int pageSize = 5;

  final HomeFleetRepository repository;
  int _requestId = 0;
  int _accountGeneration = 0;
  int _statsRequestId = 0;
  Future<void>? _statsFuture;
  Future<List<VehicleCategory>>? _categoriesFuture;
  bool _categoriesLoaded = false;
  bool _correctEmptyPageAfterLoad = false;
  final Map<String, _ArchivedVehicleRecord> _archivedVehicles = {};
  bool loading = false;
  Object? error;
  Object? statsError;
  Object? categoriesError;
  VehicleStats? stats;
  List<VehicleListItem> vehicles = const [];
  List<VehicleCategory> categories = const [];
  int page = 1;
  int total = 0;
  int totalPages = 0;
  String search = '';
  String? categoryId;
  String? status;

  bool get requiresSignIn =>
      _isUnauthorized(error) ||
      _isUnauthorized(statsError) ||
      _isUnauthorized(categoriesError);

  bool get hasActiveFilters =>
      search.isNotEmpty || categoryId != null || status != null;

  Future<void> refresh() => load();

  Future<void> load({bool refreshStats = true}) async {
    final requestId = ++_requestId;
    loading = true;
    error = null;
    notifyListeners();
    final tasks = <Future<void>>[_loadVehicles(requestId), _loadCategories()];
    if (refreshStats) {
      tasks.add(_refreshStats());
    } else {
      final pending = _statsFuture;
      if (pending != null) tasks.add(pending);
    }
    await Future.wait(tasks);
    if (requestId != _requestId) return;
    _correctEmptyPageAfterLoad = false;
    loading = false;
    notifyListeners();
  }

  Future<void> _loadVehicles(int requestId) async {
    try {
      var pageResult = await _fetchCurrentPage();
      if (requestId != _requestId) return;
      _applyPage(pageResult);
      final lastPage = totalPages < 1 ? 1 : totalPages;
      if (page > lastPage) {
        page = lastPage;
        pageResult = await _fetchCurrentPage();
        if (requestId != _requestId) return;
        _applyPage(pageResult);
      }
      while (_correctEmptyPageAfterLoad && page > 1 && vehicles.isEmpty) {
        page--;
        pageResult = await _fetchCurrentPage();
        if (requestId != _requestId) return;
        _applyPage(pageResult);
      }
    } on Exception catch (loadError) {
      if (requestId == _requestId) error = loadError;
    }
  }

  Future<void> _loadCategories() async {
    if (_categoriesLoaded) return;
    final generation = _accountGeneration;
    late final Future<List<VehicleCategory>> request;
    try {
      request = _categoriesFuture ??= repository.fetchCategories();
    } on Exception catch (loadError) {
      if (generation == _accountGeneration) categoriesError = loadError;
      return;
    }
    try {
      final result = await request;
      if (generation != _accountGeneration ||
          !identical(_categoriesFuture, request)) {
        return;
      }
      categories = List.unmodifiable(result);
      categoriesError = null;
      _categoriesLoaded = true;
    } on Exception catch (loadError) {
      if (generation == _accountGeneration) categoriesError = loadError;
    } finally {
      if (identical(_categoriesFuture, request)) _categoriesFuture = null;
    }
  }

  Future<void> _refreshStats() {
    final pending = _statsFuture;
    if (pending != null) return pending;

    final generation = _accountGeneration;
    final requestId = ++_statsRequestId;
    final request = Future<void>.microtask(() async {
      try {
        final result = await repository.fetchVehicleStats();
        if (generation != _accountGeneration) return;
        stats = result;
        statsError = null;
      } on Exception catch (loadError) {
        if (generation == _accountGeneration) statsError = loadError;
      } finally {
        if (requestId == _statsRequestId) _statsFuture = null;
      }
    });
    _statsFuture = request;
    return request;
  }

  Future<void> setSearch(String value) async {
    final nextSearch = value.trim();
    if (search == nextSearch) return;
    search = nextSearch;
    page = 1;
    await load(refreshStats: false);
  }

  Future<void> setCategory(String? value) async {
    if (categoryId == value) return;
    categoryId = value;
    page = 1;
    await load(refreshStats: false);
  }

  Future<void> setStatus(String? value) async {
    if (status == value) return;
    status = value;
    page = 1;
    await load(refreshStats: false);
  }

  Future<void> setPage(int value) async {
    final target = value.clamp(1, totalPages < 1 ? 1 : totalPages).toInt();
    if (page == target || loading) return;
    page = target;
    await load(refreshStats: false);
  }

  Future<void> resetFilters() async {
    search = '';
    categoryId = null;
    status = null;
    page = 1;
    await load(refreshStats: false);
  }

  void clearAccountState() {
    _requestId++;
    _accountGeneration++;
    _statsRequestId++;
    _statsFuture = null;
    _categoriesFuture = null;
    _categoriesLoaded = false;
    _correctEmptyPageAfterLoad = false;
    _archivedVehicles.clear();
    loading = false;
    error = null;
    statsError = null;
    categoriesError = null;
    stats = null;
    vehicles = const [];
    categories = const [];
    page = 1;
    total = 0;
    totalPages = 0;
    search = '';
    categoryId = null;
    status = null;
    notifyListeners();
  }

  void excludeArchivedVehicle(VehicleListItem vehicle) {
    _archivedVehicles[vehicle.id] = _ArchivedVehicleRecord(
      vehicle: vehicle,
      search: search,
      categoryId: categoryId,
    );
    if (vehicles.any((item) => item.id == vehicle.id)) {
      vehicles = List.unmodifiable(
        vehicles.where((item) => item.id != vehicle.id),
      );
      total = (total - 1).clamp(0, 1 << 30).toInt();
      totalPages = _pageCount(total);
      _correctEmptyPageAfterLoad = vehicles.isEmpty;
    }
    notifyListeners();
  }

  Future<VehicleListPage> _fetchCurrentPage() => repository.fetchVehicles(
    page: page,
    limit: pageSize,
    search: search,
    categoryId: categoryId,
    status: status,
  );

  void _applyPage(VehicleListPage result) {
    final hiddenCount = _archivedVehicles.values
        .where(_matchesCurrentFilters)
        .length;
    vehicles = List.unmodifiable(
      result.vehicles.where(
        (vehicle) => !_archivedVehicles.containsKey(vehicle.id),
      ),
    );
    total = (result.pagination.total - hiddenCount).clamp(0, 1 << 30).toInt();
    totalPages = _pageCount(total);
  }

  bool _matchesCurrentFilters(_ArchivedVehicleRecord archived) {
    if (status != null) return false;
    if (categoryId != null && categoryId != archived.categoryId) return false;
    if (search.isEmpty) return true;
    if (search == archived.search) return true;

    final query = search.toLowerCase();
    return archived.vehicle.brand.toLowerCase().contains(query) ||
        archived.vehicle.model.toLowerCase().contains(query) ||
        archived.vehicle.registrationNumber.toLowerCase().contains(query);
  }

  int _pageCount(int count) =>
      count == 0 ? 0 : (count + pageSize - 1) ~/ pageSize;

  bool _hasUnauthorizedStatus(Object? value) =>
      value is ApiException && value.statusCode == 401;

  bool _isUnauthorized(Object? value) =>
      value is Exception && _hasUnauthorizedStatus(value);
}

class _ArchivedVehicleRecord {
  const _ArchivedVehicleRecord({
    required this.vehicle,
    required this.search,
    required this.categoryId,
  });

  final VehicleListItem vehicle;
  final String search;
  final String? categoryId;
}

List<int> paginationWindow(int currentPage, int totalPages, {int size = 5}) {
  if (totalPages <= 0 || size <= 0) return const [];
  final count = totalPages < size ? totalPages : size;
  final start = (currentPage - count ~/ 2)
      .clamp(1, totalPages - count + 1)
      .toInt();
  return List<int>.generate(count, (index) => start + index);
}
