import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:dairmocracy/core/storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('o código do eleitor é criado uma vez e depois reaproveitado', () async {
    var calls = 0;
    final store = MemoryStore();
    final storage = AppStorage(
      store,
      idGenerator: () => 'id-numero-${++calls}',
    );
    expect(await storage.voterId(), equals('id-numero-1'));
    expect(await storage.voterId(), equals('id-numero-1'));
    expect(calls, equals(1));
    // "reabrir o app": novo AppStorage sobre o mesmo armazenamento
    expect(
      await AppStorage(store, idGenerator: () => 'outro-id').voterId(),
      equals('id-numero-1'),
    );
  });

  test('último hub: ausente, salvo, esquecido', () async {
    final storage = AppStorage(MemoryStore());
    expect(await storage.lastHub(), isNull);
    const hub = HubEndpoint(host: '192.168.1.20', port: 8080, name: 'Sala 3');
    await storage.saveLastHub(hub);
    final back = await storage.lastHub();
    expect(back, equals(hub));
    expect(back!.name, equals('Sala 3'));
    await storage.forgetLastHub();
    expect(await storage.lastHub(), isNull);
  });

  test('dado corrompido é ignorado em vez de derrubar o app', () async {
    final store = MemoryStore();
    await store.write(AppStorage.lastHubKey, '{isso não é json');
    expect(await AppStorage(store).lastHub(), isNull);
    await store.write(AppStorage.lastHubKey, '{"host": 1}');
    expect(await AppStorage(store).lastHub(), isNull);
  });

  test('valor a votar da notificação: grava, lê e limpa', () async {
    final store = MemoryStore();
    expect(await AppStorage(store).trackingDraft(), isNull);
    await AppStorage(store).setTrackingDraft(23.5);
    expect(await AppStorage(store).trackingDraft(), equals(23.5));
    await AppStorage(store).clearTrackingDraft();
    expect(await AppStorage(store).trackingDraft(), isNull);
  });

  test('valor gravado ilegível é ignorado', () async {
    final store = MemoryStore();
    await store.write(AppStorage.trackingDraftKey, 'lixo');
    expect(await AppStorage(store).trackingDraft(), isNull);
  });
}
