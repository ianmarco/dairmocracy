// Matemática do seletor − / + : passos, limites e arredondamento. Dart puro.

/// Valores entre [min] e [max], de [step] em [step].
class StepScale {
  const StepScale({required this.min, required this.max, required this.step});

  final double min;
  final double max;
  final double step;

  double clamp(double value) => value < min ? min : (value > max ? max : value);

  /// Valor mais próximo que cai num passo válido, sempre dentro da escala.
  double snap(double value) {
    final steps = ((clamp(value) - min) / step).round();
    return clamp(_clean(min + steps * step));
  }

  double stepUp(double value) => snap(snap(value) + step);

  double stepDown(double value) => snap(snap(value) - step);

  static double _clean(double v) => (v * 1000).roundToDouble() / 1000;
}
