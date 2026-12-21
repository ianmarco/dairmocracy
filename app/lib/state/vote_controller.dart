// Estado da tela de votação: acompanha o status do hub e envia votos.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/models.dart';
import '../core/strings.dart';
import 'connection_controller.dart';

class VoteController extends ChangeNotifier {
  /// [pollInterval] nulo desliga a atualização automática (útil em testes).
  VoteController({
    required this.session,
    this.pollInterval = const Duration(seconds: 3),
  });

  final HubSession session;
  final Duration? pollInterval;

  HubSnapshot? _snapshot;
  bool _sending = false;
  bool _refreshing = false;
  bool _hubOffline = false;
  String? _message;
  bool _messageIsRefusal = false;
  Timer? _timer;
  bool _disposed = false;

  HubSnapshot? get snapshot => _snapshot;
  bool get sending => _sending;
  bool get hubOffline => _hubOffline;
  String? get message => _message;
  bool get messageIsRefusal => _messageIsRefusal;

  /// Só desabilita o botão se o hub já avisou que o ar não está ligado.
  bool get canVote => !_sending && (_snapshot?.acOn ?? true);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    refresh();
    final interval = pollInterval;
    if (interval != null) {
      _timer = Timer.periodic(interval, (_) => refresh());
    }
  }

  Future<void> refresh() async {
    if (_sending || _refreshing) return;
    _refreshing = true;
    try {
      _snapshot = await session.client.status(voterId: session.voterId);
      _hubOffline = false;
    } on HubError {
      _hubOffline = true;
    } catch (_) {
      _hubOffline =
          true; // falha inesperada: trata como "sem contato" em vez de estourar
    } finally {
      _refreshing = false;
    }
    _notify();
  }

  void clearMessage() {
    _message = null;
    _notify();
  }

  /// Devolve true se o voto foi aceito. [text] aceita vírgula ou ponto decimal.
  Future<bool> submit(String text, TempUnit unit) async {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    if (value == null) {
      _message = Strings.notANumber;
      _messageIsRefusal = true;
      _notify();
      return false;
    }
    return submitValue(value, unit);
  }

  /// Envia um voto já numérico (o knob entrega números, não texto).
  Future<bool> submitValue(double value, TempUnit unit) async {
    if (!value.isFinite) {
      _message = Strings.notANumber;
      _messageIsRefusal = true;
      _notify();
      return false;
    }

    _sending = true;
    _message = null;
    _notify();
    try {
      _snapshot = await session.client.vote(
        voterId: session.voterId,
        value: value,
        unit: unit,
      );
      _hubOffline = false;
      _sending = false;
      _notify();
      return true;
    } on HubError catch (error) {
      _sending = false;
      _messageIsRefusal = false;
      switch (error.kind) {
        case HubErrorKind.refusedVote:
          _message = error.message; // já vem pronta e bem-humorada do hub
          _messageIsRefusal = true;
        case HubErrorKind.acUnavailable:
          _message = error.message;
        case HubErrorKind.unreachable || HubErrorKind.forbiddenNetwork:
          _hubOffline = true;
          _message = Strings.voteNotSent;
        default:
          _message = Strings.genericVoteError;
      }
      _notify();
      if (error.kind == HubErrorKind.acUnavailable) unawaited(refresh());
      return false;
    } catch (_) {
      // Falha inesperada: destrava o botão em vez de ficar em "Enviando…" para sempre.
      _sending = false;
      _messageIsRefusal = false;
      _message = Strings.genericVoteError;
      _notify();
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
