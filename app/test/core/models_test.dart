import 'package:dairmocracy/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HubSnapshot', () {
    test('lê o JSON do hub, aceitando inteiros e nulos', () {
      final s = HubSnapshot.fromJson({
        'ac_state': 'on',
        'setpoint_c': 22,
        'voters': 2,
        'range_c': {'min': 14.0, 'max': 30.0},
        'your_vote_c': null,
      });
      expect(s.setpointC, equals(22.0));
      expect(s.setpointC, isA<double>());
      expect(s.voters, equals(2));
      expect(s.rangeC.min, equals(14.0));
      expect(s.rangeC.max, equals(30.0));
      expect(s.yourVoteC, isNull);
      expect(s.acOn, isTrue);
    });

    test('ar desligado e sem votos', () {
      final s = HubSnapshot.fromJson({
        'ac_state': 'off',
        'setpoint_c': null,
        'voters': 0,
        'range_c': {'min': 14, 'max': 30},
        'your_vote_c': 22.2,
      });
      expect(s.acOn, isFalse);
      expect(s.setpointC, isNull);
      expect(s.yourVoteC, equals(22.2));
    });
  });

  group('HubInfo', () {
    test('reconhece hub dAIRmocracy e versão suportada', () {
      final i = HubInfo.fromJson({
        'service': 'dairmocracy-hub',
        'api_version': 1,
        'name': 'Sala 3',
      });
      expect(i.isDairmocracyHub, isTrue);
      expect(i.isSupported, isTrue);
      expect(i.name, equals('Sala 3'));
    });

    test('rejeita serviço desconhecido e versão futura', () {
      final outro = HubInfo.fromJson({
        'service': 'outra-coisa',
        'api_version': 1,
        'name': 'x',
      });
      final futuro = HubInfo.fromJson({
        'service': 'dairmocracy-hub',
        'api_version': 2,
        'name': 'x',
      });
      expect(outro.isDairmocracyHub, isFalse);
      expect(futuro.isSupported, isFalse);
    });
  });

  group('HubError.kind', () {
    HubErrorKind kindOf(String code) => HubError(code, 'm').kind;

    test('classifica os códigos do contrato', () {
      expect(kindOf('too_cold'), equals(HubErrorKind.refusedVote));
      expect(kindOf('too_hot'), equals(HubErrorKind.refusedVote));
      expect(kindOf('not_a_number'), equals(HubErrorKind.refusedVote));
      expect(kindOf('ac_unavailable'), equals(HubErrorKind.acUnavailable));
      expect(
        kindOf('forbidden_network'),
        equals(HubErrorKind.forbiddenNetwork),
      );
      expect(kindOf('unreachable'), equals(HubErrorKind.unreachable));
      expect(kindOf('bad_response'), equals(HubErrorKind.badResponse));
      expect(kindOf('bad_request'), equals(HubErrorKind.other));
    });
  });

  group('HubInfo.id', () {
    test('lê o id quando o hub envia e aceita hubs antigos sem id', () {
      final novo = HubInfo.fromJson({
        'service': 'dairmocracy-hub',
        'api_version': 1,
        'name': 'ArCondicionado_1',
        'id': 'arcondicionado-1',
      });
      expect(novo.id, equals('arcondicionado-1'));
      final antigo = HubInfo.fromJson({
        'service': 'dairmocracy-hub',
        'api_version': 1,
        'name': 'x',
      });
      expect(antigo.id, isNull);
    });
  });
}
