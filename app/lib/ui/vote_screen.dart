import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/stepper_math.dart';
import '../core/strings.dart';
import '../core/temperature.dart';
import '../state/vote_controller.dart';
import 'app_footer.dart';
import 'brand_title.dart';

class VoteScreen extends StatefulWidget {
  const VoteScreen({
    super.key,
    required this.controller,
    required this.networkLabel,
    required this.deviceName,
    required this.onChangeHub,
  });

  final VoteController controller;

  /// Nome do Wi-Fi (ou texto genérico) mostrado no cartão de status.
  final String networkLabel;

  /// Nome do ar-condicionado escolhido (ex.: ArCondicionado_1).
  final String deviceName;

  /// Volta para a tela de procurar o sinal Wi-Fi (seta de voltar e botão voltar do sistema).
  final VoidCallback onChangeHub;

  @override
  State<VoteScreen> createState() => _VoteScreenState();
}

class _VoteScreenState extends State<VoteScreen>
    with SingleTickerProviderStateMixin {
  static const double _defaultStartC = 22.0;

  /// Entrada (250 ms) + parada para ler (2 s) + saída (250 ms).
  late final AnimationController _registered = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2500),
  );

  TempUnit _unit = TempUnit.celsius;
  double _value = _defaultStartC; // sempre na unidade escolhida
  bool _initialized = false;

  StepScale get _scale => stepScaleFor(_unit);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onController);
    _initFromSnapshot(notify: false);
  }

  @override
  void didUpdateWidget(VoteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onController);
      widget.controller.addListener(_onController);
      _initialized = false;
      _initFromSnapshot(notify: false);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    _registered.dispose();
    super.dispose();
  }

  void _onController() {
    if (!_initialized) _initFromSnapshot(notify: true);
  }

  /// Começa no seu voto; sem voto, na temperatura definida; senão, em 22 °C.
  void _initFromSnapshot({required bool notify}) {
    final snapshot = widget.controller.snapshot;
    if (snapshot == null) return;
    _initialized = true;
    final start = snapshot.yourVoteC ?? snapshot.setpointC ?? _defaultStartC;
    final snapped = _scale.snap(start);
    if (notify && mounted) {
      setState(() => _value = snapped);
    } else {
      _value = snapped;
    }
  }

  void _step(int direction) {
    HapticFeedback.selectionClick();
    setState(() {
      _value = direction > 0 ? _scale.stepUp(_value) : _scale.stepDown(_value);
    });
  }

  void _changeUnit(TempUnit unit) {
    if (unit == _unit) return;
    final converted = unit == TempUnit.fahrenheit
        ? cToF(_value).roundToDouble()
        : fToC(_value);
    final snapped = stepScaleFor(unit).snap(converted);
    setState(() {
      _unit = unit;
      _value = snapped;
    });
  }

  /// O voto só é enviado (e só pode ser recusado) depois do Ok.
  Future<void> _submit() async {
    final accepted = await widget.controller.submitValue(_value, _unit);
    // O aviso aparece ao lado do "Seu voto" (não cobre o botão Ok).
    if (accepted && mounted) _registered.forward(from: 0);
  }

  String get _valueText =>
      _unit == TempUnit.celsius ? formatC(_value) : _value.toStringAsFixed(0);

  String get _unitText =>
      _unit == TempUnit.celsius ? Strings.unitC : Strings.unitF;

  /// Em °F, mostra também o equivalente em °C (a tela sempre exibe °C).
  String? get _caption => _unit == TempUnit.fahrenheit
      ? '= ${formatC(fToC(_value))} ${Strings.unitC}'
      : null;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);

    // O botão voltar do sistema também leva à busca do sinal Wi-Fi (em vez de fechar o app).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onChangeHub();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: const Key('back-to-search'),
            icon: const Icon(Icons.arrow_back),
            tooltip: Strings.backToSearch,
            onPressed: widget.onChangeHub,
          ),
          title: const BrandTitle(size: 24),
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (controller.hubOffline) ...[
                    Card(
                      color: theme.colorScheme.errorContainer,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(Strings.hubOffline),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _StatusCard(
                    networkLabel: widget.networkLabel,
                    deviceName: widget.deviceName,
                    snapshot: controller.snapshot,
                    registered: _registered,
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: SegmentedButton<TempUnit>(
                      segments: const [
                        ButtonSegment(
                          value: TempUnit.celsius,
                          label: Text(Strings.unitC),
                        ),
                        ButtonSegment(
                          value: TempUnit.fahrenheit,
                          label: Text(Strings.unitF),
                        ),
                      ],
                      selected: {_unit},
                      onSelectionChanged: (selection) =>
                          _changeUnit(selection.first),
                    ),
                  ),
                  const SizedBox(height: 24),
                  // − [ valor ] +  (segurar o botão repete o passo)
                  Row(
                    children: [
                      _HoldRepeatButton(
                        key: const Key('stepper-minus'),
                        icon: Icons.remove,
                        label: Strings.stepDown,
                        onStep: () => _step(-1),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              _valueText,
                              key: const Key('stepper-value'),
                              style: theme.textTheme.displayLarge?.copyWith(
                                fontWeight: FontWeight.w300,
                              ),
                            ),
                            Text(_unitText, style: theme.textTheme.titleMedium),
                            if (_caption != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  _caption!,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                          ],
                        ),
                      ),
                      _HoldRepeatButton(
                        key: const Key('stepper-plus'),
                        icon: Icons.add,
                        label: Strings.stepUp,
                        onStep: () => _step(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('vote-button'),
                      onPressed: controller.canVote ? _submit : null,
                      child: Text(
                        controller.sending ? Strings.sending : Strings.ok,
                      ),
                    ),
                  ),
                  if (controller.message != null) ...[
                    const SizedBox(height: 16),
                    Card(
                      key: const Key('vote-message'),
                      color: controller.messageIsRefusal
                          ? theme.colorScheme.errorContainer
                          : theme.colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(controller.message!),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        bottomNavigationBar: const AppFooter(),
      ),
    );
  }
}

