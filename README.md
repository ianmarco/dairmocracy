## Visão geral:
**dAIRmocracy**: uma rede de votação para definir a temperatura de um ar-condicionado conectado. Só vota quem está no mesmo Wi-Fi do aparelho. Sem login. Resultado = média dos votos, com filtro de outliers.

**Origem**: uma ideia que surgiu do cotidiano somado ao uso de criatividade nos pequenos detalhes da vida com a seguinte situação: Eu (Ian) estava em um calor insuportável em um transporte público quando pensei: - "Por quê apenas o motorista do transporte pode decidir a temperatura do ar condicionado, visto que a população paga pela viagem?". A princípio tratei como uma revolta bem humorada, mas percebi que essa mesma questão deve ser feita em diversos ambientes, como o escritório em que você trabalha ou aquela clássica briga de irmãos. O diferencial, além da ideia, foi aproveitar a limitação do sinal de wi-fi como um definidor do espaço, uma aplicação dos conceitos de engenharia de software e interação humano-computador, que seguiu o fluxo das condições do problema, dado que, se você está dentro do campo do sinal de wi-fi, você provavelmente estará dentro do campo deste maravilhoso aparelho chamado ar condicionado.

**Feitura**: códigos escritos por IA; regras de negócio, concepções e aplicações de plataformas e praticidades, todas feitas por mim. Ps.: Escondi boa parte da documentação para facilitar a leitura.

**Somente Android e iOS** (Flutter). Funciona com aparelho de ar condicionado simulado, sem aparelho real, que pode ser inserido depois a depender de testes de compatibilidade de marcas e modelos.


## Ambiente de desenvolvimento do usuário:
- **Sistema:** Windows (versão 10.0.26200). **PC sem Wi-Fi** (só cabo de rede); o celular usa o Wi-Fi do mesmo roteador. Vai funcionar normalmente caso seu PC esteja conectado no Wi-Fi (sem cabo).
- **Instalado pelo usuário, por conta própria, durante o projeto:**
  - **pip** (instalador de pacotes do Python), para testar o hub no CMD — só é preciso para a dependência **opcional** `zeroconf`; o hub em si usa apenas a biblioteca padrão.
  - **Flutter SDK.**
  - **Android Studio**, para o Flutter obter o Android SDK e aceitar as licenças. Não tive certeza de que era necessário (acho que as versões recentes já trazem a licença). Nota do assistente: não verificado; o que é certo é que compilar para Android exige o **Android SDK**, e o Android Studio é a forma usual de instalá-lo, porém, o assistente pode estar desatualizado. O `flutter doctor` é quem diz se algo falta.
- **Celular de teste disponível:** Samsung Galaxy J5 Prime (SM-G570). De fábrica usa **Android 6.0.1 (API 23)**; Crie compatibilidade com o seu teste.
- **Android SDK Platform 37** passou a ser necessário (compileSdk 37 do plugin de notificações)
- **Linguagem do hub:** Python 3 (executado no CMD); testado pelo assistente no 3.12.


