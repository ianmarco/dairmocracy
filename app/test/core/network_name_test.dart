import 'package:dairmocracy/core/network_name.dart';
import 'package:dairmocracy/core/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cleanSsid', () {
    test('tira as aspas que o Android pode colocar', () {
      expect(cleanSsid('"MinhaRede"'), equals('MinhaRede'));
      expect(cleanSsid('  "Casa 5G"  '), equals('Casa 5G'));
    });

    test('mantém nomes comuns, inclusive com acento e símbolos', () {
      expect(cleanSsid('Escritório_2'), equals('Escritório_2'));
      expect(cleanSsid('Wi-Fi do João'), equals('Wi-Fi do João'));
    });

    test('valores de "não sei" viram null', () {
      for (final raw in [
        null,
        '',
        '   ',
        '""',
        '<unknown ssid>',
        '"<unknown ssid>"',
        '<none>',
        '0x',
      ]) {
        expect(cleanSsid(raw), isNull, reason: '$raw');
      }
    });
  });

  group('networkLabel', () {
    test('usa o nome do Wi-Fi quando conhecido', () {
      expect(networkLabel('MinhaRede'), equals('MinhaRede'));
    });

    test('usa um texto genérico (nunca outro nome) quando desconhecido', () {
      expect(networkLabel(null), equals(Strings.networkFallback));
      expect(Strings.networkFallback, equals('Rede Wi-Fi'));
    });
  });

  test('FixedNetworkNameProvider registra se a permissão foi pedida', () async {
    final provider = FixedNetworkNameProvider('X');
    expect(await provider.currentName(), equals('X'));
    expect(await provider.currentName(askPermission: true), equals('X'));
    expect(provider.asked, equals([false, true]));
  });
}
