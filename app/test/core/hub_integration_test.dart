// Teste de integração com um hub REAL (Python). Só roda se DAIRMOCRACY_HUB estiver definida.
//   Terminal 1:  cd hub && python3 -m dairmocracy --dev --port 8080
//   Terminal 2:  DAIRMOCRACY_HUB=127.0.0.1:8080 flutter test test/core/hub_integration_test.dart
import 'dart:io';

import 'package:dairmocracy/core/hub_client.dart';
import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:dairmocracy/core/models.dart';
import 'package:dairmocracy/core/voter_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final address = Platform.environment['DAIRMOCRACY_HUB'];
  final String? skip = address == null
      ? 'defina DAIRMOCRACY_HUB=ip:porta com um hub rodando'
      : null;

  HubClient newClient() => HttpHubClient(HubEndpoint.tryParse(address!)!);

  test('GET /info identifica um hub dAIRmocracy suportado', () async {
    final client = newClient();
    final info = await client.info();
    expect(info.isDairmocracyHub, isTrue);
    expect(info.isSupported, isTrue);
    client.close();
  }, skip: skip);

  test(
    'voto em °F é convertido para °C pelo hub e aparece como "seu voto"',
    () async {
      final client = newClient();
      final me = generateVoterId();
      final snap = await client.vote(
        voterId: me,
        value: 72,
        unit: TempUnit.fahrenheit,
      );
      expect(snap.yourVoteC, equals(22.2));
      expect(snap.voters >= 1, isTrue);
      expect(snap.acOn, isTrue);
      expect((await client.status(voterId: me)).yourVoteC, equals(22.2));
      client.close();
    },
    skip: skip,
  );

  test(
    'voto fora da faixa é recusado com mensagem bem-humorada em °C',
    () async {
      final client = newClient();
      HubError? error;
      try {
        await client.vote(
          voterId: generateVoterId(),
          value: 99,
          unit: TempUnit.celsius,
        );
      } on HubError catch (e) {
        error = e;
      }
      expect(error?.code, equals('too_hot'));
      expect(error!.kind, equals(HubErrorKind.refusedVote));
      expect(error.message.contains('14'), isTrue);
      expect(error.message.contains('30'), isTrue);
      client.close();
    },
    skip: skip,
  );
}
