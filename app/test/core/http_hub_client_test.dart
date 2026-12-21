import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dairmocracy/core/hub_client.dart';
import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:dairmocracy/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Handler = Future<void> Function(HttpRequest request, String body);

const Map<String, dynamic> snapshotJson = {
  'ac_state': 'on',
  'setpoint_c': 22.5,
  'voters': 3,
  'range_c': {'min': 14.0, 'max': 30.0},
  'your_vote_c': 23.0,
};

Future<void> reply(HttpRequest r, int status, Object body) async {
  r.response.statusCode = status;
  r.response.headers.contentType = ContentType.json;
  r.response.write(body is String ? body : jsonEncode(body));
  await r.response.close();
}

/// Sobe um "hub de mentira" em localhost e devolve o endereço dele.
Future<(HttpServer, HubEndpoint)> startStub(Handler handler) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    final body = await utf8.decodeStream(request);
    await handler(request, body);
  });
  return (
    server,
    HubEndpoint(host: '127.0.0.1', port: server.port, name: 'stub'),
  );
}

void main() {
  late HttpServer server;
  late HubClient client;

  Future<void> setUpStub(
    Handler handler, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final (s, endpoint) = await startStub(handler);
    server = s;
    client = HttpHubClient(endpoint, timeout: timeout);
  }

  tearDown(() async {
    client.close();
    await server.close(force: true);
  });

  test('info(): chama GET /api/v1/info e lê a identidade', () async {
    String? method;
    String? path;
    await setUpStub((r, body) async {
      method = r.method;
      path = r.uri.path;
      await reply(r, 200, {
        'service': 'dairmocracy-hub',
        'api_version': 1,
        'name': 'Sala 3',
      });
    });
    final info = await client.info();
    expect(method, equals('GET'));
    expect(path, equals('/api/v1/info'));
    expect(info.isDairmocracyHub, isTrue);
    expect(info.name, equals('Sala 3'));
  });

  test('status(): envia voter_id na query e lê o snapshot', () async {
    String? query;
    await setUpStub((r, body) async {
      query = r.uri.queryParameters['voter_id'];
      await reply(r, 200, snapshotJson);
    });
    final snap = await client.status(voterId: 'pessoa-0001');
    expect(query, equals('pessoa-0001'));
    expect(snap.setpointC, equals(22.5));
    expect(snap.voters, equals(3));
    expect(snap.yourVoteC, equals(23.0));
  });

  test('status() sem voter_id não manda query', () async {
    Map<String, String>? params;
    await setUpStub((r, body) async {
      params = r.uri.queryParameters;
      await reply(r, 200, snapshotJson);
    });
    await client.status();
    expect(params, isEmpty);
  });

  test(
    'vote(): corpo JSON correto, com Content-Length (sem chunked)',
    () async {
      Map<String, dynamic>? sent;
      int? contentLength;
      String? transferEncoding;
      String? contentType;
      await setUpStub((r, body) async {
        sent = jsonDecode(body) as Map<String, dynamic>;
        contentLength = r.headers.contentLength;
        transferEncoding = r.headers.value('transfer-encoding');
        contentType = r.headers.contentType?.mimeType;
        await reply(r, 200, snapshotJson);
      });
      final snap = await client.vote(
        voterId: 'pessoa-0001',
        value: 72.5,
        unit: TempUnit.fahrenheit,
        locale: 'en',
      );
      expect(
        sent,
        equals({
          'voter_id': 'pessoa-0001',
          'value': 72.5,
          'unit': 'F',
          'locale': 'en',
        }),
      );
      expect(contentLength! > 0, isTrue);
      expect(transferEncoding, isNull);
      expect(contentType, equals('application/json'));
      expect(snap.yourVoteC, equals(23.0));
    },
  );

  test('vote(): recusa 422 vira HubError com a mensagem do hub', () async {
    await setUpStub(
      (r, body) => reply(r, 422, {
        'error': {
          'code': 'too_hot',
          'message':
              'Isso é temperatura de forno de pizza! Vote entre 14 e 30 °C.',
        },
      }),
    );
    HubError? error;
    try {
      await client.vote(
        voterId: 'pessoa-0001',
        value: 45,
        unit: TempUnit.celsius,
      );
    } on HubError catch (e) {
      error = e;
    }
    expect(error?.code, equals('too_hot'));
    expect(error!.kind, equals(HubErrorKind.refusedVote));
    expect(error.httpStatus, equals(422));
    expect(error.message.contains('pizza'), isTrue);
  });

  test('409 e 403 são classificados', () async {
    await setUpStub(
      (r, body) => reply(r, 409, {
        'error': {'code': 'ac_unavailable', 'message': 'fora do ar'},
      }),
    );
    HubError? e1;
    try {
      await client.vote(
        voterId: 'pessoa-0001',
        value: 22,
        unit: TempUnit.celsius,
      );
    } on HubError catch (e) {
      e1 = e;
    }
    expect(e1?.kind, equals(HubErrorKind.acUnavailable));
    await server.close(force: true);

    await setUpStub(
      (r, body) => reply(r, 403, {
        'error': {'code': 'forbidden_network', 'message': 'rede errada'},
      }),
    );
    HubError? e2;
    try {
      await client.info();
    } on HubError catch (e) {
      e2 = e;
    }
    expect(e2?.kind, equals(HubErrorKind.forbiddenNetwork));
  });

  test('valor não finito é recusado sem nem chamar a rede', () async {
    var calls = 0;
    await setUpStub((r, body) async {
      calls++;
      await reply(r, 200, snapshotJson);
    });
    HubError? error;
    try {
      await client.vote(
        voterId: 'pessoa-0001',
        value: double.nan,
        unit: TempUnit.celsius,
      );
    } on HubError catch (e) {
      error = e;
    }
    expect(error?.code, equals('not_a_number'));
    expect(calls, equals(0));
  });

  test('hub inalcançável (porta fechada) vira "unreachable"', () async {
    final (s, endpoint) = await startStub(
      (r, body) => reply(r, 200, snapshotJson),
    );
    server = s;
    await s.close(force: true); // porta passa a recusar conexões
    client = HttpHubClient(endpoint, timeout: const Duration(seconds: 2));
    HubError? error;
    try {
      await client.info();
    } on HubError catch (e) {
      error = e;
    }
    expect(error?.code, equals('unreachable'));
    expect(error!.kind, equals(HubErrorKind.unreachable));
  });

  test('hub que não responde estoura o tempo e vira "unreachable"', () async {
    await setUpStub(
      (r, body) => Completer<void>().future,
      timeout: const Duration(milliseconds: 300),
    );
    HubError? error;
    try {
      await client.info();
    } on HubError catch (e) {
      error = e;
    }
    expect(error?.code, equals('unreachable'));
  });

  test('respostas estranhas viram "bad_response"', () async {
    await setUpStub((r, body) => reply(r, 200, 'isto não é json'));
    HubError? e1;
    try {
      await client.status();
    } on HubError catch (e) {
      e1 = e;
    }
    expect(e1?.code, equals('bad_response'));
    await server.close(force: true);

    await setUpStub((r, body) => reply(r, 500, '<html>erro</html>'));
    HubError? e2;
    try {
      await client.status();
    } on HubError catch (e) {
      e2 = e;
    }
    expect(e2?.code, equals('bad_response'));
    expect(e2?.httpStatus, equals(500));
    await server.close(force: true);

    await setUpStub((r, body) => reply(r, 200, {'formato': 'errado'}));
    HubError? e3;
    try {
      await client.status();
    } on HubError catch (e) {
      e3 = e;
    }
    expect(e3?.code, equals('bad_response'));
  });
}
