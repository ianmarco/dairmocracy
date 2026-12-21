// Textos do app (português do Brasil). Centralizados para facilitar tradução depois.

class Strings {
  static const String appName = 'dAIRmocracy';
  static const String tagline =
      'Vote na temperatura do ar-condicionado do seu ambiente.';

  // Conexão
  static const String foundHubs = 'Hubs encontrados';
  static const String searchingHubs = 'Procurando hubs na sua rede…';
  static const String noHubFound =
      'Nenhum hub encontrado ainda. Confira se você está no mesmo Wi-Fi do ar-condicionado.';
  static const String lastHub = 'Último hub usado';
  static const String searchAgain = 'Procurar de novo';
  static const String manualTitle =
      'Não achou o sinal Wi-Fi? Digite o endereço.';
  static const String manualHint = 'Endereço do hub (IP:porta)';
  static const String connect = 'Conectar';
  static const String connecting = 'Conectando…';
  static const String discoveryFailed =
      'Não foi possível procurar hubs automaticamente. Verifique a permissão de rede local do app ou digite o endereço abaixo.';
  static const String invalidAddress =
      'Endereço inválido. Confira o endereço mostrado no computador do hub.';
  static const String notAHub =
      'Esse endereço não responde como um hub dAIRmocracy.';
  static const String unsupportedVersion =
      'Esse hub usa uma versão que este app não entende. Atualize o app ou o hub.';
  static const String unreachable =
      'Não consegui falar com o hub. Confira o endereço e o Wi-Fi.';
  static const String forbiddenNetwork =
      'O hub recusou a conexão: este celular não está na rede do ar-condicionado.';

  // Votação
  static const String backToSearch = 'Voltar para a busca do sinal Wi-Fi';
  static const String footer = 'Developed by @ianmarco';
  static const String setpointLabel = 'Temperatura definida';
  static const String yourTemperature = 'Sua temperatura';
  static const String sending = 'Enviando…';
  static const String voteRegistered = 'Voto registrado';
  static const String acOn = 'Ar ligado';
  static const String acOff = 'Ar desligado';
  static const String acOffline = 'Ar sem conexão';
  static const String acOffNote = 'A votação recomeça quando o ar ligar.';
  static const String hubOffline = 'Sem contato com o hub. Tentando de novo…';
  static const String notANumber =
      'Isso não parece uma temperatura. Digite um número, como 22 ou 71,5.';
  static const String voteNotSent =
      'Não consegui enviar o voto. Tente de novo em instantes.';
  static const String genericVoteError =
      'Algo deu errado ao votar. Tente de novo.';

  // Nome da rede Wi-Fi
  static const String networkFallback = 'Rede Wi-Fi';
  static const String chooseAc = 'Ar-condicionado';
  static const String networkNameHint =
      'Para mostrar o nome do Wi-Fi, o Android exige a permissão de localização. '
      'O app não usa a sua localização.';
  static const String networkNameAllow = 'Permitir e mostrar o nome';

  // Votação (seletor − / +)
  static const String ok = 'Ok';
  static const String unitC = '°C';
  static const String unitF = '°F';
  static const String stepDown = 'Diminuir temperatura';
  static const String stepUp = 'Aumentar temperatura';

  // Notificação de acompanhamento (ligar/desligar é decisão das configurações do celular)
  static const String trackChannelName = 'Acompanhamento da temperatura';
  static const String trackChannelDescription =
      'Mostra a temperatura definida pelo grupo e deixa você ajustar e confirmar o seu voto.';
  static const String trackNoVotesYet = 'Sem votos ainda';
  static const String trackHubOffline = 'Sem contato com o hub';
  static const String trackRetrying = 'Tentando de novo…';
  static const String trackConfirmHint =
      'Ajuste com － e ＋ e toque em OK para votar.';
  static const String trackIsYourVote = 'Este já é o seu voto.';
  // Símbolos de largura total: aparecem maiores e aceitam cor nos botões da notificação.
  static const String actionMinus = '－';
  static const String actionPlus = '＋';
  static const String actionConfirm = 'OK';

  static String trackVoteTitle(String celsius) => 'Votar em $celsius °C';
  static String trackSetpointShort(String celsius) => 'Definida: $celsius °C';
  static String trackLast(String celsius) => 'Última temperatura: $celsius °C';

  static String voters(int n) =>
      n == 1 ? '1 pessoa votou' : '$n pessoas votaram';
  static String yourVote(String celsius) => 'Seu voto: $celsius °C';

  static String acStateLabel(String state) => switch (state) {
    'on' => acOn,
    'off' => acOff,
    _ => acOffline,
  };
}
