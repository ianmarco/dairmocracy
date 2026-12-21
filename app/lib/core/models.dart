// Modelos do contrato da API do hub (PROJECT.md, DAT-01). Dart puro, sem Flutter.

/// Unidade em que a pessoa digita o voto. O hub converte °F em °C; o app só exibe °C.
enum TempUnit {
  celsius('C'),
  fahrenheit('F');

  const TempUnit(this.code);
  final String code;
}

class RangeC {
  const RangeC(this.min, this.max);
  final double min;
  final double max;

  factory RangeC.fromJson(Map<String, dynamic> json) =>
      RangeC((json['min'] as num).toDouble(), (json['max'] as num).toDouble());
}

/// Estado atual devolvido por `GET /status` e `POST /vote`.
class HubSnapshot {
  const HubSnapshot({
    required this.acState,
    required this.setpointC,
    required this.voters,
    required this.rangeC,
    required this.yourVoteC,
  });

  /// "on", "off" ou "offline".
  final String acState;
  final double? setpointC;
  final int voters;
  final RangeC rangeC;
  final double? yourVoteC;

  bool get acOn => acState == 'on';

  factory HubSnapshot.fromJson(Map<String, dynamic> json) => HubSnapshot(
    acState: json['ac_state'] as String,
    setpointC: (json['setpoint_c'] as num?)?.toDouble(),
    voters: (json['voters'] as num).toInt(),
    rangeC: RangeC.fromJson(json['range_c'] as Map<String, dynamic>),
    yourVoteC: (json['your_vote_c'] as num?)?.toDouble(),
  );
}

/// Identidade do hub, devolvida por `GET /info`.
class HubInfo {
  const HubInfo({
    required this.service,
    required this.apiVersion,
    required this.name,
    this.id,
  });

  static const String serviceId = 'dairmocracy-hub';
  static const int supportedApiVersion = 1;

  final String service;
  final int apiVersion;

  /// Nome do ar-condicionado (ex.: "ArCondicionado_1").
  final String name;

  /// Identificador estável do aparelho; hubs mais antigos podem não enviar.
  final String? id;

  bool get isDairmocracyHub => service == serviceId;
  bool get isSupported => apiVersion == supportedApiVersion;

  factory HubInfo.fromJson(Map<String, dynamic> json) => HubInfo(
    service: json['service'] as String,
    apiVersion: (json['api_version'] as num).toInt(),
    name: json['name'] as String,
    id: json['id'] as String?,
  );
}

enum HubErrorKind {
  refusedVote,
  acUnavailable,
  forbiddenNetwork,
  unreachable,
  badResponse,
  other,
}

/// Erro devolvido pelo hub (`{"error":{"code","message"}}`) ou falha de comunicação.
class HubError implements Exception {
  const HubError(this.code, this.message, {this.httpStatus});

  final String code;

  /// Para recusas de voto, já vem pronta e bem-humorada do hub: pode ir direto para a tela.
  final String message;
  final int? httpStatus;

  HubErrorKind get kind => switch (code) {
    'too_cold' || 'too_hot' || 'not_a_number' => HubErrorKind.refusedVote,
    'ac_unavailable' => HubErrorKind.acUnavailable,
    'forbidden_network' => HubErrorKind.forbiddenNetwork,
    'unreachable' => HubErrorKind.unreachable,
    'bad_response' => HubErrorKind.badResponse,
    _ => HubErrorKind.other,
  };

  @override
  String toString() => 'HubError($code): $message';
}
