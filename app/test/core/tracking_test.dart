import 'package:dairmocracy/core/models.dart';
import 'package:dairmocracy/core/storage.dart';
import 'package:dairmocracy/core/tracking.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

final DateTime t0 = DateTime(2026, 12, 12, 10);

TrackingInfo info({
  String ac = 'on',
  double? setpoint,
  int voters = 0,
  double? mine,
  double? draft,
  bool offline = false,
}) => TrackingInfo(
  acState: ac,
  setpointC: setpoint,
  voters: voters,
  yourVoteC: mine,
  draftC: draft,
  updatedAt: t0,
  hubOffline: offline,
);

void main() {
  group('TrackingInfo: o número a votar', () {
    test('sem voto nem temperatura: sugere 22,0', () {
      final i = info();
      expect(i.voteValueC, equals(22.0));
      expect(i.title, equals('Votar em 22,0 °C'));
      expect(i.body, equals('Sem votos ainda'));
    });

    test('sem voto seu, parte da temperatura definida', () {
      final i = info(setpoint: 22.5, voters: 2);
      expect(i.title, equals('Votar em 22,5 °C'));
      expect(i.body, equals('Definida: 22,5 °C'));
    });

    test('com voto seu, mostra o seu voto', () {
      final i = info(setpoint: 22.5, voters: 3, mine: 23.0);
      expect(i.title, equals('Votar em 23,0 °C'));
      expect(i.body, equals('Definida: 22,5 °C · Seu voto: 23,0 °C'));
      expect(i.voteIsPending, isFalse);
    });

    test('o rascunho (− / +) manda no número e fica pendente até o OK', () {
      final i = info(setpoint: 22.5, voters: 3, mine: 23.0, draft: 24.0);
      expect(i.voteValueC, equals(24.0));
      expect(i.title, equals('Votar em 24,0 °C'));
      expect(i.voteIsPending, isTrue);
    });

    test('rascunho igual ao voto atual não é pendência', () {
      expect(info(mine: 23.0, draft: 23.0).voteIsPending, isFalse);
    });
  });

  group('TrackingInfo: texto expandido e estados', () {
    test('texto grande traz o número, a dica e o resumo', () {
      final html = info(
        setpoint: 22.5,
        voters: 3,
        mine: 23.0,
        draft: 24.0,
      ).bigHtml!;
      expect(html, contains('<big><big><big><b>24,0 °C</b></big></big></big>'));
      expect(html, contains('toque em OK'));
      expect(html, contains('3 pessoas votaram'));
      expect(html, contains('Definida: 22,5 °C'));
    });

    test('sem mudança pendente, avisa que já é o seu voto', () {
      expect(
        info(setpoint: 22.5, voters: 3, mine: 23.0).bigHtml,
        contains('Este já é o seu voto'),
      );
    });

    test('ainda sem voto, convida a ajustar e confirmar', () {
      expect(info().bigHtml, contains('toque em OK'));
    });

    test('ar desligado ou hub fora do ar: sem botões e sem texto grande', () {
      final off = info(ac: 'off');
      expect(off.canVote, isFalse);
      expect(off.bigHtml, isNull);
      expect(off.title, equals('Ar desligado'));
      expect(info(ac: 'offline').title, equals('Ar sem conexão'));

      final hub = info(offline: true);
      expect(hub.canVote, isFalse);
      expect(hub.bigHtml, isNull);
      expect(hub.title, equals('Sem contato com o hub'));
      expect(hub.body, equals('Tentando de novo…'));
      expect(
        info(setpoint: 22.5, offline: true).body,
        equals('Última temperatura: 22,5 °C'),
      );
    });

    test('nenhum texto mostra endereço de rede', () {
      for (final i in [
        info(),
        info(setpoint: 22.5, voters: 3, mine: 23.0, draft: 24.0),
        info(ac: 'off'),
        info(offline: true),
      ]) {
        final all = '${i.title} ${i.body} ${i.bigHtml ?? ''}';
        expect(RegExp(r'\d+\.\d+\.\d+\.\d+').hasMatch(all), isFalse);
      }
    });

    test(
      'sameContentAs ignora o horário mas vê o resto (inclusive o rascunho)',
      () {
        final a = info(setpoint: 22.5, voters: 3, mine: 23.0);
        final later = TrackingInfo(
          acState: 'on',
          setpointC: 22.5,
          voters: 3,
          yourVoteC: 23.0,
          draftC: null,
          updatedAt: t0.add(const Duration(minutes: 5)),
        );
        expect(a.sameContentAs(later), isTrue);
        expect(
          a.sameContentAs(
            info(setpoint: 22.5, voters: 3, mine: 23.0, draft: 23.5),
          ),
          isFalse,
        );
        expect(
          a.sameContentAs(info(setpoint: 23.0, voters: 3, mine: 23.0)),
          isFalse,
        );
        expect(
          a.sameContentAs(
            info(setpoint: 22.5, voters: 3, mine: 23.0, offline: true),
          ),
          isFalse,
        );
      },
    );
  });

  group('applyTrackingAction (− / + / OK)', () {
    late FakeHubClient client;
    late AppStorage storage;

    Future<TrackingInfo> act(TrackingAction a) => applyTrackingAction(
      client: client,
      storage: storage,
      voterId: 'eleitor-fixo-0001',
      action: a,
      now: t0,
    );

    setUp(() {
      client = FakeHubClient()
        ..onStatus = (_) async => snap(setpoint: 22.0, voters: 1, mine: 22.0);
      storage = AppStorage(MemoryStore());
    });

    test(
      '+ e − só mexem no valor a votar: nada é votado antes do OK',
      () async {
        final up = await act(TrackingAction.plus);
        expect(up.voteValueC, equals(22.5));
        expect(up.voteIsPending, isTrue);
        expect(client.voteCalls, equals(0));
        expect(await storage.trackingDraft(), equals(22.5));

        final down = await act(TrackingAction.minus);
        expect(down.voteValueC, equals(22.0));
        expect(client.voteCalls, equals(0));
      },
    );

    test('toques seguidos acumulam (o rascunho fica gravado)', () async {
      await act(TrackingAction.plus);
      await act(TrackingAction.plus);
      final third = await act(TrackingAction.plus);
      expect(third.voteValueC, equals(23.5));
      expect(await storage.trackingDraft(), equals(23.5));
    });

    test(
      'parte do seu voto; sem voto, da temperatura definida; sem nada, de 22',
      () async {
        client.onStatus = (_) async =>
            snap(setpoint: 20.0, voters: 2, mine: 25.0);
        expect((await act(TrackingAction.plus)).voteValueC, equals(25.5));

        await storage.clearTrackingDraft();
        client.onStatus = (_) async => snap(setpoint: 20.0, voters: 2);
        expect((await act(TrackingAction.minus)).voteValueC, equals(19.5));

        await storage.clearTrackingDraft();
        client.onStatus = (_) async => snap();
        expect((await act(TrackingAction.plus)).voteValueC, equals(22.5));
      },
    );

    test('o valor não passa dos limites da faixa do hub', () async {
      client.onStatus = (_) async =>
          snap(setpoint: 30.0, voters: 1, mine: 30.0);
      expect((await act(TrackingAction.plus)).voteValueC, equals(30.0));
      await storage.clearTrackingDraft();
      client.onStatus = (_) async =>
          snap(setpoint: 14.0, voters: 1, mine: 14.0);
      expect((await act(TrackingAction.minus)).voteValueC, equals(14.0));
    });

    test('OK vota o valor mostrado e limpa o rascunho', () async {
      await act(TrackingAction.plus);
      await act(TrackingAction.plus); // 23,0
      final done = await act(TrackingAction.confirm);
      expect(client.voteCalls, equals(1));
      expect(client.lastValue, equals(23.0));
      expect(client.lastUnit, equals(TempUnit.celsius));
      expect(done.setpointC, equals(23.0));
      expect(done.yourVoteC, equals(23.0));
      expect(done.voteIsPending, isFalse);
      expect(await storage.trackingDraft(), isNull);
    });

    test('OK sem ter mexido vota o número que estava na notificação', () async {
      client.onStatus = (_) async => snap(setpoint: 22.5, voters: 3);
      await act(TrackingAction.confirm);
      expect(client.lastValue, equals(22.5));
    });

    test('o nome do ar-condicionado acompanha a informação (cabeçalho da notificação)', () async {
      final result = await applyTrackingAction(
        client: client,
        storage: storage,
        voterId: 'eleitor-fixo-0001',
        action: TrackingAction.plus,
        deviceName: 'ArCondicionado_2',
        now: t0,
      );
      expect(result.deviceName, equals('ArCondicionado_2'));
      client.onStatus = (_) async => throw const HubError('unreachable', 'x');
      final offline = await applyTrackingAction(
        client: client,
        storage: storage,
        voterId: 'eleitor-fixo-0001',
        action: TrackingAction.plus,
        deviceName: 'ArCondicionado_2',
        now: t0,
      );
      expect(offline.deviceName, equals('ArCondicionado_2'));
      expect(info().withDeviceName('X').deviceName, equals('X'));
      expect(info().withDeviceName('X').title, equals(info().title));
    });

    test('ar desligado: não vota, não guarda rascunho', () async {
      client.onStatus = (_) async => snap(ac: 'off');
      await storage.setTrackingDraft(24.0);
      final result = await act(TrackingAction.confirm);
      expect(client.voteCalls, equals(0));
      expect(result.title, equals('Ar desligado'));
      expect(await storage.trackingDraft(), isNull);
    });

    test('hub fora do ar vira aviso e não perde o rascunho', () async {
      await storage.setTrackingDraft(24.0);
      client.onStatus = (_) async => throw const HubError('unreachable', 'x');
      final result = await act(TrackingAction.plus);
      expect(result.hubOffline, isTrue);
      expect(await storage.trackingDraft(), equals(24.0));

      client.onStatus = (_) async =>
          snap(setpoint: 22.0, voters: 1, mine: 22.0);
      client.onVote = (_, __, ___) async =>
          throw const HubError('unreachable', 'x');
      final failed = await act(TrackingAction.confirm);
      expect(failed.hubOffline, isTrue);
      expect(
        await storage.trackingDraft(),
        equals(24.0),
      ); // OK falhou: o valor continua lá
    });
  });
}
