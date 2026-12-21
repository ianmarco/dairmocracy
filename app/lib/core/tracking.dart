// Notificação de acompanhamento: o que mostrar e o que − / + / OK fazem. Dart puro.
import 'format.dart';
import 'hub_client.dart';
import 'models.dart';
import 'stepper_math.dart';
import 'storage.dart';
import 'strings.dart';

/// Valor sugerido quando ainda não há voto nem temperatura definida.
const double trackingDefaultC = 22.0;

/// Quanto cada toque em − ou + muda o valor a votar.
const double trackingStepC = 0.5;

enum TrackingAction { minus, plus, confirm }

class TrackingInfo {
  const TrackingInfo({
    required this.acState,
    required this.setpointC,
    required this.voters,
    required this.yourVoteC,
    required this.draftC,
    required this.updatedAt,
    this.hubOffline = false,
    this.deviceName,
  });

  factory TrackingInfo.fromSnapshot(
    HubSnapshot snapshot,
    DateTime now, {
    bool hubOffline = false,
    double? draftC,
  }) => TrackingInfo(
    acState: snapshot.acState,
    setpointC: snapshot.setpointC,
    voters: snapshot.voters,
    yourVoteC: snapshot.yourVoteC,
    draftC: draftC,
    updatedAt: now,
    hubOffline: hubOffline,
  );

  /// Quando não deu para falar com o hub e não há dado nenhum.
  factory TrackingInfo.unreachable(DateTime now) => TrackingInfo(
    acState: 'on',
    setpointC: null,
    voters: 0,
    yourVoteC: null,
    draftC: null,
    updatedAt: now,
    hubOffline: true,
  );

  final String acState;
  final double? setpointC;
  final int voters;
  final double? yourVoteC;

  /// Valor mexido por − / + e ainda não confirmado (null = nenhum).
  final double? draftC;
  final DateTime updatedAt;
  final bool hubOffline;

  /// Nome do ar-condicionado (aparece no cabeçalho da notificação).
  final String? deviceName;

  TrackingInfo withDeviceName(String? name) => TrackingInfo(
    acState: acState,
    setpointC: setpointC,
    voters: voters,
    yourVoteC: yourVoteC,
    draftC: draftC,
    updatedAt: updatedAt,
    hubOffline: hubOffline,
    deviceName: name,
  );

  /// Só mostra − / + / OK quando o ar está ligado e o hub responde.
  bool get canVote => !hubOffline && acState == 'on';

  /// O número que a notificação mostra e que o OK vai votar.
  double get voteValueC => draftC ?? yourVoteC ?? setpointC ?? trackingDefaultC;

  /// Há uma mudança esperando o OK.
  bool get voteIsPending => draftC != null && draftC != yourVoteC;

  /// Ignora o horário: serve para não reenviar a mesma notificação.
  bool sameContentAs(TrackingInfo other) =>
      acState == other.acState &&
      setpointC == other.setpointC &&
      voters == other.voters &&
      yourVoteC == other.yourVoteC &&
      draftC == other.draftC &&
      hubOffline == other.hubOffline;

  String get title {
    if (hubOffline) return Strings.trackHubOffline;
    if (acState != 'on') return Strings.acStateLabel(acState);
    return Strings.trackVoteTitle(formatC(voteValueC));
  }

  String get body {
    if (hubOffline) {
      final last = setpointC;
      return last == null
          ? Strings.trackRetrying
          : Strings.trackLast(formatC(last));
    }
    if (acState != 'on') return Strings.acOffNote;
    final setpoint = setpointC;
    final mine = yourVoteC;
    return [
      setpoint == null
          ? Strings.trackNoVotesYet
          : Strings.trackSetpointShort(formatC(setpoint)),
      if (mine != null) Strings.yourVote(formatC(mine)),
    ].join(' · ');
  }

  /// Texto expandido (HTML simples do Android): o número a votar bem grande.
  String? get bigHtml {
    if (!canVote) return null;
    final hint = (voteIsPending || yourVoteC == null)
        ? Strings.trackConfirmHint
        : Strings.trackIsYourVote;
    final number = '${formatC(voteValueC)} ${Strings.unitC}';
    return '<big><big><big><b>$number</b></big></big></big><br>'
        '$hint<br>'
        '<small>$body · ${Strings.voters(voters)}</small>';
  }
}

/// Executa um toque em − / + / OK da notificação e devolve o que mostrar.
/// − e + só mexem no valor a votar (gravado em [storage]); o OK é que vota.
/// Roda também no isolate de fundo (app fechado), por isso só depende de
/// [HubClient] e [AppStorage].
Future<TrackingInfo> applyTrackingAction({
  required HubClient client,
  required AppStorage storage,
  required String voterId,
  required TrackingAction action,
  String? deviceName,
  DateTime? now,
}) async {
  final when = now ?? DateTime.now();
  try {
    final current = await client.status(voterId: voterId);
    if (!current.acOn) {
      await storage.clearTrackingDraft();
      return TrackingInfo.fromSnapshot(
        current,
        when,
      ).withDeviceName(deviceName);
    }

    final scale = StepScale(
      min: current.rangeC.min,
      max: current.rangeC.max,
      step: trackingStepC,
    );
    final draft = await storage.trackingDraft();
    final base =
        draft ?? current.yourVoteC ?? current.setpointC ?? trackingDefaultC;

    switch (action) {
      case TrackingAction.minus:
      case TrackingAction.plus:
        final next = action == TrackingAction.plus
            ? scale.stepUp(base)
            : scale.stepDown(base);
        await storage.setTrackingDraft(next);
        return TrackingInfo.fromSnapshot(
          current,
          when,
          draftC: next,
        ).withDeviceName(deviceName);
      case TrackingAction.confirm:
        final updated = await client.vote(
          voterId: voterId,
          value: scale.snap(base),
          unit: TempUnit.celsius,
        );
        await storage.clearTrackingDraft();
        return TrackingInfo.fromSnapshot(
          updated,
          when,
        ).withDeviceName(deviceName);
    }
  } on HubError {
    return TrackingInfo.unreachable(when).withDeviceName(deviceName);
  }
}
