// Modo demonstração: simula o hub dentro do app, sem rede e sem permissões.
// ATENÇÃO: repete as regras do hub (que é a fonte da verdade) só para apresentação.
// A paridade é garantida pelos cenários compartilhados em shared/scenarios.json.
import 'dart:math';

import 'hub_client.dart';
import 'models.dart';

class DemoHubClient implements HubClient {
  DemoHubClient({
    this.name = 'ArCondicionado_1',
    this.deviceId = 'demo-1',
    Random? random,
    this.minC = 14,
    this.maxC = 30,
    this.toleranceC = 4,
    this.stepC = 0.5,
    this.minVotesForOutlier = 3,
  }) : _random = random ?? Random();

  final String name;
  final String deviceId;
  final double minC;
  final double maxC;
  final double toleranceC;
  final double stepC;
  final int minVotesForOutlier;
  final Random _random;
  final Map<String, double> _votes = {};

  static const List<String> _tooCold = [
    'Opa! Isso aí é temperatura de câmara frigorífica. Escolha um valor entre {min} e {max} °C, os pinguins agradecem.',
    'Calma, isto é um escritório, não a Antártida. Vote entre {min} e {max} °C.',
    'Brrr! Nem o Frozen votaria nisso. Tente algo entre {min} e {max} °C.',
  ];
  static const List<String> _tooHot = [
    'Isso é temperatura de forno de pizza! Vote entre {min} e {max} °C, por favor.',
    'Quer assar um bolo? Escolha um valor entre {min} e {max} °C.',
    'Nem no Saara! Um valor entre {min} e {max} °C serve para humanos comuns.',
  ];
  static const String _notANumber =
      'Isso não parece uma temperatura. Digite um número entre {min} e {max} °C.';

  @override
  Future<HubInfo> info() async => HubInfo(
    service: HubInfo.serviceId,
    apiVersion: HubInfo.supportedApiVersion,
    name: name,
    id: deviceId,
  );

  @override
  Future<HubSnapshot> status({String? voterId}) async => _snapshot(voterId);

  @override
  Future<HubSnapshot> vote({
    required String voterId,
    required double value,
    required TempUnit unit,
    String locale = 'pt-BR',
  }) async {
    if (!value.isFinite) throw _refusal('not_a_number', _notANumber);
    final celsius = _round1(
      unit == TempUnit.celsius ? value : (value - 32) * 5 / 9,
    );
    if (celsius < minC) {
      throw _refusal('too_cold', _tooCold[_random.nextInt(_tooCold.length)]);
    }
    if (celsius > maxC) {
      throw _refusal('too_hot', _tooHot[_random.nextInt(_tooHot.length)]);
    }
    _votes[voterId] = celsius;
    return _snapshot(voterId);
  }

  @override
  void close() {}

  HubError _refusal(String code, String template) => HubError(
    code,
    template.replaceAll('{min}', _g(minC)).replaceAll('{max}', _g(maxC)),
    httpStatus: 422,
  );

  static String _g(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  static double _round1(double v) => (v * 10).roundToDouble() / 10;

  static double _median(List<double> values) {
    final sorted = [...values]..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[mid]
        : (sorted[mid - 1] + sorted[mid]) / 2;
  }

  HubSnapshot _snapshot(String? voterId) {
    double? setpoint;
    if (_votes.isNotEmpty) {
      var kept = _votes.values.toList();
      if (kept.length >= minVotesForOutlier) {
        final med = _median(kept);
        kept = kept.where((v) => (v - med).abs() <= toleranceC).toList();
      }
      final mean = kept.reduce((a, b) => a + b) / kept.length;
      setpoint = (mean / stepC + 0.5).floorToDouble() * stepC;
    }
    return HubSnapshot(
      acState: 'on',
      setpointC: setpoint,
      voters: _votes.length,
      rangeC: RangeC(minC, maxC),
      yourVoteC: voterId == null ? null : _votes[voterId],
    );
  }
}
