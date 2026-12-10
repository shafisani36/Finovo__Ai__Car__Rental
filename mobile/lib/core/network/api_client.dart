import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class BackendUrlNotConfiguredException implements Exception {
  const BackendUrlNotConfiguredException();

  @override
  String toString() =>
      'Backend URL is not configured. Set FINOVO_API_BASE_URL to an HTTPS URL '
      'and rebuild the release app.';
}

abstract interface class SessionStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _FlutterSecureSessionStorage implements SessionStorage {
  const _FlutterSecureSessionStorage();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class ApiClient {
  ApiClient({http.Client? client, Uri? baseUri, SessionStorage? sessionStorage})
    : _httpClient = client ?? http.Client(),
      _sessionStorage = sessionStorage ?? const _FlutterSecureSessionStorage(),
      _baseUri = baseUri ?? _defaultBaseUri() {
    if (_baseUri.scheme != 'http' && _baseUri.scheme != 'https') {
      throw ArgumentError.value(_baseUri, 'baseUri', 'Must use HTTP or HTTPS.');
    }
    if (kReleaseMode && _baseUri.scheme != 'https') {
      throw StateError('FINOVO_API_BASE_URL must use HTTPS in release builds.');
    }
  }

  static Uri _defaultBaseUri() {
    const configuredUrl = String.fromEnvironment(
      'FINOVO_API_BASE_URL',
      defaultValue: '',
    );
    if (configuredUrl.isEmpty) {
      if (kReleaseMode) throw const BackendUrlNotConfiguredException();
      return Uri.parse('http://localhost:5000/api/v1');
    }
    return Uri.parse(configuredUrl);
  }

  final http.Client _httpClient;
  final SessionStorage _sessionStorage;
  final Uri _baseUri;
  final Map<String, String> _cookies = {};
  String? _accessToken;
  Future<void>? _refreshFuture;
  int? _refreshGeneration;
  int _sessionGeneration = 0;
  Future<void> _storageQueue = Future<void>.value();
  static const _cookiesKey = 'finovo_session_cookies';

  int get sessionGeneration => _sessionGeneration;

  bool isCurrentSessionGeneration(int generation) =>
      generation == _sessionGeneration;

  int beginSignIn() {
    _sessionGeneration++;
    _accessToken = null;
    _cookies.clear();
    return _sessionGeneration;
  }

  Future<void> persistSession({int? generation}) async {
    final expectedGeneration = generation ?? _sessionGeneration;
    final serializedCookies = jsonEncode(_cookies);
    try {
      await _withStorage(() async {
        if (expectedGeneration != _sessionGeneration) return;
        await _sessionStorage.write(_cookiesKey, serializedCookies);
      });
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Could not persist session cookies: $error');
      }
    }
  }

  Future<bool> restoreSession() async {
    final generation = _sessionGeneration;
    final saved = await _withStorage(() => _sessionStorage.read(_cookiesKey));
    if (generation != _sessionGeneration) return false;
    if (saved == null || saved.isEmpty) return false;
    try {
      final decoded = jsonDecode(saved);
      if (decoded is! Map) return false;
      if (generation != _sessionGeneration) return false;
      _cookies
        ..clear()
        ..addAll(decoded.map((k, v) => MapEntry('$k', '$v')));
      await _refreshAccessToken(generation: generation);
      return generation == _sessionGeneration && hasSession;
    } on ApiException {
      return false;
    }
  }

  bool get hasSession => _accessToken != null;

