import 'package:dairmocracy/core/natural_order.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> sorted(List<String> names) => [...names]..sort(compareNatural);

void main() {
  test('números dentro do nome contam como números (2 antes de 10)', () {
    expect(
      sorted(['ArCondicionado_10', 'ArCondicionado_2', 'ArCondicionado_1']),
      equals(['ArCondicionado_1', 'ArCondicionado_2', 'ArCondicionado_10']),
    );
  });

  test('ignora maiúsculas e minúsculas', () {
    expect(
      sorted(['sala 10', 'Sala 2', 'SALA 1']),
      equals(['SALA 1', 'Sala 2', 'sala 10']),
    );
  });

  test('nomes sem número ficam em ordem alfabética', () {
    expect(
      sorted(['Quarto', 'Cozinha', 'Sala']),
      equals(['Cozinha', 'Quarto', 'Sala']),
    );
  });

  test('iguais dão 0; é consistente nos dois sentidos', () {
    expect(compareNatural('AC_1', 'AC_1'), equals(0));
    expect(compareNatural('AC_1', 'AC_2') < 0, isTrue);
    expect(compareNatural('AC_2', 'AC_1') > 0, isTrue);
  });

  test(
    'zeros à esquerda e prefixos comuns são desempatados de forma estável',
    () {
      expect(compareNatural('AC_02', 'AC_2') == 0, isFalse);
      expect(compareNatural('AC', 'AC_1') < 0, isTrue);
    },
  );
}