/// Botão redondo que dá um passo ao tocar e continua dando enquanto está pressionado.
class _HoldRepeatButton extends StatefulWidget {
  const _HoldRepeatButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onStep,
  });

  final IconData icon;
  final String label;
  final VoidCallback onStep;

  @override
  State<_HoldRepeatButton> createState() => _HoldRepeatButtonState();
}

class _HoldRepeatButtonState extends State<_HoldRepeatButton> {
  Timer? _timer;

  void _startRepeating() {
    widget.onStep();
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(milliseconds: 110),
      (_) => widget.onStep(),
    );
  }

  void _stopRepeating() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stopRepeating();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Sem "tooltip": ele também usa o toque longo e disputaria com o repetir.
    return Semantics(
      label: widget.label,
      button: true,
      excludeSemantics: true,
      onTap: widget.onStep,
      child: GestureDetector(
        onLongPressStart: (_) => _startRepeating(),
        onLongPressEnd: (_) => _stopRepeating(),
        onLongPressCancel: _stopRepeating,
        child: IconButton.filledTonal(
          iconSize: 32,
          icon: Icon(widget.icon),
          onPressed: widget.onStep,
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.networkLabel,
    required this.deviceName,
    required this.snapshot,
    required this.registered,
  });

  final String networkLabel;
  final String deviceName;
  final HubSnapshot? snapshot;

  /// Anima o aviso "Voto registrado" ao lado do "Seu voto".
  final Animation<double> registered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final snap = snapshot;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: snap == null
            ? const LinearProgressIndicator()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.wifi, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          networkLabel,
                          style: theme.textTheme.labelLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.ac_unit, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          deviceName,
                          style: theme.textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    Strings.setpointLabel,
                    style: theme.textTheme.bodyMedium,
                  ),
                  Text(
                    snap.setpointC == null
                        ? '—'
                        : '${formatC(snap.setpointC!)} ${Strings.unitC}',
                    style: theme.textTheme.displayMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      Chip(label: Text(Strings.acStateLabel(snap.acState))),
                      Chip(label: Text(Strings.voters(snap.voters))),
                    ],
                  ),
                  if (!snap.acOn) ...[
                    const SizedBox(height: 8),
                    const Text(Strings.acOffNote),
                  ],
                  if (snap.yourVoteC != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(Strings.yourVote(formatC(snap.yourVoteC!))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _RegisteredBadge(animation: registered),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// "Voto registrado" que desliza da esquerda para a direita: entra rápido, fica parado
/// 2 s para dar tempo de ler e sai para a direita na mesma velocidade da entrada.
/// Fica recortado na própria área, então fora da animação não aparece nada.
class _RegisteredBadge extends StatelessWidget {
  const _RegisteredBadge({required this.animation});

  final Animation<double> animation;

  static final Animatable<Offset> _slide = TweenSequence<Offset>([
    TweenSequenceItem<Offset>(
      tween: Tween<Offset>(
        begin: const Offset(-1.5, 0),
        end: Offset.zero,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 250,
    ),
    TweenSequenceItem<Offset>(
      tween: ConstantTween<Offset>(Offset.zero),
      weight: 2000,
    ),
    TweenSequenceItem<Offset>(
      tween: Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(1.5, 0),
      ).chain(CurveTween(curve: Curves.easeInCubic)),
      weight: 250,
    ),
  ]);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return ClipRect(
      child: SlideTransition(
        position: animation.drive(_slide),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, size: 18, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                Strings.voteRegistered,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
