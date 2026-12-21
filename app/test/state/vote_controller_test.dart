import 'dart:async';

import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:dairmocracy/core/models.dart';
import 'package:dairmocracy/core/strings.dart';
import 'package:dairmocracy/state/connection_controller.dart';
import 'package:dairmocracy/state/vote_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  late FakeHubClient client;
  late VoteController controller;

  VoteController build({Duration? poll}) => VoteController(
    session: HubSession(
      endpoint: const HubEndpoint(host: '10.0.0.5', port: 8080, name: 'Sala 3'),
      client: client,
      voterId: 'eleitor-fixo-0001',
    ),
    pollInterval: poll,
  );

  setUp(() {
    client = FakeHubClient();
    controller = build();
  });

  tearDown(() => controller.dispose());

  test('refresh: carrega o status e marca o hub como alcançável', () async {
    client.onStatus = (_) async => snap(setpoint: 22.5, voters: 3, mine: 23.0);
    await controller.refresh();
    expect(controller.snapshot!.setpointC, equals(22.5));
    expect(controller.snapshot!.voters, equals(3));
    expect(controller.hubOffline, isFalse);
  });

  test('refresh: hub some do ar e depois volta', () async {
    client.onStatus = (_) async => throw const HubError('unreachable', 'x');
    await controller.refresh();
    expect(controller.hubOffline, isTrue);
    client.onStatus = (_) async => snap(setpoint: 21.0, voters: 1);
    await controller.refresh();
    expect(controller.hubOffline, isFalse);
    expect(controller.snapshot!.setpointC, equals(21.0));
  });

  test('voto aceito atualiza o snapshot e devolve true', () async {
    expect(await controller.submit('22', TempUnit.celsius), isTrue);
    expect(client.lastValue, equals(22.0));
    expect(client.lastUnit, equals(TempUnit.celsius));
    expect(controller.snapshot!.yourVoteC, equals(22.0));
    expect(controller.message, isNull);
    expect(controller.sending, isFalse);
  });

  test('aceita vírgula decimal e repassa a unidade °F', () async {
    await controller.submit(' 71,5 ', TempUnit.fahrenheit);
    expect(client.lastValue, equals(71.5));
    expect(client.lastUnit, equals(TempUnit.fahrenheit));
  });

  test('texto que não é número: mensagem local, sem chamar o hub', () async {
    for (final text in ['', 'abc', 'NaN', 'Infinity', '22 graus']) {
      expect(
        await controller.submit(text, TempUnit.celsius),
        isFalse,
        reason: text,
      );
      expect(controller.message, equals(Strings.notANumber), reason: text);
      expect(controller.messageIsRefusal, isTrue);
    }
    expect(client.voteCalls, equals(0));
  });

  test('recusa do hub mostra a mensagem bem-humorada pronta', () async {
    client.onVote = (_, __, ___) async => throw const HubError(
      'too_hot',
      'Isso é temperatura de forno de pizza! Vote entre 14 e 30 °C.',
      httpStatus: 422,
    );
    expect(await controller.submit('45', TempUnit.celsius), isFalse);
    expect(controller.message, contains('pizza'));
    expect(controller.messageIsRefusal, isTrue);
    expect(controller.sending, isFalse);
  });

  test('ar indisponível: mostra a mensagem e atualiza o status', () async {
    client.onVote = (_, __, ___) async => throw const HubError(
      'ac_unavailable',
      'O ar está desligado.',
      httpStatus: 409,
    );
    client.onStatus = (_) async => snap(ac: 'off');
    expect(await controller.submit('22', TempUnit.celsius), isFalse);
    expect(controller.message, equals('O ar está desligado.'));
    expect(controller.messageIsRefusal, isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(controller.snapshot!.acOn, isFalse);
    expect(controller.canVote, isFalse);
  });

  test('hub fora do ar na hora de votar: avisa e marca offline', () async {
    client.onVote = (_, __, ___) async =>
        throw const HubError('unreachable', 'x');
    expect(await controller.submit('22', TempUnit.celsius), isFalse);
    expect(controller.message, equals(Strings.voteNotSent));
    expect(controller.hubOffline, isTrue);
  });

  test('erro desconhecido vira mensagem genérica', () async {
    client.onVote = (_, __, ___) async =>
        throw const HubError('bad_request', 'x', httpStatus: 400);
    expect(await controller.submit('22', TempUnit.celsius), isFalse);
    expect(controller.message, equals(Strings.genericVoteError));
  });

  test('clearMessage some com o aviso', () async {
    await controller.submit('abc', TempUnit.celsius);
    controller.clearMessage();
    expect(controller.message, isNull);
  });

  test('atualização automática periódica, que para ao descartar', () async {
    controller.dispose();
    controller = build(poll: const Duration(milliseconds: 20));
    controller.start();
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(client.statusCalls > 2, isTrue);
    controller.dispose();
    final after = client.statusCalls;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(client.statusCalls, equals(after));
    controller = build(); // para o tearDown
  });

  test('descartar durante um voto em andamento não explode', () async {
    final gate = Completer<HubSnapshot>();
    client.onVote = (_, __, ___) => gate.future;
    final pending = controller.submit('22', TempUnit.celsius);
    controller.dispose();
    gate.complete(snap(setpoint: 22, voters: 1, mine: 22));
    expect(await pending, isTrue);
    controller = build();
  });

  test('falha inesperada ao votar destrava o botão', () async {
    client.onVote = (_, __, ___) async => throw StateError('bug inesperado');
    expect(await controller.submit('22', TempUnit.celsius), isFalse);
    expect(controller.sending, isFalse);
    expect(controller.message, equals(Strings.genericVoteError));
  });

  test('falha inesperada ao atualizar vira "sem contato"', () async {
    client.onStatus = (_) async => throw StateError('bug inesperado');
    await controller.refresh();
    expect(controller.hubOffline, isTrue);
  });

  test('submitValue envia o número exatamente como veio do knob', () async {
    expect(await controller.submitValue(22.5, TempUnit.celsius), isTrue);
    expect(client.lastValue, equals(22.5));
    expect(client.lastUnit, equals(TempUnit.celsius));
    expect(await controller.submitValue(72, TempUnit.fahrenheit), isTrue);
    expect(client.lastValue, equals(72.0));
    expect(client.lastUnit, equals(TempUnit.fahrenheit));
  });

  test('submitValue recusa número não finito sem chamar o hub', () async {
    expect(await controller.submitValue(double.nan, TempUnit.celsius), isFalse);
    expect(controller.message, equals(Strings.notANumber));
    expect(client.voteCalls, equals(0));
  });
}
