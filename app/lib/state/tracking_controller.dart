// Liga a votação à notificação de acompanhamento: mostra o valor a votar e a
// temperatura atual. Ligar/desligar a notificação é decisão das configurações do celular.
import 'dart:async';

import '../core/storage.dart';
import '../core/tracking.dart';
import '../core/tracking_notifier.dart';
import 'vote_controller.dart';

class TrackingController {
  TrackingController({
    required this.vote,
    required this.notifier,
    required this.storage,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final VoteController vote;
  final TrackingNotifier notifier;
  final AppStorage storage;
  final DateTime Function() _clock;

  bool _active = false;
  bool _disposed = false;
  bool _pushing = false;
  bool _pushAgain = false;
  TrackingInfo? _last;

  Future<void> start() async {
    vote.addListener(_onVote);
    // Uma conexão nova começa sem "valor a votar" pendente de antes.
    await storage.clearTrackingDraft();
    final granted = await notifier.start();
    if (_disposed || !granted) return;
    _active = true;
    await _push();
  }

  void _onVote() => unawaited(_push());

  // Uma atualização por vez; se chegar outra no meio, repete no final.
  Future<void> _push() async {
    if (_pushing) {
      _pushAgain = true;
      return;
    }
    _pushing = true;
    try {
      do {
        _pushAgain = false;
        await _pushOnce();
      } while (_pushAgain && !_disposed);
    } finally {
      _pushing = false;
    }
  }

  Future<void> _pushOnce() async {
    if (!_active || _disposed) return;
    final snapshot = vote.snapshot;
    if (snapshot == null) return;

    final last = _last;
    // Se o seu voto mudou (ex.: votou pelo app), o "valor a votar" pendente perde o sentido.
    if (last != null && last.yourVoteC != snapshot.yourVoteC) {
      await storage.clearTrackingDraft();
    }
    final info = TrackingInfo.fromSnapshot(
      snapshot,
      _clock(),
      hubOffline: vote.hubOffline,
      draftC: await storage.trackingDraft(),
    ).withDeviceName(vote.session.endpoint.name);
    if (last != null && last.sameContentAs(info)) return;

    if (last != null && await notifier.wasDismissed()) {
      // A pessoa removeu a notificação: respeitamos até a próxima conexão.
      _active = false;
      return;
    }
    _last = info;
    await notifier.update(info);
  }

  void dispose() {
    _disposed = true;
    vote.removeListener(_onVote);
    if (_active) unawaited(notifier.stop());
  }
}
