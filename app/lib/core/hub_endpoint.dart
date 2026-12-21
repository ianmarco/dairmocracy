// Endereço de um hub na rede local. Dart puro.

class HubEndpoint {
  const HubEndpoint({
    required this.host,
    required this.port,
    required this.name,
    this.id,
  });

  static const int defaultPort = 8080;

  /// Hub fictício do modo demonstração (não usa rede).
  static const HubEndpoint demo = HubEndpoint(
    host: 'demo',
    port: 0,
    name: 'ArCondicionado_1',
    id: 'demo-1',
  );

  /// Ar-condicionado de demonstração número [n] (ArCondicionado_n); usado nos testes.
  static HubEndpoint demoAt(int n) => HubEndpoint(
    host: 'demo',
    port: 0,
    name: 'ArCondicionado_$n',
    id: 'demo-$n',
  );

  final String host;
  final int port;
  final String name;

  /// Identificador estável do aparelho (vem do anúncio/`/info`); null em hubs antigos.
  final String? id;

  bool get isDemo => host == 'demo' && port == 0;
  String get address => '$host:$port';
  Uri get apiBase =>
      Uri(scheme: 'http', host: host, port: port, path: '/api/v1');

  static final RegExp _pattern = RegExp(
    r'^(?:http://)?([A-Za-z0-9.\-]+)(?::(\d{1,5}))?/?$',
  );

  /// Aceita `192.168.1.20`, `192.168.1.20:8080`, `http://192.168.1.20:8080` ou nome de host.
  /// Sem porta, usa 8080. Devolve null se o texto não for um endereço válido (IPv6 e https não são aceitos).
  static HubEndpoint? tryParse(String raw, {String? name}) {
    final match = _pattern.firstMatch(raw.trim());
    if (match == null) return null;
    final host = match.group(1)!;
    final port = match.group(2) == null
        ? defaultPort
        : int.parse(match.group(2)!);
    if (port < 1 || port > 65535) return null;
    return HubEndpoint(host: host, port: port, name: name ?? host);
  }

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'name': name,
    if (id != null) 'id': id,
  };

  factory HubEndpoint.fromJson(Map<String, dynamic> json) => HubEndpoint(
    host: json['host'] as String,
    port: (json['port'] as num).toInt(),
    name: json['name'] as String,
    id: json['id'] as String?,
  );

  HubEndpoint withName(String newName) =>
      HubEndpoint(host: host, port: port, name: newName, id: id);

  /// Mesmo endereço, com o nome e o id que o próprio hub informou em `/info`.
  HubEndpoint withIdentity({required String name, String? id}) =>
      HubEndpoint(host: host, port: port, name: name, id: id ?? this.id);

  /// É o mesmo aparelho? Compara pelo id (sobrevive a mudança de IP); sem id, por endereço.
  bool sameDeviceAs(HubEndpoint other) {
    if (id != null && other.id != null) return id == other.id;
    return host == other.host && port == other.port;
  }

  @override
  bool operator ==(Object other) =>
      other is HubEndpoint &&
      other.host == host &&
      other.port == port &&
      other.id == id;

  @override
  int get hashCode => Object.hash(host, port, id);

  @override
  String toString() => 'HubEndpoint($name @ $address)';
}
