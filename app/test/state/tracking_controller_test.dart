import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:dairmocracy/core/models.dart';
import 'package:dairmocracy/core/storage.dart';
import 'package:dairmocracy/state/connection_controller.dart';
import 'package:dairmocracy/state/tracking_controller.dart';
import 'package:dairmocracy/state/vote_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeHubClient client;
  late VoteController vote;
  late AppStorage storage;
  late FakeNotifier notifier;
  late TrackingController tracking;

  TrackingController build(FakeNotifier n) => TrackingController(
    vote: vote,
    notifier: n,
    storage: storage,
    clock: () => DateTime(2026, 12, 12, 10),
  );

  setUp(() {
    client = FakeHubClient()
      ..onStatus = (_) async => snap(setpoint: 22.5, voters: 3, mine: 23.0);
    vote = VoteController(
      session: HubSession(
        endpoint: const HubEndpoint(
          host: '10.0.0.5',
          port: 8080,
          name: 'ArCondicionado_1',
        ),
        client: client,
        voterId: 'eleitor-fixo-0001',
      ),
      pollInterval: null,
    );
    storage = AppStorage(MemoryStore());
    notifier = FakeNotifier();
    tracking = build(notifier);
  });

  tearDown(() {
    tracking.dispose();
    vote.dispose();
  });

  test('pede permissão e mostra o número a votar', () async {
    await tracking.start();
    await vote.refresh();
    await settle();
    expect(notifier.starts, equals(1));
    expect(notifier.updates.length, equals(1));
    expect(notifier.updates.first.title, equals('Votar em 23,0 °C'));
    expect(notifier.updates.first.canVote, isTrue);
  });

  test('não reenvia quando nada mudou, e reenvia quando muda', () async {
    await tracking.start();
    await vote.refresh();
    await vote.refresh();
    await settle();
    expect(notifier.updates.length, equals(1));

    client.onStatus = (_) async => snap(setpoint: 23.0, voters: 4, mine: 23.0);
    await vote.refresh();
    await settle();
    expect(notifier.updates.length, equals(2));
  });

  test('o rascunho gravado por − / + aparece na notificação', () async {
    await tracking.start();
    await vote.refresh();
    await settle();
    await storage.setTrackingDraft(24.0); // o isolate de fundo gravou isto
    await vote.refresh();
    await settle();
    expect(notifier.updates.length, equals(2));
    expect(notifier.updates.last.title, equals('Votar em 24,0 °C'));
    expect(notifier.updates.last.voteIsPending, isTrue);
  });

  test('um voto novo seu (ex.: pelo app) limpa o rascunho pendente', () async {
    await tracking.start();
    await vote.refresh();
    await settle();
    await storage.setTrackingDraft(24.0);
    client.onStatus = (_) async => snap(setpoint: 24.5, voters: 3, mine: 25.0);
    await vote.refresh();
    await settle();
    expect(await storage.trackingDraft(), isNull);
    expect(notifier.updates.last.title, equals('Votar em 25,0 °C'));
  });

  test('uma conexão nova começa sem rascunho antigo', () async {
    await storage.setTrackingDraft(29.0);
    await tracking.start();
    expect(await storage.trackingDraft(), isNull);
  });

  test(
    'se a pessoa remove a notificação, para de atualizar só nesta sessão',
    () async {
      await tracking.start();
      await vote.refresh();
      await settle();
      notifier.dismissed = true;
      client.onStatus = (_) async =>
          snap(setpoint: 24.0, voters: 5, mine: 23.0);
      await vote.refresh();
      await settle();
      expect(notifier.updates.length, equals(1)); // respeitou

      // nada ficou gravado: numa nova conexão ela volta
      final next = FakeNotifier();
      final again = build(next);
      await again.start();
      await settle();
      expect(next.updates.length, equals(1));
      again.dispose();
    },
  );

  test('permissão negada: nada é mostrado e nada quebra', () async {
    notifier.grant = false;
    await tracking.start();
    await vote.refresh();
    await settle();
    expect(notifier.updates, isEmpty);
  });

  test('hub fora do ar troca o texto e tira os botões', () async {
    await tracking.start();
    await vote.refresh();
    await settle();
    client.onStatus = (_) async => throw const HubError('unreachable', 'x');
    await vote.refresh();
    await settle();
    expect(notifier.updates.last.title, equals('Sem contato com o hub'));
    expect(notifier.updates.last.canVote, isFalse);
  });

  test('descartar o controlador remove a notificação', () async {
    await tracking.start();
    await vote.refresh();
    await settle();
    tracking.dispose();
    await settle();
    expect(notifier.stops, equals(1));
    tracking = build(notifier); // para o tearDown ter o que descartar
  });

  test('cada atualização leva o nome do ar-condicionado conectado', () async {
    await tracking.start();
    await vote.refresh();
    await settle();
    expect(notifier.updates.last.deviceName, equals('ArCondicionado_1'));
  });
}
