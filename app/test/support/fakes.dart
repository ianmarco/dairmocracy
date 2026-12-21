import 'dart:async';

import 'package:dairmocracy/core/discovery.dart';
import 'package:dairmocracy/core/hub_client.dart';
import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:dairmocracy/core/models.dart';
import 'package:dairmocracy/core/tracking.dart';
import 'package:dairmocracy/core/tracking_notifier.dart';

HubSnapshot snap({
  String ac = 'on',
  double? setpoint,
  int voters = 0,
  double? mine,
}) => HubSnapshot(
  acState: ac,
  setpointC: setpoint,
  voters: voters,
  rangeC: const RangeC(14, 30),
  yourVoteC: mine,
);

/// Cliente de mentira com comportamento configurável por teste.
class FakeHubClient implements HubClient {
  HubInfo infoResult = const HubInfo(
    service: 'dairmocracy-hub',
    apiVersion: 1,
    name: 'Sala 3',
  );
  Future<HubInfo> Function()? onInfo;
  Future<HubSnapshot> Function(String? voterId)? onStatus;
  Future<HubSnapshot> Function(String voterId, double value, TempUnit unit)?
  onVote;

  int statusCalls = 0;
  int voteCalls = 0;
  double? lastValue;
  TempUnit? lastUnit;
  bool closed = false;

  @override
  Future<HubInfo> info() =>
      onInfo != null ? onInfo!() : Future.value(infoResult);

  @override
  Future<HubSnapshot> status({String? voterId}) {
    statusCalls++;
    return onStatus != null ? onStatus!(voterId) : Future.value(snap());
  }

  @override
  Future<HubSnapshot> vote({
    required String voterId,
    required double value,
    required TempUnit unit,
    String locale = 'pt-BR',
  }) {
    voteCalls++;
    lastValue = value;
    lastUnit = unit;
    return onVote != null
        ? onVote!(voterId, value, unit)
        : Future.value(snap(setpoint: value, voters: 1, mine: value));
  }

  @override
  void close() => closed = true;
}

/// Notificador de mentira: registra o que foi pedido.
class FakeNotifier implements TrackingNotifier {
  bool grant = true;
  bool dismissed = false;
  int starts = 0;
  int stops = 0;
  final List<TrackingInfo> updates = [];

  @override
  Future<bool> start() async {
    starts++;
    return grant;
  }

  @override
  Future<void> update(TrackingInfo info) async => updates.add(info);

  @override
  Future<bool> wasDismissed() async => dismissed;

  @override
  Future<void> stop() async => stops++;
}

/// Descoberta que o teste controla: `emit` empurra uma nova lista de hubs.
class ControllableDiscovery implements HubDiscovery {
  StreamController<List<HubEndpoint>>? _controller;

  void emit(List<HubEndpoint> hubs) => _controller?.add(hubs);

  @override
  Stream<List<HubEndpoint>> start() {
    _controller = StreamController<List<HubEndpoint>>();
    return _controller!.stream;
  }

  @override
  Future<void> stop() async {
    _controller?.close();
    _controller = null;
  }
}
