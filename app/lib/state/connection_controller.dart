// Estado da tela de conexão: procurar hubs, conectar (achado, digitado ou demonstração).
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/client_factory.dart';
import '../core/discovery.dart';
import '../core/hub_client.dart';
import '../core/hub_endpoint.dart';
import '../core/models.dart';
import '../core/natural_order.dart';
import '../core/network_name.dart';
import '../core/storage.dart';
import '../core/strings.dart';

/// Conexão estabelecida: o hub, o cliente já validado e o código anônimo do eleitor.
class HubSession {
  HubSession({
    required this.endpoint,
    required this.client,
    required this.voterId,
    this.networkName,
  });
  final HubEndpoint endpoint;
  final HubClient client;
  final String voterId;

  /// Nome do Wi-Fi no momento da conexão (null se não foi possível saber).
  final String? networkName;
}

String messageForConnectError(HubError error) {
  switch (error.kind) {
    case HubErrorKind.forbiddenNetwork:
      return Strings.forbiddenNetwork;
    case HubErrorKind.unreachable:
      return Strings.unreachable;
    case HubErrorKind.badResponse:
      return Strings.notAHub;
    default:
      return error.message.isEmpty ? Strings.unreachable : error.message;
  }
}

class ConnectionController extends ChangeNotifier {
  ConnectionController({
    required this.discovery,
    required this.storage,
    this.clientFactory = defaultClientFactory,
    this.networkNames = const NoNetworkNameProvider(),
  });

  final HubDiscovery discovery;
  final AppStorage storage;
  final HubClientFactory clientFactory;
  final NetworkNameProvider networkNames;

  List<HubEndpoint> _hubs = const [];
  HubEndpoint? _lastHub;
  HubEndpoint? _selectedHub;
  String? _lastHubNetwork;
  String? _networkName;
  bool _searching = false;
  String? _discoveryProblem;
  bool _connecting = false;
  String? _connectError;
  HubSession? _session;
  StreamSubscription<List<HubEndpoint>>? _subscription;
  bool _disposed = false;

  List<HubEndpoint> get hubs => _hubs;
  HubEndpoint? get lastHub => _lastHub;

  /// Ar-condicionado escolhido no dropdown (null se nenhum está na lista no momento).
  HubEndpoint? get selectedHub =>
      _selectedHub != null && _hubs.contains(_selectedHub)
      ? _selectedHub
      : null;

  /// Wi-Fi em que o último hub foi usado, e Wi-Fi atual (null = desconhecido).
  String? get lastHubNetwork => _lastHubNetwork;
  String? get networkName => _networkName;
  bool get searching => _searching;
  String? get discoveryProblem => _discoveryProblem;
  bool get connecting => _connecting;
  String? get connectError => _connectError;
  HubSession? get session => _session;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> init() async {
    _lastHub = await storage.lastHub();
    _lastHubNetwork = await storage.lastHubNetwork();
    _reselect();
    _notify();
    // Na 1ª vez, pede a permissão que o Android exige para ler o nome do Wi-Fi.
    unawaited(refreshNetworkName(ask: true));
    await startSearch();
  }

  /// Lê o nome do Wi-Fi atual. Com [ask], pode abrir o pedido de permissão.
  Future<void> refreshNetworkName({bool ask = false}) async {
    final name = await networkNames.currentName(askPermission: ask);
    if (_disposed) return;
    if (name != _networkName) {
      _networkName = name;
      _notify();
    }
  }

  Future<void> startSearch() async {
    await _stopSearch();
    if (_disposed) return;
    _hubs = const [];
    _discoveryProblem = null;
    _searching = true;
    _notify();
    _subscription = discovery.start().listen(
      (found) {
        _applyFound(found);
        _notify();
      },
      onError: (Object _) {
        _discoveryProblem = Strings.discoveryFailed;
        _searching = false;
        _notify();
      },
      onDone: () {
        _searching = false;
        _notify();
      },
    );
  }

  Future<void> _stopSearch() async {
    final subscription = _subscription;
    _subscription = null;
    // NÃO aguardamos o cancel(): ele devolve um Future "pronto" do root zone que
    // nunca completa sob o FakeAsync dos testes de widget (a conexão ficava em
    // "Conectando…" para sempre) e, de todo modo, não precisamos esperar por ele.
    unawaited(subscription?.cancel());
    await discovery.stop();
    _searching = false;
  }

  void _applyFound(List<HubEndpoint> found) {
    // Ordem natural pelo nome do ar-condicionado: ArCondicionado_2 antes de ArCondicionado_10.
    _hubs = [...found]..sort((a, b) => compareNatural(a.name, b.name));
    _reselect();
  }

  /// Mantém a escolha da pessoa; senão prefere o último ar usado; senão o primeiro da lista.
  /// A comparação é pelo id do aparelho, então sobrevive a mudança de IP.
  void _reselect() {
    HubEndpoint? firstMatching(HubEndpoint? target) {
      if (target == null) return null;
      for (final hub in _hubs) {
        if (hub.sameDeviceAs(target)) return hub;
      }
      return null;
    }

    _selectedHub =
        firstMatching(_selectedHub) ??
        firstMatching(_lastHub) ??
        (_hubs.isEmpty ? null : _hubs.first);
  }

  /// A pessoa escolheu um ar-condicionado no dropdown.
  void selectHub(HubEndpoint hub) {
    if (!_hubs.contains(hub)) return;
    _selectedHub = hub;
    _notify();
  }

  /// Conecta ao ar-condicionado escolhido.
  Future<bool> connectSelected() {
    final hub = selectedHub;
    return hub == null ? Future.value(false) : connect(hub);
  }

  Future<bool> connectManual(String text) {
    final endpoint = HubEndpoint.tryParse(text);
    if (endpoint == null) {
      _connectError = Strings.invalidAddress;
      _notify();
      return Future.value(false);
    }
    return connect(endpoint);
  }

  Future<bool> connectDemo() => connect(HubEndpoint.demo);

  Future<bool> connect(HubEndpoint endpoint) async {
    if (_connecting) return false;
    _connecting = true;
    _connectError = null;
    _notify();

    final client = clientFactory(endpoint);
    try {
      final info = await client.info();
      if (_disposed) {
        client.close(); // a tela foi fechada durante a conexão
        return false;
      }
      if (!info.isDairmocracyHub) return _fail(client, Strings.notAHub);
      if (!info.isSupported) return _fail(client, Strings.unsupportedVersion);

      final named = endpoint.withIdentity(name: info.name, id: info.id);
      final voterId = await storage.voterId();
      final network = _networkName;
      if (!named.isDemo) {
        await storage.saveLastHub(named);
        _lastHub = named;
        if (network != null) {
          await storage.saveLastHubNetwork(network);
          _lastHubNetwork = network;
        }
      }
      await _stopSearch();
      _session = HubSession(
        endpoint: named,
        client: client,
        voterId: voterId,
        networkName: network,
      );
      _connecting = false;
      _notify();
      return true;
    } on HubError catch (error) {
      return _fail(client, messageForConnectError(error));
    } catch (_) {
      // Qualquer outra falha inesperada: avisa em vez de deixar "Conectando…" para sempre.
      return _fail(client, Strings.unreachable);
    }
  }

  bool _fail(HubClient client, String message) {
    client.close();
    _connecting = false;
    _connectError = message;
    _notify();
    return false;
  }

  /// Volta para a tela de conexão e procura hubs de novo.
  Future<void> disconnect() async {
    _session?.client.close();
    _session = null;
    _connectError = null;
    _notify();
    await startSearch();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    discovery.stop();
    _session?.client.close();
    super.dispose();
  }
}
