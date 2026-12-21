import 'package:dairmocracy/core/models.dart';
import 'package:dairmocracy/core/temperature.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('conversões batem com as regras do hub', () {
    expect(cToF(30), equals(86.0));
    expect(fToC(72), equals(22.2));
    expect(fToC(58), equals(14.4));
    expect(fToC(57), equals(13.9));
    expect(fToC(86), equals(30.0));
  });

  test('escala em °C vai de 0 a 50, em passos de 0,5', () {
    final scale = stepScaleFor(TempUnit.celsius);
    expect(scale.min, equals(0.0));
    expect(scale.max, equals(50.0));
    expect(scale.step, equals(0.5));
  });

  test('escala em °F é a mesma faixa em °F (32 a 122)', () {
    final scale = stepScaleFor(TempUnit.fahrenheit);
    expect(scale.min, equals(cToF(0)));
    expect(scale.max, equals(cToF(50)));
    expect(scale.step, equals(1.0));
    expect(fToC(scale.min), equals(0.0));
    expect(fToC(scale.max), equals(50.0));
  });

  test(
    'a escala é mais larga que a faixa do hub (para a recusa poder acontecer)',
    () {
      const hub = RangeC(14, 30);
      for (final unit in TempUnit.values) {
        final scale = stepScaleFor(unit);
        final lowC = unit == TempUnit.celsius ? scale.min : fToC(scale.min);
        final highC = unit == TempUnit.celsius ? scale.max : fToC(scale.max);
        expect(lowC < hub.min, isTrue);
        expect(highC > hub.max, isTrue);
      }
    },
  );
}
