// Cliente HTTP do hub (contrato DAT-01). Usa só dart:io: nenhuma dependência externa.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'hub_endpoint.dart';
import 'models.dart';

abstract class HubClient {
  Future<HubInfo> info();
  Future<HubSnapshot> status({String? voterId});
  Future<HubSnapshot> vote({
    required String voterId,
    required double value,
    required TempUnit unit,
    String locale = 'pt-BR',
  });
  void close();
}

class HttpHubClient implements HubClient {
  HttpHubClient(
    this.endpoint, {
    this.timeout = const Duration(seconds: 4),
    HttpClient? client,
  }) : _client = client ?? HttpClient() {
    _client.connectionTimeout = timeout;
  }

  final HubEndpoint endpoint;
  final Duration timeout;
  final HttpClient _client;

  Uri _uri(String path, [Map<String, String>? query]) => endpoint.apiBase
      .replace(path: '${endpoint.apiBase.path}$path', queryParameters: query);

  @override
  Future<HubInfo> info() async {
    final json = await _send('GET', _uri('/info'));
    return _decode(() => HubInfo.fromJson(json));
  }

  @override
  Future<HubSnapshot> status({String? voterId}) async {
    final json = await _send(
      'GET',
      _uri('/status', voterId == null ? null : {'voter_id': voterId}),
    );
    return _decode(() => HubSnapshot.fromJson(json));
  }

  @override
  Future<HubSnapshot> vote({
    required String voterId,
    required double value,
    required TempUnit unit,
    String locale = 'pt-BR',
  }) async {
    if (!value.isFinite) {
      throw const HubError('not_a_number', 'Valor inválido.');
    }
    final json = await _send(
      'POST',
      _uri('/vote'),
      body: {
        'voter_id': voterId,
        'value': value,
        'unit': unit.code,
        'locale': locale,
      },
    );
    return _decode(() => HubSnapshot.fromJson(json));
  }

  @override
  void close() => _client.close(force: true);

  T _decode<T>(T Function() parse) {
    try {
      return parse();
    } on TypeError {
      throw const HubError('bad_response', 'Resposta inesperada do hub.');
    }
  }

  Future<Map<String, dynamic>> _send(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final request = await _client.openUrl(method, uri).timeout(timeout);
      if (body != null) {
        // O hub (http.server do Python) não entende corpo "chunked": precisa de Content-Length.
        final bytes = utf8.encode(jsonEncode(body));
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(timeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(timeout);

      Map<String, dynamic>? json;
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map<String, dynamic>) json = decoded;
      } on FormatException {
        json = null;
      }

      if (response.statusCode == 200) {
        if (json == null) {
          throw const HubError('bad_response', 'Resposta inesperada do hub.');
        }
        return json;
      }
      final error = json?['error'];
      if (error is Map<String, dynamic> && error['code'] is String) {
        throw HubError(
          error['code'] as String,
          (error['message'] as String?) ?? '',
          httpStatus: response.statusCode,
        );
      }
      throw HubError(
        'bad_response',
        'HTTP ${response.statusCode}',
        httpStatus: response.statusCode,
      );
    } on HubError {
      rethrow;
    } on TimeoutException {
      throw const HubError('unreachable', 'Tempo esgotado ao falar com o hub.');
    } on SocketException catch (e) {
      throw HubError('unreachable', e.message);
    } on HttpException catch (e) {
      throw HubError('unreachable', e.message);
    } on HandshakeException catch (e) {
      throw HubError('unreachable', e.message);
    }
  }
}
