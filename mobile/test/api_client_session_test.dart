import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/auth/data/auth_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a slow restore cannot replace a newer sign-in', () async {
    final refreshStarted = Completer<void>();
    final refreshResponse = Completer<http.Response>();
    final storage = _MemorySessionStorage(
      value: jsonEncode({'finovo_refresh': 'old-refresh'}),
    );
    final transport = _ControlledClient((method, url, _, _) {
      if (url.path.endsWith('/auth/refresh')) {
        refreshStarted.complete();
        return refreshResponse.future;
      }
      if (url.path.endsWith('/auth/login')) {
        return Future.value(_loginResponse());
      }
      return Future.value(_successResponse());
    });
    final client = ApiClient(
      client: transport,
      sessionStorage: storage,
      baseUri: Uri.parse('https://api.example.test/api/v1'),
    );

    final restoring = client.restoreSession();
    await refreshStarted.future;
    await AuthRepository(client: client).signIn(
      email: 'staff@example.test',
      password: 'password',
    );
    refreshResponse.complete(
      http.Response(
        jsonEncode({'success': true, 'accessToken': 'old-access'}),
        200,
        headers: {'set-cookie': 'finovo_refresh=old-refresh-2; HttpOnly'},
      ),
    );

    expect(await restoring, isFalse);
    await client.get('/vehicles');
    expect(transport.requests.last.headers['Authorization'], 'Bearer new-access');
    expect(transport.requests.last.headers['Cookie'], contains('new-refresh'));
    expect(jsonDecode(storage.value!), {'finovo_refresh': 'new-refresh'});
  });

  test('an expired restore cannot clear a login started while it was pending', () async {
    final refreshStarted = Completer<void>();
    final refreshResponse = Completer<http.Response>();
    final storage = _MemorySessionStorage(
      value: jsonEncode({'finovo_refresh': 'old-refresh'}),
    );
    final transport = _ControlledClient((method, url, _, _) {
      if (url.path.endsWith('/auth/refresh')) {
        refreshStarted.complete();
        return refreshResponse.future;
      }
      if (url.path.endsWith('/auth/login')) {
        return Future.value(_loginResponse());
      }
      return Future.value(_successResponse());
    });
    final client = ApiClient(
      client: transport,
      sessionStorage: storage,
      baseUri: Uri.parse('https://api.example.test/api/v1'),
    );

    final restoring = client.restoreSession();
    await refreshStarted.future;
    await AuthRepository(client: client).signIn(
      email: 'staff@example.test',
      password: 'password',
    );
    refreshResponse.complete(
      http.Response(
        jsonEncode({
          'success': false,
          'error': {'message': 'Expired'},
        }),
        401,
      ),
    );

    expect(await restoring, isFalse);
    expect(client.hasSession, isTrue);
    expect(jsonDecode(storage.value!), {'finovo_refresh': 'new-refresh'});
    await client.get('/vehicles');
    expect(transport.requests.last.headers['Authorization'], 'Bearer new-access');
  });

  test('an expired stored session is cleared', () async {
    final storage = _MemorySessionStorage(
      value: jsonEncode({'finovo_refresh': 'expired-refresh'}),
    );
    final client = ApiClient(
      client: _ControlledClient(
        (_, url, _, _) => Future.value(
          http.Response(
            jsonEncode({
              'success': false,
              'error': {'message': 'Expired'},
            }),
            401,
          ),
        ),
      ),
      sessionStorage: storage,
      baseUri: Uri.parse('https://api.example.test/api/v1'),
    );

    expect(await client.restoreSession(), isFalse);
    expect(client.hasSession, isFalse);
    expect(storage.value, isNull);
    expect(storage.deleteCount, 1);
  });

  test('session storage write failures do not break an active session', () async {
    final storage = _MemorySessionStorage()
      ..writeFailure = StateError('storage unavailable');
    final client = ApiClient(
      client: _ControlledClient(
        (_, _, _, _) => Future.value(_successResponse()),
      ),
      sessionStorage: storage,
      baseUri: Uri.parse('https://api.example.test/api/v1'),
    )..setAccessToken('active-access');

    await expectLater(client.persistSession(), completes);
    expect(client.hasSession, isTrue);
    expect(storage.writeCount, 1);
  });
}

http.Response _loginResponse() => http.Response(
  jsonEncode({
    'success': true,
    'accessToken': 'new-access',
    'user': {
      'roles': ['ADMIN'],
    },
  }),
  200,
  headers: {'set-cookie': 'finovo_refresh=new-refresh; HttpOnly'},
);

http.Response _successResponse() =>
    http.Response(jsonEncode({'success': true}), 200);

class _MemorySessionStorage implements SessionStorage {
  _MemorySessionStorage({this.value});

  String? value;
  Object? writeFailure;
  int writeCount = 0;
  int deleteCount = 0;

  @override
  Future<String?> read(String key) async => value;

  @override
  Future<void> write(String key, String value) async {
    writeCount++;
    final failure = writeFailure;
    if (failure != null) throw failure;
    this.value = value;
  }

  @override
  Future<void> delete(String key) async {
    deleteCount++;
    value = null;
  }
}

class _RecordedRequest {
  const _RecordedRequest({
    required this.method,
    required this.url,
    required this.headers,
  });

  final String method;
  final Uri url;
  final Map<String, String> headers;
}

class _ControlledClient extends http.BaseClient {
  _ControlledClient(this.respond);

  final Future<http.Response> Function(
    String method,
    Uri url,
    Map<String, String> headers,
    String body,
  ) respond;
  final requests = <_RecordedRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().bytesToString();
    requests.add(
      _RecordedRequest(
        method: request.method,
        url: request.url,
        headers: Map<String, String>.from(request.headers),
      ),
    );
    final response = await respond(
      request.method,
      request.url,
      Map<String, String>.from(request.headers),
      body,
    );
    return http.StreamedResponse(
      Stream.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
    );
  }
}
