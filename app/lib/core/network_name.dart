// Nome da rede Wi-Fi mostrado nas telas. Dart puro; a leitura real fica em
// state/wifi_network_name.dart (plugin network_info_plus + permissão de localização).
import 'strings.dart';

abstract class NetworkNameProvider {
  /// Nome (SSID) do Wi-Fi atual, ou null se não der para saber (sem permissão,
  /// localização desligada, sem Wi-Fi, iPhone sem conta paga de desenvolvedor...).
  /// Com [askPermission], pode abrir o pedido de permissão do sistema.
  Future<String?> currentName({bool askPermission = false});
}

/// Não sabe o nome. Padrão nos testes e onde a leitura não é possível.
class NoNetworkNameProvider implements NetworkNameProvider {
  const NoNetworkNameProvider();

  @override
  Future<String?> currentName({bool askPermission = false}) async => null;
}

/// Nome fixo, para testes. Guarda se a permissão foi pedida em cada consulta.
class FixedNetworkNameProvider implements NetworkNameProvider {
  FixedNetworkNameProvider(this.name);

  String? name;
  final List<bool> asked = [];

  @override
  Future<String?> currentName({bool askPermission = false}) async {
    asked.add(askPermission);
    return name;
  }
}

/// Limpa o que o sistema devolve: o Android pode entregar o nome entre aspas ou
/// "<unknown ssid>" quando falta permissão.
String? cleanSsid(String? raw) {
  if (raw == null) return null;
  var s = raw.trim();
  if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
    s = s.substring(1, s.length - 1).trim();
  }
  if (s.isEmpty) return null;
  final lower = s.toLowerCase();
  if (lower == '<unknown ssid>' ||
      lower == 'unknown ssid' ||
      lower == '<none>' ||
      lower == '0x') {
    return null;
  }
  return s;
}

/// Texto exibido para a rede: o nome do Wi-Fi ou, sem ele, um texto genérico (nunca outro nome).
String networkLabel(String? name) => name ?? Strings.networkFallback;
