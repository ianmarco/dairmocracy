// Descoberta nativa do hub (contrato DAT-02): procura o serviço `_dairmocracy._tcp`.
// ÚNICO arquivo que depende do plugin `nsd`; se a API do plugin mudar, só este arquivo muda.
import 'dart:async';
import 'dart:convert';

import 'package:nsd/nsd.dart' as nsd;

import '../core/discovery.dart';
import '../core/hub_endpoint.dart';

const String kServiceType = '_dairmocracy._tcp';

class NsdHubDiscovery implements HubDiscovery {
  nsd.Discovery? _discovery;
  StreamController<List<HubEndpoint>>? _controller;
  final Map<String, HubEndpoint> _found = {};

  @override
  Stream<List<HubEndpoint>> start() {
    final controller = StreamController<List<HubEndpoint>>();
    _controller = controller;
    _found.clear();

    () async {
      try {
        final discovery = await nsd.startDiscovery(
          kServiceType,
          autoResolve: true,
          ipLookupType: nsd.IpLookupType.v4,
        );
        if (controller.isClosed) {
          // stop() foi chamado enquanto a busca ainda iniciava: desfaz.
          await nsd.stopDiscovery(discovery);
          return;
        }
        _discovery = discovery;
        discovery.addServiceListener((service, status) {
          final key = service.name ?? '';
          if (status == nsd.ServiceStatus.found) {
            final endpoint = _toEndpoint(service);
            if (endpoint != null) _found[key] = endpoint;
          } else {
            _found.remove(key);
          }
          if (!controller.isClosed) controller.add(_found.values.toList());
        });
      } catch (error, stack) {
        // Ex.: usuário negou a permissão de rede local. A tela avisa e oferece digitar o IP.
        if (!controller.isClosed) controller.addError(error, stack);
      }
    }();

    return controller.stream;
  }

  HubEndpoint? _toEndpoint(nsd.Service service) {
    final port = service.port;
    if (port == null) return null;
    final addresses = service.addresses;
    var host = (addresses != null && addresses.isNotEmpty)
        ? addresses.first.address
        : service.host;
    if (host == null || host.isEmpty) return null;
    if (host.endsWith('.')) {
      // "meu-mac.local." -> "meu-mac.local"
      host = host.substring(0, host.length - 1);
    }
    // Nunca usa o IP como nome: o endereço de rede não deve aparecer na tela.
    return HubEndpoint(
      host: host,
      port: port,
      name: service.name ?? 'Ar-condicionado',
      id: _txtValue(service, 'id'),
    );
  }

  /// Lê um valor do registro TXT do anúncio (ex.: o `id` do aparelho).
  String? _txtValue(nsd.Service service, String key) {
    final raw = service.txt?[key];
    if (raw == null || raw.isEmpty) return null;
    return utf8.decode(raw, allowMalformed: true);
  }

  @override
  Future<void> stop() async {
    // Captura tudo ANTES de qualquer await: se start() for chamado de novo logo
    // em seguida, este stop() não pode fechar o controlador novo.
    final discovery = _discovery;
    final controller = _controller;
    _discovery = null;
    _controller = null;
    if (controller != null && !controller.isClosed) {
      // Sem await: o Future de close() só completa quando o fim do stream é consumido.
      unawaited(controller.close());
    }
    if (discovery != null) {
      try {
        await nsd.stopDiscovery(discovery);
      } catch (_) {
        // já parado
      }
    }
  }
}
