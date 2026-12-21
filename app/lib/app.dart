import 'package:material_ui/material_ui.dart';

import 'core/client_factory.dart';
import 'core/discovery.dart';
import 'core/network_name.dart';
import 'core/storage.dart';
import 'core/strings.dart';
import 'core/tracking_notifier.dart';
import 'state/connection_controller.dart';
import 'state/tracking_controller.dart';
import 'state/vote_controller.dart';
import 'ui/connection_screen.dart';
import 'ui/vote_screen.dart';

/// Raiz do app: mostra a tela de conexão até haver uma sessão com um hub; depois, a votação.
class DairmocracyApp extends StatefulWidget {
  const DairmocracyApp({
    super.key,
    required this.storage,
    required this.discovery,
    this.clientFactory = defaultClientFactory,
    this.pollInterval = const Duration(seconds: 3),
    this.notifier = const NoopTrackingNotifier(),
    this.networkNames = const NoNetworkNameProvider(),
  });

  final AppStorage storage;
  final HubDiscovery discovery;
  final HubClientFactory clientFactory;

  /// Intervalo de atualização do status; nulo desliga (testes).
  final Duration? pollInterval;

  /// Quem mostra a notificação de acompanhamento (padrão: nenhum).
  final TrackingNotifier notifier;

  /// Quem descobre o nome do Wi-Fi (padrão: ninguém, mostra o texto genérico).
  final NetworkNameProvider networkNames;

  @override
  State<DairmocracyApp> createState() => _DairmocracyAppState();
}

class _DairmocracyAppState extends State<DairmocracyApp> {
  late final ConnectionController _connection;

  @override
  void initState() {
    super.initState();
    _connection = ConnectionController(
      discovery: widget.discovery,
      storage: widget.storage,
      clientFactory: widget.clientFactory,
      networkNames: widget.networkNames,
    );
    _connection.init();
  }

  @override
  void dispose() {
    _connection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      // IMPORTANTE: o Navigator constrói o `home` uma única vez; trocar o `home`
      // depois NÃO atualiza a tela. Por isso a troca conexão <-> votação acontece
      // DENTRO de _Root, que é sempre o mesmo widget.
      home: _Root(
        connection: _connection,
        pollInterval: widget.pollInterval,
        storage: widget.storage,
        notifier: widget.notifier,
      ),
    );
  }
}

/// Decide qual tela mostrar e cuida do ciclo de vida do controlador de votação.
class _Root extends StatefulWidget {
  const _Root({
    required this.connection,
    required this.pollInterval,
    required this.storage,
    required this.notifier,
  });

  final ConnectionController connection;
  final Duration? pollInterval;
  final AppStorage storage;
  final TrackingNotifier notifier;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  VoteController? _vote;
  TrackingController? _tracking;
  HubSession? _voteFor;

  @override
  void initState() {
    super.initState();
    widget.connection.addListener(_onConnectionChanged);
  }

  void _onConnectionChanged() {
    final session = widget.connection.session;
    if (identical(session, _voteFor)) return;
    final oldVote = _vote;
    final oldTracking = _tracking;
    setState(() {
      _voteFor = session;
      if (session == null) {
        _vote = null;
        _tracking = null;
      } else {
        final vote = VoteController(
          session: session,
          pollInterval: widget.pollInterval,
        )..start();
        _vote = vote;
        _tracking = TrackingController(
          vote: vote,
          notifier: widget.notifier,
          storage: widget.storage,
        )..start();
      }
    });
    // Descarta os antigos só depois do quadro, para a tela antiga se desligar
    // deles antes. A notificação sai primeiro (o tracking a remove ao ser descartado).
    if (oldVote != null || oldTracking != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldTracking?.dispose();
        oldVote?.dispose();
      });
    }
  }

  @override
  void dispose() {
    widget.connection.removeListener(_onConnectionChanged);
    _tracking?.dispose();
    _vote?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vote = _vote;
    final session = _voteFor;
    if (vote == null || session == null) {
      return ConnectionScreen(controller: widget.connection);
    }
    return VoteScreen(
      controller: vote,
      networkLabel: networkLabel(session.networkName),
      deviceName: session.endpoint.name,
      onChangeHub: widget.connection.disconnect,
    );
  }
}
