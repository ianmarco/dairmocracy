// Notificação de acompanhamento DE VERDADE (plugin flutter_local_notifications 23.x).
// Único arquivo que depende do plugin.
//
// A notificação mostra o número "a votar" em destaque e três botões: − , + e OK.
//  • − e + só mudam o número (o "valor a votar" fica gravado no aparelho);
//  • OK é que envia o voto.
// Os botões NÃO abrem o app: o plugin roda [trackingNotificationBackground] num isolate
// separado (inclusive com o app fechado). Como esse isolate não enxerga a memória do app,
// ele lê o hub e o código do eleitor gravados (shared_preferences), fala com o hub por HTTP
// e atualiza a própria notificação. A regra está em core/tracking.dart (testada).
//
// Limite do Android: os botões de uma notificação não têm tamanho configurável (o plugin só
// aceita cor no título). Por isso o destaque vem do número grande no texto expandido e de
// símbolos de largura total ("－", "＋") coloridos nos botões.
import 'dart:ui' show Color, DartPluginRegistrant;

import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/hub_client.dart';
import '../core/storage.dart';
import '../core/strings.dart';
import '../core/tracking.dart';
import '../core/tracking_notifier.dart';
import 'prefs_store.dart';

const int kTrackingNotificationId = 4201;
const String kTrackingChannelId = 'dairmocracy_tracking';
const String kActionMinus = 'minus';
const String kActionPlus = 'plus';
const String kActionConfirm = 'confirm';
const String kIosCategoryId = 'dairmocracy_tracking';

const Color _kAccent = Color(0xFF00796B); // verde-água do app
const Color _kConfirm = Color(0xFF2E7D32); // verde do OK

TrackingAction? _actionFor(String? id) => switch (id) {
  kActionMinus => TrackingAction.minus,
  kActionPlus => TrackingAction.plus,
  kActionConfirm => TrackingAction.confirm,
  _ => null,
};

InitializationSettings _initSettings() => InitializationSettings(
  android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
  iOS: DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
    notificationCategories: <DarwinNotificationCategory>[
      DarwinNotificationCategory(
        kIosCategoryId,
        actions: <DarwinNotificationAction>[
          DarwinNotificationAction.plain(kActionMinus, Strings.actionMinus),
          DarwinNotificationAction.plain(kActionPlus, Strings.actionPlus),
          DarwinNotificationAction.plain(kActionConfirm, Strings.actionConfirm),
        ],
      ),
    ],
  ),
);

NotificationDetails _details(TrackingInfo info) {
  final bigHtml = info.bigHtml;
  return NotificationDetails(
    android: AndroidNotificationDetails(
      kTrackingChannelId,
      Strings.trackChannelName,
      channelDescription: Strings.trackChannelDescription,
      importance: Importance.low,
      priority: Priority.low,
      category: AndroidNotificationCategory.status,
      // Aparece inclusive na tela de bloqueio (se o aparelho permitir notificações lá).
      visibility: NotificationVisibility.public,
      color: _kAccent,
      ongoing: false, // removível: a pessoa pode arrastar para fora
      autoCancel: false, // tocar no corpo abre o app sem apagar a notificação
      onlyAlertOnce: true,
      subText: info.deviceName, // qual ar-condicionado, no cabeçalho
      showWhen: true,
      when: info.updatedAt.millisecondsSinceEpoch,
      // Texto expandido com o número a votar bem grande.
      styleInformation: bigHtml == null
          ? null
          : BigTextStyleInformation(
              bigHtml,
              htmlFormatBigText: true,
              contentTitle: info.title,
            ),
      // − / + / OK só quando dá para votar (ar ligado e hub respondendo).
      actions: info.canVote
          ? const <AndroidNotificationAction>[
              AndroidNotificationAction(
                kActionMinus,
                Strings.actionMinus,
                titleColor: _kAccent,
                showsUserInterface: false,
                cancelNotification: false,
              ),
              AndroidNotificationAction(
                kActionPlus,
                Strings.actionPlus,
                titleColor: _kAccent,
                showsUserInterface: false,
                cancelNotification: false,
              ),
              AndroidNotificationAction(
                kActionConfirm,
                Strings.actionConfirm,
                titleColor: _kConfirm,
                showsUserInterface: false,
                cancelNotification: false,
              ),
            ]
          : null,
    ),
    iOS: const DarwinNotificationDetails(
      categoryIdentifier: kIosCategoryId,
      presentSound: false,
      presentBadge: false,
    ),
  );
}

Future<void> _show(FlutterLocalNotificationsPlugin plugin, TrackingInfo info) {
  return plugin.show(
    id: kTrackingNotificationId,
    title: info.title,
    body: info.body,
    notificationDetails: _details(info),
  );
}

/// Chamada pelo plugin quando a pessoa toca em −, + ou OK (num isolate separado).
@pragma('vm:entry-point')
Future<void> trackingNotificationBackground(
  NotificationResponse response,
) async {
  final action = _actionFor(response.actionId);
  if (action == null) return;

  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  HubClient? client;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final storage = AppStorage(SharedPrefsStore(prefs));
    final hub = await storage.lastHub();
    if (hub == null || hub.isDemo) return;
    final voterId = await storage.voterId();

    client = HttpHubClient(hub);
    final info = await applyTrackingAction(
      client: client,
      storage: storage,
      voterId: voterId,
      action: action,
      deviceName: hub.name,
    );
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(settings: _initSettings());
    await _show(plugin, info);
  } catch (_) {
    // Sem como avisar daqui: a notificação continua como estava.
  } finally {
    client?.close();
  }
}

class LocalTrackingNotifier implements TrackingNotifier {
  LocalTrackingNotifier({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  @override
  Future<bool> start() async {
    try {
      if (!_initialized) {
        await _plugin.initialize(
          settings: _initSettings(),
          onDidReceiveBackgroundNotificationResponse:
              trackingNotificationBackground,
        );
        _initialized = true;
      }
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        final granted = await android.requestNotificationsPermission();
        if (granted == false) return false;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        final granted = await ios.requestPermissions(
          alert: true,
          badge: false,
          sound: false,
        );
        if (granted == false) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> update(TrackingInfo info) async {
    try {
      await _show(_plugin, info);
    } catch (_) {
      // Falha ao notificar não pode derrubar o app.
    }
  }

  @override
  Future<bool> wasDismissed() async {
    try {
      final active = await _plugin.getActiveNotifications();
      return !active.any((n) => n.id == kTrackingNotificationId);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _plugin.cancel(id: kTrackingNotificationId);
    } catch (_) {
      // já removida
    }
  }
}