## Requisitos:
| ID | Requisito | Status |
|---|---|---|
| REQ-01 | Permissão de voto = estar na mesma rede do ar (sem login) | feito no hub (checagem de IP) |
| REQ-02 | Votar em °C ou °F | feito (hub e app) |
| REQ-03 | °F convertido para °C na entrada; display só em °C | feito |
| REQ-04 | Voto fora de 14–30 °C rejeitado; pessoa vota de novo | feito |
| REQ-05 | A partir de 3 votos, remover outlier | feito |
| REQ-06 | Resultado = média dos votos restantes | feito |
| REQ-07 | Enviar o resultado ao ar-condicionado | feito via adaptador (real = futuro) |
| REQ-08 | App nativo Android e iOS (sem PC/navegador) | **rodou no celular real** (Samsung SM-G570M, Android) — usuário: "funcionou"; iOS não testado |
| REQ-09 | Votação contínua enquanto o ar estiver ligado; zera se ele desligar/perder conexão | feito |
| REQ-10 | Voto recusado mostra mensagem bem-humorada, **só depois do Ok** | feito (a escala 0–50 °C deixa votar valores absurdos; o hub recusa e a mensagem aparece) |
| REQ-11 | Funcionar sem ar real (modelo genérico/simulado) | feito |
| REQ-12 | O nome "dAIRmocracy" aparece nas principais telas (conexão e votação) | feito (widget `BrandTitle`) |
| REQ-13 | Achar o hub automaticamente na rede, com alternativa de digitar o endereço | feito (descoberta nativa + IP manual) |
| REQ-14 | Modo demonstração sem hub | **oculto da interface**; o código permanece como dublê de testes |
| REQ-15 | O IP não aparece na tela. O **Wi-Fi** (pelo nome) é o título do grupo "Hubs encontrados" e cada **ar-condicionado** aparece pelo **nome** (ex.: ArCondicionado_Sala; ArCondicionado_Quarto) | Wi-Fi: validado no celular; nome do ar no dropdown: escrito; iPhone: Wi-Fi genérico "Rede Wi-Fi" |
| REQ-21 | **Mais de um ar-condicionado no mesmo Wi-Fi**: dropdown pelo nome do ar na tela inicial, com **Conectar**; cada aparelho tem um **id** estável; o último ar usado vem pré-selecionado (mesmo se o IP mudar); simulado com `--acs N` (ArCondicionado_1..N) | escrito; hub testado com 2 ares reais; tela não compilada aqui |
| REQ-16 | Votar com botões **−** e **+** e o valor no meio, confirmado por um **Ok**, em °C ou °F | escrito; |
| REQ-17 | **Notificação removível** com o **número a votar** em destaque, botões **－ ＋ OK** (− e + mudam o número; OK confirma), visível na tela de bloqueio; **sem interruptor no app** | escrita (Android); depende da compilação/1ª execução |
| REQ-18 | Rodapé pequeno "Developed by @ianmarco" nas telas | feito (`AppFooter`) |
| REQ-19 | Na tela de votação, uma **seta para a esquerda** (e o botão voltar do sistema) leva à tela de procurar o sinal Wi-Fi | feito |
| REQ-20 | Confirmação do voto: o aviso **"Voto registrado"** aparece **ao lado do "Seu voto"**, deslizando da esquerda para a direita (entra rápido, fica parado 2 s, sai pela direita), **sem cobrir o botão Ok** | escrito; testado por posição em 4 instantes (widget test, não rodado aqui) |


## Mapa de arquivos (Arquitetura):
```
dairmocracy/
├── shared/scenarios.json          13 cenários de regra, usados pelos testes do hub E do app
├── hub/                           HUB (Python)
│   ├── requirements-optional.txt  zeroconf (anúncio na rede)
│   ├── dairmocracy/               core.py messages.py adapter.py session.py hub.py discovery.py __main__.py
│   └── tests/                     test_core / messages / session / hub / discovery / scenarios
└── app/                           APP (Flutter)
    ├── pubspec.yaml               dependências: material_ui, nsd, shared_preferences, flutter_local_notifications, network_info_plus, permission_handler
    ├── lib/
    │   ├── main.dart  app.dart
    │   ├── core/                  models hub_endpoint hub_client demo_client discovery storage voter_id strings format client_factory
    │   │                          temperature stepper_math natural_order tracking tracking_notifier network_name
    │   ├── state/                 connection_controller vote_controller tracking_controller
    │   │                          nsd_discovery prefs_store local_tracking_notifier wifi_network_name
    │   └── ui/                    brand_title app_footer connection_screen vote_screen
    └── test/                      core/ state/ support/ ui/(testes de widget)
```

## RUN — Como rodar:

### Pré-requisitos
- **Python 3.9+** (testado no 3.12)
- **Flutter ≥ 3.47**
- **Android SDK** (ex.: via Android Studio) e um celular **Android 7.0+ (API 24)** conectado por cabo USB com *Depuração USB* ativada. *(iOS exige macOS e Xcode.)*

### Configuração inicial (feita apenas uma vez)
1. **Hub (opcional, para descoberta automática na rede):**
   Dentro de `hub/`, instale a dependência opcional:
   ```bash
   pip install -r requirements-optional.txt
   ```
2. **App (gerar pastas nativas e permissões):**
   Dentro de `app/`, execute:
   ```bash
   flutter create . --project-name dairmocracy --org com.SEUDOMINIO --platforms android,ios
   python tools/apply_platform_config.py
   ```
   *(Substitua `SEUDOMINIO`. O script configura permissões de rede/HTTP local, nome do app e notificações.)*
