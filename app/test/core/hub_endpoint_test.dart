import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HubEndpoint.tryParse', () {
    test('aceita os formatos que a pessoa costuma digitar', () {
      expect(HubEndpoint.tryParse('192.168.1.20')!.port, equals(8080));
      expect(HubEndpoint.tryParse('192.168.1.20:9000')!.port, equals(9000));
      expect(
        HubEndpoint.tryParse('http://192.168.1.20:8080')!.host,
        equals('192.168.1.20'),
      );
      expect(
        HubEndpoint.tryParse('  10.0.0.5:8080/ ')!.address,
        equals('10.0.0.5:8080'),
      );
      expect(
        HubEndpoint.tryParse('sala-3.local:8080')!.host,
        equals('sala-3.local'),
      );
    });

    test('porta 80 digitada explicitamente é respeitada (não vira 8080)', () {
      expect(HubEndpoint.tryParse('http://192.168.1.20:80')!.port, equals(80));
    });

    test('recusa o que não é endereço', () {
      for (final bad in [
        '',
        '   ',
        'https://x.com',
        'a b',
        '1.2.3.4:0',
        ':8080',
        '1.2.3.4:70000',
        'http://',
        '1.2.3.4:abc',
      ]) {
        expect(HubEndpoint.tryParse(bad), isNull);
      }
    });

    test('usa o endereço como nome quando nenhum é dado', () {
      expect(HubEndpoint.tryParse('10.0.0.5')!.name, equals('10.0.0.5'));
      expect(
        HubEndpoint.tryParse('10.0.0.5', name: 'Sala 3')!.name,
        equals('Sala 3'),
      );
    });
  });

  group('HubEndpoint', () {
    test('monta a base da API', () {
      const e = HubEndpoint(host: '192.168.1.20', port: 8080, name: 'x');
      expect(e.apiBase.toString(), equals('http://192.168.1.20:8080/api/v1'));
    });

    test('igualdade ignora o nome', () {
      const a = HubEndpoint(host: '10.0.0.5', port: 8080, name: 'A');
      const b = HubEndpoint(host: '10.0.0.5', port: 8080, name: 'B');
      expect(a == b, isTrue);
      expect(a.hashCode, equals(b.hashCode));
      expect(a.withName('C').name, equals('C'));
    });

    test('ida e volta em JSON', () {
      const e = HubEndpoint(host: '10.0.0.5', port: 8080, name: 'Sala 3');
      final back = HubEndpoint.fromJson(e.toJson());
      expect(back, equals(e));
      expect(back.name, equals('Sala 3'));
    });

    test('hub de demonstração é identificado', () {
      expect(HubEndpoint.demo.isDemo, isTrue);
      expect(
        HubEndpoint.tryParse('demo')!.isDemo,
        isFalse,
      ); // porta 8080: é um host comum
    });
  });

  group('id do aparelho', () {
    const a = HubEndpoint(
      host: '10.0.0.5',
      port: 8080,
      name: 'ArCondicionado_1',
      id: 'ac-1',
    );

    test(
      'ida e volta em JSON com id; dados antigos (sem id) continuam lendo',
      () {
        final back = HubEndpoint.fromJson(a.toJson());
        expect(back.id, equals('ac-1'));
        expect(back, equals(a));
        final old = HubEndpoint.fromJson({
          'host': '10.0.0.5',
          'port': 8080,
          'name': 'x',
        });
        expect(old.id, isNull);
        expect(a.toJson().containsKey('id'), isTrue);
        expect(old.toJson().containsKey('id'), isFalse);
      },
    );

    test(
      'withName mantém o id; withIdentity troca nome e id vindos do /info',
      () {
        expect(a.withName('Outro').id, equals('ac-1'));
        final named = const HubEndpoint(
          host: '10.0.0.5',
          port: 8080,
          name: '10.0.0.5',
        ).withIdentity(name: 'ArCondicionado_2', id: 'ac-2');
        expect(named.name, equals('ArCondicionado_2'));
        expect(named.id, equals('ac-2'));
        expect(
          const HubEndpoint(
            host: 'h',
            port: 1,
            name: 'x',
            id: 'keep',
          ).withIdentity(name: 'y').id,
          equals('keep'),
        );
      },
    );

    test(
      'igualdade considera o id: dois ares no mesmo endereço são diferentes',
      () {
        const b = HubEndpoint(
          host: '10.0.0.5',
          port: 8080,
          name: 'x',
          id: 'ac-2',
        );
        expect(a == b, isFalse);
        expect(
          a ==
              const HubEndpoint(
                host: '10.0.0.5',
                port: 8080,
                name: 'outro nome',
                id: 'ac-1',
              ),
          isTrue,
        );
      },
    );

    test(
      'sameDeviceAs: pelo id (mesmo com IP novo); sem id, pelo endereço',
      () {
        const moved = HubEndpoint(
          host: '10.0.0.77',
          port: 8080,
          name: 'ArCondicionado_1',
          id: 'ac-1',
        );
        expect(a.sameDeviceAs(moved), isTrue);
        const other = HubEndpoint(
          host: '10.0.0.5',
          port: 8080,
          name: 'x',
          id: 'ac-9',
        );
        expect(a.sameDeviceAs(other), isFalse);
        const noId1 = HubEndpoint(host: '10.0.0.5', port: 8080, name: 'a');
        const noId2 = HubEndpoint(host: '10.0.0.5', port: 8080, name: 'b');
        const noId3 = HubEndpoint(host: '10.0.0.6', port: 8080, name: 'a');
        expect(noId1.sameDeviceAs(noId2), isTrue);
        expect(noId1.sameDeviceAs(noId3), isFalse);
        expect(
          a.sameDeviceAs(noId1),
          isTrue,
        ); // um lado sem id: cai no endereço
      },
    );

    test('ares de demonstração têm nomes simulados ArCondicionado_N', () {
      expect(HubEndpoint.demo.name, equals('ArCondicionado_1'));
      expect(HubEndpoint.demoAt(2).name, equals('ArCondicionado_2'));
      expect(HubEndpoint.demoAt(2).id, equals('demo-2'));
      expect(HubEndpoint.demoAt(2).isDemo, isTrue);
      expect(HubEndpoint.demoAt(1) == HubEndpoint.demoAt(2), isFalse);
    });
  });
}
