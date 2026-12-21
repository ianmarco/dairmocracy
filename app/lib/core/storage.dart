// Armazenamento local: código do eleitor e último hub usado. Dart puro (a gravação real
// fica em lib/state/prefs_store.dart, que usa shared_preferences).
import 'dart:convert';

import 'hub_endpoint.dart';
import 'voter_id.dart';

abstract class LocalStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// Recarrega do disco: outro isolate (a notificação) pode ter gravado algo.
  Future<void> refresh();
}

class MemoryStore implements LocalStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<void> refresh() async {}
}

class AppStorage {
  AppStorage(this._store, {String Function()? idGenerator})
    : _newId = idGenerator ?? generateVoterId;

  static const String voterKey = 'voter_id';
  static const String lastHubKey = 'last_hub';
  static const String trackingDraftKey = 'tracking_draft_c';
  static const String lastHubNetworkKey = 'last_hub_network';

  final LocalStore _store;
  final String Function() _newId;

  /// Devolve sempre o mesmo código; cria e guarda um na primeira vez.
  Future<String> voterId() async {
    final saved = await _store.read(voterKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final id = _newId();
    await _store.write(voterKey, id);
    return id;
  }

  Future<HubEndpoint?> lastHub() async {
    final raw = await _store.read(lastHubKey);
    if (raw == null) return null;
    try {
      return HubEndpoint.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null; // dado corrompido: ignora em vez de travar o app
    }
  }

  Future<void> saveLastHub(HubEndpoint endpoint) =>
      _store.write(lastHubKey, jsonEncode(endpoint.toJson()));

  Future<void> forgetLastHub() async {
    await _store.delete(lastHubKey);
    await _store.delete(lastHubNetworkKey);
  }

  /// Nome do Wi-Fi em que o último hub foi usado (para mostrar na lista).
  Future<String?> lastHubNetwork() => _store.read(lastHubNetworkKey);

  Future<void> saveLastHubNetwork(String name) =>
      _store.write(lastHubNetworkKey, name);

  /// Valor que a notificação vai votar quando a pessoa tocar em OK (mexido por − e +).
  /// Fica gravado porque o − / + / OK rodam em outro isolate, sem acesso à memória do app.
  Future<double?> trackingDraft() async {
    await _store.refresh();
    final raw = await _store.read(trackingDraftKey);
    return raw == null ? null : double.tryParse(raw);
  }

  Future<void> setTrackingDraft(double celsius) =>
      _store.write(trackingDraftKey, celsius.toString());

  Future<void> clearTrackingDraft() => _store.delete(trackingDraftKey);
}
