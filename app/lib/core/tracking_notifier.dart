import 'tracking.dart';

/// Quem mostra a notificação de acompanhamento. A implementação real usa o plugin
/// (lib/state/local_tracking_notifier.dart); os testes usam dublês.
abstract class TrackingNotifier {
  /// Prepara e pede permissão, se for preciso. Devolve false se negada/indisponível.
  Future<bool> start();

  Future<void> update(TrackingInfo info);

  /// True se a pessoa removeu (arrastou) a notificação.
  Future<bool> wasDismissed();

  /// Remove a notificação.
  Future<void> stop();
}

/// Não faz nada. Padrão nos testes de widget e onde não há notificações.
class NoopTrackingNotifier implements TrackingNotifier {
  const NoopTrackingNotifier();

  @override
  Future<bool> start() async => true;

  @override
  Future<void> update(TrackingInfo info) async {}

  @override
  Future<bool> wasDismissed() async => false;

  @override
  Future<void> stop() async {}
}
