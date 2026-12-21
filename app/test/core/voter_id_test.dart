import 'dart:math';

import 'package:dairmocracy/core/voter_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tem formato de UUID v4', () {
    final id = generateVoterId();
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(id),
      isTrue,
    );
  });

  test('é aceito pela regra de voter_id do hub (8-64 chars A-Za-z0-9_-)', () {
    for (var i = 0; i < 50; i++) {
      expect(
        RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(generateVoterId()),
        isTrue,
      );
    }
  });

  test('ids diferentes a cada geração', () {
    final ids = {for (var i = 0; i < 100; i++) generateVoterId()};
    expect(ids.length, equals(100));
  });

  test('com a mesma semente gera o mesmo id (útil em testes)', () {
    expect(
      generateVoterId(random: Random(1)),
      equals(generateVoterId(random: Random(1))),
    );
  });
}
