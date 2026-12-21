import 'package:dairmocracy/core/stepper_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const c = StepScale(min: 0, max: 50, step: 0.5);

  test('snap vai para o passo mais próximo e respeita a escala', () {
    expect(c.snap(22.26), equals(22.5));
    expect(c.snap(22.24), equals(22.0));
    expect(c.snap(-5), equals(0.0));
    expect(c.snap(99), equals(50.0));
  });

  test('stepUp / stepDown andam um passo e param nos extremos', () {
    expect(c.stepUp(22), equals(22.5));
    expect(c.stepDown(22), equals(21.5));
    expect(c.stepUp(50), equals(50.0));
    expect(c.stepDown(0), equals(0.0));
  });

  test('sem acumular erro de ponto flutuante', () {
    var v = 0.0;
    for (var i = 0; i < 100; i++) {
      v = c.stepUp(v);
    }
    expect(v, equals(50.0));
    for (var i = 0; i < 100; i++) {
      v = c.stepDown(v);
    }
    expect(v, equals(0.0));
  });

  test('escala em °F usa passo inteiro', () {
    const f = StepScale(min: 32, max: 122, step: 1);
    expect(f.snap(71.6), equals(72.0));
    expect(f.stepUp(122), equals(122.0));
    expect(f.stepDown(32), equals(32.0));
    expect(f.stepUp(72), equals(73.0));
  });

  test('clamp', () {
    expect(c.clamp(-1), equals(0.0));
    expect(c.clamp(60), equals(50.0));
    expect(c.clamp(10), equals(10.0));
  });
}