3. **Configurar o inicializador (`Dairmocracy.bat`):**                                                                  -- IMPORTANTE!!! --
   - Rode `flutter devices` na pasta `app/` e copie o **ID** do seu celular Android.
   - Abra o arquivo `Dairmocracy.bat` em um editor de texto e preencha:
     - `BASE_DIR` → caminho completo da pasta `dairmocracy` no seu computador.
     - `ANDROID_ID` → ID do seu celular.

### Execução no dia a dia (usando o `.bat`)
Com o celular conectado via USB e **no mesmo Wi-Fi do PC** (evite redes de convidados), dê um duplo clique em **`Dairmocracy.bat`** e escolha a opção desejada:

- **`[1]` Iniciar Hub** — sobe o servidor simulado (`python -m dairmocracy --dev`).
- **`[2]` Rodar App no Android** — executa `pub get`, `analyze`, `test` e abre o app no celular.
- **`[3]` Rodar App no iOS** — exibe aviso (requer macOS/Xcode).
- **`[4]` Iniciar Hub + Android (juntos)** — abre os dois terminais automaticamente.
- **`[5]` Encerrar todas as tarefas** — fecha com segurança os processos do Hub e do App.
- **`[0]` Sair** — fecha o menu.

> **Dica:** Na primeira execução do Hub, permita o acesso em **Redes privadas** no Firewall do Windows. Para sair manualmente, use `Ctrl+C` no terminal do Hub e `q` no terminal do Flutter.

### Dicas rápidas e solução de problemas
- **Hub não aparece sozinho no app:** digite manualmente no app o IP do PC (`ipconfig` → *Endereço IPv4*) seguido de `:8080`. Se usar VPN/WSL ou cabo de rede, confira se ambos estão na mesma faixa de IP e, se preciso, inicie o hub com `--advertise-ip <IP>`.
- **Permissões no Android:** na 1ª abertura, o app pede **Localização** (exigência do Android para ler o nome do Wi-Fi; a localização em si não é usada) e **Notificações** (Android 13+).
- **Simular vários ares-condicionados:** rode `python -m dairmocracy --acs 2 --dev` na pasta `hub/` (ou `--name "Sala"` para personalizar o nome).
- **Celular não aparece em `flutter devices`:** verifique cabo de dados, modo *Transferência de arquivos*, drivers USB do fabricante e autorize a depuração na tela do aparelho.
- **Testar no emulador:** a descoberta automática não funciona no emulador; digite `10.0.2.2:8080` manualmente para conectar ao Hub.
- **Diagnóstico de rede:** abra `http://IP_DO_PC:8080/api/v1/info` no navegador do celular. Se retornar um JSON com `"service": "dairmocracy-hub"`, a conexão e o firewall estão funcionando.
- **Gerar APK:** na pasta `app/`, execute `flutter build apk` (arquivo gerado em `build\app\outputs\flutter-apk\app-release.apk`).


## Glossário:
- **Hub**: programa pequeno que roda num computador ligado ao mesmo Wi-Fi do ar-condicionado. Recebe os votos dos celulares, confere se quem votou está na rede, calcula a média e manda o resultado ao ar. O app só mostra telas e envia votos.
- **Setpoint**: a temperatura-alvo final enviada ao ar-condicionado.
- **Outlier**: voto muito distante dos demais, descartado do cálculo sem ser exibido. Isso impossibilita o uso mal intencionado considerando a opinião da maioria como uma "verdade". Um voto fora da curva poderia influenciar na média com força desporporcional.
- **Adaptador**: peça que "traduz" o comando do sistema para um modelo específico de ar. Parte a ser trabalhada com um aparelho real.
- **mDNS/Bonjour**: forma de dispositivos se anunciarem na rede local ("estou aqui, neste endereço") sem ninguém digitar IP.
- **Modo demonstração**: o app simula um hub dentro dele mesmo, sem rede. *Oculto da interface; usado nos testes.*


Este é meu primeiro projeto publicado, tenha paciência com os possíveis erros e espero melhorar futuramente.
Acabei de concluir o terceiro semestre (de seis) no curso de ADS na FATEC Z/L e tento implementar algumas das coisas que aprendo lá com o que eu enxergo como o futuro da área tech. Quero voltar daqui anos e ver o quanto evoluí. Obrigado pela atenção.

@ianmarco
20.12.2026
