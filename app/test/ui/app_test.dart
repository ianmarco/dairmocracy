import 'package:dairmocracy/app.dart';
import 'package:dairmocracy/core/discovery.dart';
import 'package:dairmocracy/core/hub_endpoint.dart';
import 'package:dairmocracy/core/network_name.dart';
import 'package:dairmocracy/core/storage.dart';
import 'package:dairmocracy/core/strings.dart';
import 'package:dairmocracy/core/tracking_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';

const String wifi = 'MinhaRede';

Widget buildApp({
  List<HubEndpoint> hubs = const [],
  NetworkNameProvider? names,
  TrackingNotifier notifier = const NoopTrackingNotifier(),
}) => DairmocracyApp(
  storage: AppStorage(MemoryStore()),
  discovery: StaticDiscovery(hubs),
  pollInterval:
      null, // sem atualização periódica: o teste não fica esperando timers
  notifier: notifier,
  networkNames: names ?? FixedNetworkNameProvider(wifi),
);

/// Lista os textos visíveis: se um teste falhar, mostra em que tela o app realmente está.
String screenSummary(WidgetTester tester) {
  final texts = tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
      .where((t) => t.isNotEmpty)
      .toList();
  return 'Textos visíveis na tela: $texts';
}

/// Abre o app já na tela de votação: escolhe o ar-condicionado (por nome, se [pick] vier)
/// e toca em Conectar. Usa o cliente simulado do app como dublê de um hub de verdade.
Future<void> enterVoteScreen(
  WidgetTester tester, {
  TrackingNotifier notifier = const NoopTrackingNotifier(),
  List<HubEndpoint>? hubs,
  String? pick,
}) async {
  // Tela alta, para tudo ficar visível (e tocável) no teste.
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  // Recomeça do zero: um segundo app no mesmo teste herdaria o estado do primeiro.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    buildApp(hubs: hubs ?? [HubEndpoint.demo], notifier: notifier),
  );
  await tester.pumpAndSettle();
  if (pick != null) {
    await tester.tap(find.byKey(const Key('hub-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(pick).last);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(const Key('connect-selected')));
  await tester.pumpAndSettle();
  expect(
    find.byKey(const Key('stepper-value')),
    findsOneWidget,
    reason:
        'A tela de votação não apareceu depois de tocar em Conectar. '
        '${screenSummary(tester)}',
  );
}

Future<void> press(WidgetTester tester, String key, {int times = 1}) async {
  for (var i = 0; i < times; i++) {
    await tester.tap(find.byKey(Key(key)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

String valueShown(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('stepper-value'))).data!;

String messageShown(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(const Key('vote-message')),
        matching: find.byType(Text),
      ),
    )
    .data!;

void main() {
  group('tela de conexão', () {
    testWidgets('mostra dAIRmocracy, sem demonstração e sem IP', (
      tester,
    ) async {
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      expect(find.text('dAIRmocracy'), findsOneWidget);
      expect(find.text(Strings.noHubFound), findsOneWidget);
      expect(find.textContaining('demonstra'), findsNothing);
      expect(find.textContaining(RegExp(r'\d+\.\d+\.\d+\.\d+')), findsNothing);
    });

    testWidgets(
      'o Wi-Fi é o título do grupo e o ar-condicionado aparece pelo nome, nunca pelo IP',
      (tester) async {
        await tester.pumpWidget(
          buildApp(
            hubs: const [
              HubEndpoint(
                host: '192.168.1.20',
                port: 8080,
                name: 'ArCondicionado_1',
                id: 'ac-1',
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(Strings.foundHubs), findsOneWidget);
        expect(find.text(wifi), findsOneWidget);
        expect(find.text('ArCondicionado_1'), findsOneWidget);
        expect(find.byKey(const Key('hub-dropdown')), findsOneWidget);
        expect(find.byKey(const Key('connect-selected')), findsOneWidget);
        expect(find.text('192.168.1.20:8080'), findsNothing);
        expect(find.textContaining('192.168'), findsNothing);
        expect(find.text(Strings.networkNameAllow), findsNothing);
      },
    );

    testWidgets(
      'vários ares no mesmo Wi-Fi: o dropdown lista todos pelo nome, em ordem natural, e dá para trocar',
      (tester) async {
        await tester.pumpWidget(
          buildApp(
            hubs: const [
              HubEndpoint(
                host: '10.0.0.5',
                port: 8082,
                name: 'ArCondicionado_10',
                id: 'ac-10',
              ),
              HubEndpoint(
                host: '10.0.0.5',
                port: 8081,
                name: 'ArCondicionado_2',
                id: 'ac-2',
              ),
              HubEndpoint(
                host: '10.0.0.5',
                port: 8080,
                name: 'ArCondicionado_1',
                id: 'ac-1',
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        // O primeiro da lista vem escolhido; os outros só aparecem com o menu aberto.
        expect(find.text('ArCondicionado_1'), findsOneWidget);
        expect(find.text('ArCondicionado_2'), findsNothing);

        await tester.tap(find.byKey(const Key('hub-dropdown')));
        await tester.pumpAndSettle();
        final y1 = tester.getTopLeft(find.text('ArCondicionado_1').last).dy;
        final y2 = tester.getTopLeft(find.text('ArCondicionado_2')).dy;
        final y10 = tester.getTopLeft(find.text('ArCondicionado_10')).dy;
        expect(y1 < y2 && y2 < y10, isTrue, reason: '_1, _2, _10 nessa ordem');

        await tester.tap(find.text('ArCondicionado_2'));
        await tester.pumpAndSettle();
        expect(find.text('ArCondicionado_2'), findsOneWidget); // agora no campo
        expect(find.text('ArCondicionado_10'), findsNothing); // menu fechado
      },
    );

    testWidgets(
      'sem permissão: Wi-Fi genérico e explicação; o ar continua pelo nome',
      (tester) async {
        await tester.pumpWidget(
          buildApp(
            hubs: const [
              HubEndpoint(
                host: '10.0.0.5',
                port: 8080,
                name: 'ArCondicionado_1',
                id: 'ac-1',
              ),
            ],
            names: FixedNetworkNameProvider(null),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(Strings.networkFallback), findsOneWidget);
        expect(find.text('ArCondicionado_1'), findsOneWidget);
        expect(find.text(Strings.networkNameAllow), findsOneWidget);
      },
    );

    testWidgets('pedir a permissão de novo atualiza o nome', (tester) async {
      final names = FixedNetworkNameProvider(null);
      await tester.pumpWidget(
        buildApp(
          hubs: const [HubEndpoint(host: '10.0.0.5', port: 8080, name: 'x')],
          names: names,
        ),
      );
      await tester.pumpAndSettle();
      names.name = 'Casa';
      await tester.tap(find.byKey(const Key('network-name-allow')));
      await tester.pumpAndSettle();
      expect(find.text('Casa'), findsOneWidget);
      expect(names.asked.last, isTrue);
    });

    testWidgets(
      'endereço digitado inválido mostra erro (campo recolhido por padrão)',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();
        await tester.tap(find.text(Strings.manualTitle));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('manual-address')),
          'isso não é endereço',
        );
        await tester.tap(find.byKey(const Key('manual-connect')));
        await tester.pumpAndSettle();
        expect(find.text(Strings.invalidAddress), findsOneWidget);
      },
    );
  });

  group('tela de votação (− valor + Ok)', () {
    testWidgets(
      'mostra o nome do app e o Wi-Fi, o valor no meio e vota só no Ok',
      (tester) async {
        await enterVoteScreen(tester);
        expect(find.text('dAIRmocracy'), findsOneWidget);
        expect(find.text(wifi), findsOneWidget); // cartão de status
        expect(
          find.text('ArCondicionado_1'),
          findsOneWidget,
        ); // qual ar-condicionado
        expect(valueShown(tester), equals('22,0'));

        await press(tester, 'stepper-plus', times: 2);
        expect(valueShown(tester), equals('23,0'));
        expect(find.text('23,0 °C'), findsNothing); // ainda nada foi enviado

        await press(tester, 'vote-button');
        expect(find.text('23,0 °C'), findsOneWidget); // temperatura definida
        expect(find.text(Strings.yourVote('23,0')), findsOneWidget);
        expect(find.byKey(const Key('vote-message')), findsNothing);
      },
    );

    testWidgets('a faixa do hub NÃO é avisada antes do Ok', (tester) async {
      await enterVoteScreen(tester);
      expect(find.textContaining('Faixa aceita'), findsNothing);
      expect(find.textContaining('14'), findsNothing);
    });

    testWidgets('a escala vai de 0 a 50 °C e para nos extremos', (
      tester,
    ) async {
      await enterVoteScreen(tester);
      await press(tester, 'stepper-plus', times: 60);
      expect(valueShown(tester), equals('50,0'));
      await press(tester, 'stepper-minus', times: 110);
      expect(valueShown(tester), equals('0,0'));
    });

    testWidgets(
      'valor quente demais: a recusa bem-humorada vem SÓ depois do Ok',
      (tester) async {
        await enterVoteScreen(tester);
        await press(tester, 'stepper-plus', times: 40);
        expect(valueShown(tester), equals('42,0'));
        expect(
          find.byKey(const Key('vote-message')),
          findsNothing,
        ); // sem aviso antes

        await press(tester, 'vote-button');
        expect(find.byKey(const Key('vote-message')), findsOneWidget);
        expect(messageShown(tester), contains('30'));
        expect(find.text('—'), findsOneWidget); // nada foi definido
      },
    );

    testWidgets('valor frio demais: a recusa também vem só depois do Ok', (
      tester,
    ) async {
      await enterVoteScreen(tester);
      await press(tester, 'stepper-minus', times: 44);
      expect(valueShown(tester), equals('0,0'));
      expect(find.byKey(const Key('vote-message')), findsNothing);

      await press(tester, 'vote-button');
      expect(find.byKey(const Key('vote-message')), findsOneWidget);
      expect(messageShown(tester), contains('14'));
    });

    testWidgets('°F: converte, mostra o equivalente em °C e o voto vale', (
      tester,
    ) async {
      await enterVoteScreen(tester);
      await tester.tap(find.text(Strings.unitF));
      await tester.pumpAndSettle();
      expect(valueShown(tester), equals('72')); // 22 °C ≈ 72 °F
      expect(find.text('= 22,2 °C'), findsOneWidget);

      await press(tester, 'vote-button');
      expect(find.text(Strings.yourVote('22,2')), findsOneWidget);
    });

    testWidgets('segurar o botão + repete o passo', (tester) async {
      await enterVoteScreen(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('stepper-plus'))),
      );
      await tester.pump(
        const Duration(milliseconds: 600),
      ); // toque longo começa
      await tester.pump(
        const Duration(milliseconds: 400),
      ); // alguns passos repetidos
      await gesture.up();
      await tester.pumpAndSettle();
      final shown = double.parse(valueShown(tester).replaceAll(',', '.'));
      expect(shown > 23.0, isTrue, reason: 'valor: $shown');
    });

    testWidgets(
      '"Voto registrado" desliza ao lado do "Seu voto", sem cobrir o botão Ok',
      (tester) async {
        await enterVoteScreen(tester);
        await press(tester, 'stepper-plus', times: 2);

        // Vota sem esperar a animação acabar, para medir a posição em cada instante.
        await tester.tap(find.byKey(const Key('vote-button')));
        await tester.pump(); // o voto é aceito e a animação começa
        expect(
          find.byType(SnackBar),
          findsNothing,
        ); // a barra de baixo não é mais usada

        double messageX() =>
            tester.getTopLeft(find.text(Strings.voteRegistered)).dx;

        await tester.pump(const Duration(milliseconds: 40)); // ainda entrando
        final entering = messageX();

        await tester.pump(
          const Duration(milliseconds: 600),
        ); // parada: dá para ler
        final resting = messageX();
        final restingRect = tester.getRect(find.text(Strings.voteRegistered));
        final yourVote = find.text(Strings.yourVote('23,0'));

        await tester.pump(
          const Duration(milliseconds: 1000),
        ); // continua parada
        final restingLater = messageX();

        await tester.pump(
          const Duration(milliseconds: 780),
        ); // saindo para a direita
        final leaving = messageX();

        expect(entering < resting, isTrue, reason: 'entra vindo da esquerda');
        expect(
          (restingLater - resting).abs() < 0.5,
          isTrue,
          reason: 'fica parada por cerca de 2 s',
        );
        expect(leaving > resting, isTrue, reason: 'sai pela direita');

        // Ao lado do "Seu voto": na mesma linha e à direita dele.
        final dy =
            tester.getCenter(find.text(Strings.voteRegistered)).dy -
            tester.getCenter(yourVote).dy;
        expect(dy.abs() < 12, isTrue, reason: 'mesma linha do "Seu voto"');
        expect(restingRect.left > tester.getRect(yourVote).right, isTrue);

        // E não cobre o botão Ok (como a barra de baixo fazia).
        final okRect = tester.getRect(find.byKey(const Key('vote-button')));
        expect(restingRect.overlaps(okRect), isFalse);

        await tester.pumpAndSettle(); // deixa a animação terminar
      },
    );

    testWidgets('vários ares: escolhe o segundo pelo nome e vota nele', (
      tester,
    ) async {
      await enterVoteScreen(
        tester,
        hubs: [HubEndpoint.demoAt(1), HubEndpoint.demoAt(2)],
        pick: 'ArCondicionado_2',
      );
      expect(
        find.text('ArCondicionado_2'),
        findsOneWidget,
      ); // no cartão de status
      expect(find.text('ArCondicionado_1'), findsNothing);

      await press(tester, 'stepper-plus', times: 2);
      await press(tester, 'vote-button');
      expect(find.text(Strings.yourVote('23,0')), findsOneWidget);
    });

    testWidgets('a seta de voltar leva à busca do sinal Wi-Fi', (tester) async {
      await enterVoteScreen(tester);
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      expect(
        find.byIcon(Icons.swap_horiz),
        findsNothing,
      ); // o botão antigo saiu
      await tester.tap(find.byKey(const Key('back-to-search')));
      await tester.pumpAndSettle();
      expect(find.text(Strings.foundHubs), findsOneWidget);
      expect(find.text('dAIRmocracy'), findsOneWidget);
    });

    testWidgets(
      'o botão voltar do sistema também leva à busca (não fecha o app)',
      (tester) async {
        await enterVoteScreen(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(Strings.foundHubs), findsOneWidget);
      },
    );
  });

  group('rodapé e textos', () {
    testWidgets('o rodapé "Developed by @ianmarco" aparece nas duas telas', (
      tester,
    ) async {
      expect(Strings.footer, equals('Developed by @ianmarco'));
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      expect(find.text(Strings.footer), findsOneWidget);

      await enterVoteScreen(tester);
      expect(find.text(Strings.footer), findsOneWidget);
    });

    testWidgets(
      'a frase do campo de endereço fala em sinal Wi-Fi, não em hub',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();
        expect(
          find.text('Não achou o sinal Wi-Fi? Digite o endereço.'),
          findsOneWidget,
        );
        expect(find.textContaining('Não achou o hub'), findsNothing);
      },
    );
  });

  testWidgets(
    'notificação: sem interruptor na tela, mostra o número a votar e sai ao voltar',
    (tester) async {
      final notifier = FakeNotifier();
      await enterVoteScreen(tester, notifier: notifier);
      expect(find.byKey(const Key('tracking-switch')), findsNothing);
      expect(
        find.byType(SwitchListTile),
        findsNothing,
      ); // ligar/desligar é do celular

      expect(notifier.starts, equals(1));
      expect(notifier.updates, isNotEmpty);
      expect(notifier.updates.last.title, equals('Votar em 22,0 °C'));
      expect(notifier.updates.last.canVote, isTrue);

      await press(tester, 'stepper-plus', times: 2);
      await press(tester, 'vote-button');
      expect(notifier.updates.last.title, equals('Votar em 23,0 °C'));

      await tester.tap(find.byKey(const Key('back-to-search')));
      await tester.pumpAndSettle();
      expect(
        notifier.stops,
        greaterThan(0),
      ); // ao voltar, a notificação é retirada
    },
  );
}