  bool setAccessToken(String token, {int? generation}) {
    if (generation != null && generation != _sessionGeneration) return false;
    _accessToken = token;
    return true;
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParameters,
  }) => _request('GET', path, queryParameters: queryParameters);

  Future<Map<String, dynamic>> post(String path, Map<String, Object?> body) =>
      _request('POST', path, body: body);

  Future<Map<String, dynamic>> put(String path, Map<String, Object?> body) =>
      _request('PUT', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _request('DELETE', path);

  bool get canDeleteVehicles {
    final token = _accessToken;
    if (token == null) return false;
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) return false;
      final roles = payload['roles'];
      return roles is List &&
          roles.any(
            (role) =>
                role is String &&
                const {'ADMIN', 'SUPER_ADMIN', 'FLEET_MANAGER'}.contains(role),
          );
    } on FormatException {
      return false;
    } on ArgumentError {
      return false;
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? queryParameters,
    bool refreshOnUnauthorized = true,
  }) async {
    final generation = _sessionGeneration;
    var response = await _send(
      method,
      path,
      body,
      queryParameters: queryParameters,
    );
    if (generation != _sessionGeneration) {
      throw const ApiException('The session changed while the request was in progress.');
    }
    if (response.statusCode == 401 &&
        refreshOnUnauthorized &&
        _accessToken != null &&
        path != '/auth/login') {
      await _refreshAccessToken(generation: generation);
      if (generation != _sessionGeneration) {
        throw const ApiException(
          'The session changed while the request was in progress.',
        );
      }
      response = await _send(
        method,
        path,
        body,
        queryParameters: queryParameters,
      );
      if (generation != _sessionGeneration) {
        throw const ApiException(
          'The session changed while the request was in progress.',
        );
      }
    }
    return _decodeResponse(response);
  }

  Future<http.Response> _send(
    String method,
    String path,
    Map<String, Object?>? body, {
    Map<String, String>? queryParameters,
  }) async {
    final generation = _sessionGeneration;
    final request =
        http.Request(method, _resolve(path, queryParameters: queryParameters))
          ..headers['Accept'] = 'application/json'
          ..headers['X-Correlation-Id'] =
              'mobile_${DateTime.now().microsecondsSinceEpoch}';

    final token = _accessToken;
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (_cookies.isNotEmpty) {
      request.headers['Cookie'] = _cookies.entries
          .map((entry) => '${entry.key}=${entry.value}')
          .join('; ');
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    try {
      final response = await http.Response.fromStream(
        await _httpClient.send(request),
      ).timeout(const Duration(seconds: 90));
      if (generation == _sessionGeneration) {
        _rememberCookies(response.headers['set-cookie']);
      }
      return response;
    } on TimeoutException {
      throw const ApiException(
        'The request timed out. Check your connection and try again.',
      );
    } on http.ClientException catch (error) {
      throw ApiException('Could not reach the Finovo server: ${error.message}');
    }
  }

  Uri _resolve(String path, {Map<String, String>? queryParameters}) {
    final prefix = _baseUri.path.endsWith('/')
        ? _baseUri.path.substring(0, _baseUri.path.length - 1)
        : _baseUri.path;
    final endpoint = Uri.parse(path);
    final suffix = endpoint.path.startsWith('/')
        ? endpoint.path
        : '/${endpoint.path}';
    final query = {...endpoint.queryParameters, ...?queryParameters};
    return _baseUri.replace(
      path: '$prefix$suffix',
      query: query.isEmpty ? null : Uri(queryParameters: query).query,
      fragment: null,
    );
  }

  Uri get serverOrigin =>
      _baseUri.replace(path: '', query: null, fragment: null);

  Map<String, dynamic> _decodeResponse(http.Response response) {
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw ApiException(
        response.statusCode >= 200 && response.statusCode < 300
            ? 'The server returned an invalid response.'
            : 'The server returned an unexpected error (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        'The server returned an unexpected response.',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded['error'];
      final errorMap = error is Map<String, dynamic> ? error : null;
      final message = errorMap?['message'] ?? decoded['message'];
      throw ApiException(
        message is String
            ? message
            : 'The server returned an error (${response.statusCode}).',
        statusCode: response.statusCode,
        code: errorMap?['code'] is String ? errorMap!['code'] as String : null,
      );
    }
    return decoded;
  }

  void _rememberCookies(String? header) {
    if (header == null || header.isEmpty) return;
    final matches = RegExp(r'(?:^|,\s*)([^=;,\s]+)=([^;,\s]+)')
        .allMatches(header);
    for (final match in matches) {
      final name = match.group(1);
      final value = match.group(2);
      if (name != null && value != null) _cookies[name] = value;
    }
  }

  Future<void> _refreshAccessToken({required int generation}) {
    if (generation != _sessionGeneration) return Future<void>.value();
    final pendingRefresh = _refreshFuture;
    if (pendingRefresh != null && _refreshGeneration == generation) {
      return pendingRefresh;
    }

    final refresh = _performRefresh(generation);
    _refreshFuture = refresh;
    _refreshGeneration = generation;
    return refresh.whenComplete(() {
      if (identical(_refreshFuture, refresh)) {
        _refreshFuture = null;
        _refreshGeneration = null;
      }
    });
  }

  Future<void> _performRefresh(int generation) async {
    try {
      final response = await _send('POST', '/auth/refresh', const {});
      final payload = _decodeResponse(response);
      final token = payload['accessToken'];
      if (token is! String || token.isEmpty) {
        throw const ApiException(
          'The server did not return a refreshed token.',
        );
      }
      if (generation != _sessionGeneration) return;
      _accessToken = token;
      await persistSession(generation: generation);
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        await _clearSessionForGeneration(generation);
        throw const ApiException(
          'Your staff session has expired. Please sign in again.',
          statusCode: 401,
        );
      }
      rethrow;
    }
  }

  Future<void> logout() async {
    final generation = ++_sessionGeneration;
    try {
      if (_accessToken != null) {
        await _request(
          'POST',
          '/auth/logout',
          body: const {},
          refreshOnUnauthorized: false,
        );
      }
    } finally {
      await _clearSessionForGeneration(
        generation,
        incrementGeneration: false,
      );
    }
  }

  Future<void> clearSession() =>
      _clearSessionForGeneration(_sessionGeneration);

  Future<void> _clearSessionForGeneration(
    int generation, {
    bool incrementGeneration = true,
  }) async {
    if (generation != _sessionGeneration) return;
    final storageGeneration = incrementGeneration
        ? ++_sessionGeneration
        : generation;
    _accessToken = null;
    _cookies.clear();
    await _withStorage(() async {
      if (storageGeneration != _sessionGeneration) return;
      await _sessionStorage.delete(_cookiesKey);
    });
  }

  Future<T> _withStorage<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    _storageQueue = _storageQueue.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }
}

final apiClient = ApiClient();
