import 'dart:convert';
import 'dart:io';

import 'package:dairmocracy/core/demo_client.dart';
import 'package:dairmocracy/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'segue os cenários compartilhados com o hub (shared/scenarios.json)',
    () async {
      final doc = jsonDecode(
        File('../shared/scenarios.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final scenarios = doc['scenarios'] as List<dynamic>;
      expect(scenarios.length >= 10, isTrue);

      for (final raw in scenarios) {
        final sc = raw as Map<String, dynamic>;
        final demo = DemoHubClient();
        for (final rawStep in sc['steps'] as List<dynamic>) {
          final step = rawStep as Map<String, dynamic>;
          HubError? error;
          try {
            await demo.vote(
              voterId: step['voter'] as String,
              value: (step['value'] as num).toDouble(),
              unit: step['unit'] == 'F'
                  ? TempUnit.fahrenheit
                  : TempUnit.celsius,
            );
          } on HubError catch (e) {
            error = e;
          }
          if (step.containsKey('error')) {
            expect(
              error?.code,
              equals(step['error']),
              reason: sc['name'] as String,
            );
          } else {
            expect(error, isNull, reason: sc['name'] as String);
          }
        }
        final snap = await demo.status();
        final fin = sc['final'] as Map<String, dynamic>;
        expect(
          snap.setpointC,
          equals((fin['setpoint_c'] as num?)?.toDouble()),
          reason: sc['name'] as String,
        );
        expect(
          snap.voters,
          equals(fin['voters']),
          reason: sc['name'] as String,
        );
      }
    },
  );

  test('recusa traz mensagem bem-humorada com a faixa em °C', () async {
    final demo = DemoHubClient();
    for (final (value, code) in [(45.0, 'too_hot'), (5.0, 'too_cold')]) {
      HubError? error;
      try {
        await demo.vote(
          voterId: 'pessoa-0001',
          value: value,
          unit: TempUnit.celsius,
        );
      } on HubError catch (e) {
        error = e;
      }
      expect(error?.code, equals(code));
      expect(error!.kind, equals(HubErrorKind.refusedVote));
      expect(error.httpStatus, equals(422));
      expect(error.message.contains('14'), isTrue);
      expect(error.message.contains('30'), isTrue);
      expect(error.message.contains('{'), isFalse);
    }
  });

  test('valor não numérico é recusado', () async {
    HubError? error;
    try {
      await DemoHubClient().vote(
        voterId: 'pessoa-0001',
        value: double.nan,
        unit: TempUnit.celsius,
      );
    } on HubError catch (e) {
      error = e;
    }
    expect(error?.code, equals('not_a_number'));
  });

  test('status: sem votos, e "seu voto" só aparece para quem votou', () async {
    final demo = DemoHubClient();
    final vazio = await demo.status();
    expect(vazio.setpointC, isNull);
    expect(vazio.voters, equals(0));
    expect(vazio.acOn, isTrue);

    await demo.vote(
      voterId: 'pessoa-0001',
      value: 72,
      unit: TempUnit.fahrenheit,
    );
    expect((await demo.status(voterId: 'pessoa-0001')).yourVoteC, equals(22.2));
    expect((await demo.status(voterId: 'pessoa-0002')).yourVoteC, isNull);
    expect((await demo.status()).yourVoteC, isNull);
  });

  test('info identifica um hub dAIRmocracy suportado', () async {
    final info = await DemoHubClient().info();
    expect(info.isDairmocracyHub, isTrue);
    expect(info.isSupported, isTrue);
  });

  test('info traz o nome e o id simulados do ar-condicionado', () async {
    final padrao = await DemoHubClient().info();
    expect(padrao.name, equals('ArCondicionado_1'));
    expect(padrao.id, equals('demo-1'));
    final segundo = await DemoHubClient(
      name: 'ArCondicionado_2',
      deviceId: 'demo-2',
    ).info();
    expect((segundo.name, segundo.id), equals(('ArCondicionado_2', 'demo-2')));
  });
}
