import 'dart:async';

import 'package:dairmocracy/core/discovery.dart';
import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:dairmocracy/core/models.dart';
import 'package:dairmocracy/core/network_name.dart';
import 'package:dairmocracy/core/storage.dart';
import 'package:dairmocracy/core/strings.dart';
import 'package:dairmocracy/state/connection_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/manual_async.dart';

const sala3 = HubEndpoint(host: '192.168.1.20', port: 8080, name: 'Sala 3');

void main() {
  late AppStorage storage;
  late FakeHubClient client;
  late HubEndpoint? factoryEndpoint;
  late ConnectionController controller;

  ConnectionController build({HubDiscovery? discovery}) => ConnectionController(
    discovery: discovery ?? StaticDiscovery([sala3]),
    storage: storage,
    clientFactory: (e) {
      factoryEndpoint = e;
      return client;
    },
  );

  setUp(() {
    storage = AppStorage(MemoryStore(), idGenerator: () => 'eleitor-fixo-0001');
    client = FakeHubClient();
    factoryEndpoint = null;
    controller = build();
  });

  tearDown(() => controller.dispose());

  test('init: carrega o último hub e lista os hubs descobertos', () async {
    await storage.saveLastHub(
      const HubEndpoint(host: '10.0.0.9', port: 8080, name: 'Antigo'),
    );
    await controller.init();
    await Future<void>.delayed(Duration.zero);
    expect(controller.lastHub?.name, equals('Antigo'));
    expect(controller.hubs, equals([sala3]));
    expect(controller.discoveryProblem, isNull);
  });

  test('falha na descoberta mostra aviso e não trava o app', () async {
    controller.dispose();
    controller = build(discovery: FailingDiscovery());
    await controller.init();
    await Future<void>.delayed(Duration.zero);
    expect(controller.discoveryProblem, equals(Strings.discoveryFailed));
    expect(controller.searching, isFalse);
    expect(controller.hubs, isEmpty);
  });

  test('conectar: valida o hub, guarda o último hub (com o nome do hub) e cria a sessão', () async {
    await controller.init();
    final ok = await controller.connect(
      const HubEndpoint(host: '192.168.1.20', port: 8080, name: '192.168.1.20'),
    );
    expect(ok, isTrue);
    expect(controller.session, isNotNull);
    expect(controller.session!.voterId, equals('eleitor-fixo-0001'));
    expect(
      controller.session!.endpoint.name,
      equals('Sala 3'),
    ); // nome vindo do /info
    expect((await storage.lastHub())!.name, equals('Sala 3'));
    expect(controller.connecting, isFalse);
    expect(controller.connectError, isNull);
  });

  test('endereço que não é um hub dAIRmocracy é recusado', () async {
    client.infoResult = const HubInfo(
      service: 'outra-coisa',
      apiVersion: 1,
      name: 'x',
    );
    final ok = await controller.connect(sala3);
    expect(ok, isFalse);
    expect(controller.session, isNull);
    expect(controller.connectError, equals(Strings.notAHub));
    expect(client.closed, isTrue);
    expect(await storage.lastHub(), isNull);
  });

  test('versão de API não suportada é recusada', () async {
    client.infoResult = const HubInfo(
      service: 'dairmocracy-hub',
      apiVersion: 2,
      name: 'x',
    );
    expect(await controller.connect(sala3), isFalse);
    expect(controller.connectError, equals(Strings.unsupportedVersion));
  });

  test('hub inalcançável e rede errada têm mensagens próprias', () async {
    client.onInfo = () async => throw const HubError('unreachable', 'timeout');
    expect(await controller.connect(sala3), isFalse);
    expect(controller.connectError, equals(Strings.unreachable));

    client.onInfo = () async =>
        throw const HubError('forbidden_network', 'x', httpStatus: 403);
    expect(await controller.connect(sala3), isFalse);
    expect(controller.connectError, equals(Strings.forbiddenNetwork));
  });

  test('digitado: endereço inválido nem tenta conectar', () async {
    expect(await controller.connectManual('isso não é endereço'), isFalse);
    expect(controller.connectError, equals(Strings.invalidAddress));
    expect(factoryEndpoint, isNull);
  });

  test('digitado: endereço válido usa porta padrão e conecta', () async {
    expect(await controller.connectManual('  10.0.0.5 '), isTrue);
    expect(factoryEndpoint!.address, equals('10.0.0.5:8080'));
    expect(controller.session!.endpoint.name, equals('Sala 3'));
  });

  test('demonstração conecta sem guardar como "último hub"', () async {
    expect(await controller.connectDemo(), isTrue);
    expect(factoryEndpoint!.isDemo, isTrue);
    expect(await storage.lastHub(), isNull);
    expect(controller.session, isNotNull);
  });

  test('segunda tentativa enquanto conecta é ignorada', () async {
    final gate = Completer<HubInfo>();
    client.onInfo = () => gate.future;
    final first = controller.connect(sala3);
    expect(controller.connecting, isTrue);
    expect(await controller.connect(sala3), isFalse);
    gate.complete(client.infoResult);
    expect(await first, isTrue);
  });

  test(
    'disconnect: fecha o cliente, limpa a sessão e volta a procurar',
    () async {
      await controller.connect(sala3);
      await controller.disconnect();
      await Future<void>.delayed(Duration.zero);
      expect(controller.session, isNull);
      expect(client.closed, isTrue);
      expect(controller.hubs, equals([sala3]));
    },
  );

  test(
    'fechar a tela durante a conexão não explode nem vaza o cliente',
    () async {
      final gate = Completer<HubInfo>();
      client.onInfo = () => gate.future;
      final pending = controller.connect(sala3);
      controller.dispose();
      gate.complete(client.infoResult);
      expect(await pending, isFalse);
      expect(client.closed, isTrue);
      controller = build(); // para o tearDown ter o que descartar
    },
  );

  test('conectar termina mesmo só com microtasks (regressão: cancel() travava os testes de widget)', () {
    final c = runWithManualAsync((flush) {
      final ctrl = ConnectionController(
        discovery: StaticDiscovery([sala3]),
        storage: AppStorage(MemoryStore()),
      );
      ctrl.init();
      flush();
      ctrl.connectDemo();
      flush();
      return ctrl;
    });
    expect(c.connecting, isFalse);
    expect(c.session, isNotNull);
    expect(c.connectError, isNull);
    c.dispose();
  });

  test('trocar de hub também termina só com microtasks e volta a procurar', () {
    var connectedBefore = false;
    final c = runWithManualAsync((flush) {
      final ctrl = ConnectionController(
        discovery: StaticDiscovery([sala3]),
        storage: AppStorage(MemoryStore()),
      );
      ctrl.init();
      flush();
      ctrl.connectDemo();
      flush();
      connectedBefore =
          ctrl.session != null; // precisa ter conectado de verdade
      ctrl.disconnect();
      flush();
      return ctrl;
    });
    expect(connectedBefore, isTrue);
    expect(c.session, isNull);
    expect(c.hubs, equals([sala3]));
    c.dispose();
  });

  test(
    'falha inesperada ao conectar vira aviso e destrava "Conectando…"',
    () async {
      client.onInfo = () async => throw StateError('bug inesperado');
      expect(await controller.connect(sala3), isFalse);
      expect(controller.connecting, isFalse);
      expect(controller.connectError, equals(Strings.unreachable));
      expect(client.closed, isTrue);
    },
  );

  group('nome do Wi-Fi', () {
    ConnectionController withNames(FixedNetworkNameProvider names) =>
        ConnectionController(
          discovery: StaticDiscovery(const []),
          storage: storage,
          clientFactory: (_) => client,
          networkNames: names,
        );

    test('lê o nome ao iniciar e pede a permissão na 1ª vez', () async {
      final names = FixedNetworkNameProvider('MinhaRede');
      final c = withNames(names);
      await c.init();
      await Future<void>.delayed(Duration.zero);
      expect(c.networkName, equals('MinhaRede'));
      expect(names.asked.first, isTrue);
      c.dispose();
    });

    test('sem permissão: fica desconhecido e dá para tentar de novo', () async {
      final names = FixedNetworkNameProvider(null);
      final c = withNames(names);
      await c.init();
      await Future<void>.delayed(Duration.zero);
      expect(c.networkName, isNull);

      names.name = 'Casa';
      await c.refreshNetworkName(ask: true);
      expect(c.networkName, equals('Casa'));
      expect(names.asked.last, isTrue);
      c.dispose();
    });

    test(
      'conectar guarda o Wi-Fi na sessão e como "Wi-Fi do último hub"',
      () async {
        final c = withNames(FixedNetworkNameProvider('MinhaRede'));
        await c.init();
        await Future<void>.delayed(Duration.zero);
        expect(await c.connect(sala3), isTrue);
        expect(c.session!.networkName, equals('MinhaRede'));
        expect(c.lastHubNetwork, equals('MinhaRede'));
        expect(await storage.lastHubNetwork(), equals('MinhaRede'));
        c.dispose();
      },
    );

    test('o Wi-Fi do último hub é lembrado na próxima abertura', () async {
      await storage.saveLastHub(sala3);
      await storage.saveLastHubNetwork('Escritório');
      final c = withNames(FixedNetworkNameProvider(null));
      await c.init();
      expect(c.lastHub, equals(sala3));
      expect(c.lastHubNetwork, equals('Escritório'));
      c.dispose();
    });

    test('sem nome do Wi-Fi, não apaga o que já estava guardado', () async {
      await storage.saveLastHubNetwork('Escritório');
      final c = withNames(FixedNetworkNameProvider(null));
      await c.init();
      await Future<void>.delayed(Duration.zero);
      expect(await c.connect(sala3), isTrue);
      expect(c.session!.networkName, isNull);
      expect(await storage.lastHubNetwork(), equals('Escritório'));
      c.dispose();
    });

    test('esquecer o último hub esquece também o Wi-Fi dele', () async {
      await storage.saveLastHub(sala3);
      await storage.saveLastHubNetwork('Escritório');
      await storage.forgetLastHub();
      expect(await storage.lastHub(), isNull);
      expect(await storage.lastHubNetwork(), isNull);
    });
  });

  group('vários ares-condicionados', () {
    const ac1 = HubEndpoint(
      host: '10.0.0.5',
      port: 8080,
      name: 'ArCondicionado_1',
      id: 'ac-1',
    );
    const ac2 = HubEndpoint(
      host: '10.0.0.5',
      port: 8081,
      name: 'ArCondicionado_2',
      id: 'ac-2',
    );
    const ac10 = HubEndpoint(
      host: '10.0.0.5',
      port: 8082,
      name: 'ArCondicionado_10',
      id: 'ac-10',
    );

    ConnectionController withDiscovery(HubDiscovery d) => ConnectionController(
      discovery: d,
      storage: storage,
      clientFactory: (e) {
        factoryEndpoint = e;
        return client;
      },
    );

    test('lista em ordem natural pelo nome e escolhe o primeiro', () async {
      final c = withDiscovery(StaticDiscovery([ac10, ac2, ac1]));
      await c.init();
      await Future<void>.delayed(Duration.zero);
      expect(
        c.hubs.map((h) => h.name).toList(),
        equals(['ArCondicionado_1', 'ArCondicionado_2', 'ArCondicionado_10']),
      );
      expect(c.selectedHub, equals(ac1));
      c.dispose();
    });

    test(
      'prefere o último ar usado, reconhecido pelo id mesmo com IP novo',
      () async {
        await storage.saveLastHub(
          const HubEndpoint(
            host: '10.0.0.99',
            port: 8081,
            name: 'ArCondicionado_2',
            id: 'ac-2',
          ),
        );
        final c = withDiscovery(StaticDiscovery([ac1, ac2]));
        await c.init();
        await Future<void>.delayed(Duration.zero);
        expect(c.selectedHub, equals(ac2));
        c.dispose();
      },
    );

    test(
      'a pessoa escolhe outro ar e a escolha é mantida quando a lista atualiza',
      () async {
        final discovery = ControllableDiscovery();
        final c = withDiscovery(discovery);
        await c.init();
        discovery.emit([ac1, ac2]);
        await Future<void>.delayed(Duration.zero);
        expect(c.selectedHub, equals(ac1));

        c.selectHub(ac2);
        expect(c.selectedHub, equals(ac2));

        discovery.emit([ac1, ac2, ac10]); // apareceu mais um aparelho
        await Future<void>.delayed(Duration.zero);
        expect(c.selectedHub, equals(ac2));
        c.dispose();
      },
    );

    test('se o ar escolhido some, volta para o primeiro da lista', () async {
      final discovery = ControllableDiscovery();
      final c = withDiscovery(discovery);
      await c.init();
      discovery.emit([ac1, ac2]);
      await Future<void>.delayed(Duration.zero);
      c.selectHub(ac2);
      discovery.emit([ac1]);
      await Future<void>.delayed(Duration.zero);
      expect(c.selectedHub, equals(ac1));
      c.dispose();
    });

    test('procurar de novo não perde a escolha', () async {
      final discovery = ControllableDiscovery();
      final c = withDiscovery(discovery);
      await c.init();
      discovery.emit([ac1, ac2]);
      await Future<void>.delayed(Duration.zero);
      c.selectHub(ac2);
      await c.startSearch();
      expect(c.selectedHub, isNull); // lista vazia por um instante
      discovery.emit([ac1, ac2]);
      await Future<void>.delayed(Duration.zero);
      expect(c.selectedHub, equals(ac2));
      c.dispose();
    });

    test('selectHub ignora um ar que não está na lista', () async {
      final c = withDiscovery(StaticDiscovery([ac1]));
      await c.init();
      await Future<void>.delayed(Duration.zero);
      c.selectHub(ac2);
      expect(c.selectedHub, equals(ac1));
      c.dispose();
    });

    test('conectar ao escolhido usa o endereço dele e guarda nome e id vindos do hub', () async {
      client.infoResult = const HubInfo(
        service: 'dairmocracy-hub',
        apiVersion: 1,
        name: 'ArCondicionado_2',
        id: 'ac-2',
      );
      final c = withDiscovery(StaticDiscovery([ac1, ac2]));
      await c.init();
      await Future<void>.delayed(Duration.zero);
      c.selectHub(ac2);
      expect(await c.connectSelected(), isTrue);
      expect(factoryEndpoint!.port, equals(8081));
      expect(c.session!.endpoint.name, equals('ArCondicionado_2'));
      expect(c.session!.endpoint.id, equals('ac-2'));
      expect((await storage.lastHub())!.id, equals('ac-2'));
      c.dispose();
    });

    test(
      'sem nenhum ar na lista, conectar ao escolhido não faz nada',
      () async {
        final c = withDiscovery(StaticDiscovery(const []));
        await c.init();
        await Future<void>.delayed(Duration.zero);
        expect(await c.connectSelected(), isFalse);
        expect(factoryEndpoint, isNull);
        c.dispose();
      },
    );
  });
}
