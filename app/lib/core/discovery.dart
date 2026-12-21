// Descoberta de hubs na rede (contrato DAT-02). A implementação nativa (mDNS/Bonjour)
// fica em lib/state/nsd_discovery.dart; aqui só a interface e dublês para testes.
import 'hub_endpoint.dart';

abstract class HubDiscovery {
  /// Emite a lista COMPLETA de hubs encontrados a cada mudança.
  /// Falhas (ex.: sem permissão de rede local) saem pelo canal de erro do stream.
  Stream<List<HubEndpoint>> start();
  Future<void> stop();
}

/// Descoberta de mentira: devolve uma lista fixa (testes e demonstrações).
class StaticDiscovery implements HubDiscovery {
  StaticDiscovery(this.hubs);
  final List<HubEndpoint> hubs;

  @override
  Stream<List<HubEndpoint>> start() => Stream.value(hubs);

  @override
  Future<void> stop() async {}
}

/// Descoberta que sempre falha (simula "sem permissão").
class FailingDiscovery implements HubDiscovery {
  FailingDiscovery([this.error = 'sem permissão']);
  final Object error;

  @override
  Stream<List<HubEndpoint>> start() => Stream.error(error);

  @override
  Future<void> stop() async {}
}
