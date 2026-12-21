// Leitura REAL do nome do Wi-Fi (plugins gratuitos: network_info_plus + permission_handler).
//
// Android: o sistema só entrega o nome da rede com a permissão de LOCALIZAÇÃO concedida e a
// localização do aparelho ligada (o app não usa a sua localização, só o nome do Wi-Fi).
// iPhone: ler o nome do Wi-Fi exige a capability "Access WiFi Information", que só existe em
// conta de desenvolvedor PAGA da Apple. Como o projeto é gratuito, aqui devolve null no iPhone
// e a tela mostra o texto genérico "Rede Wi-Fi".
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/network_name.dart';

class WifiNetworkNameProvider implements NetworkNameProvider {
  WifiNetworkNameProvider({NetworkInfo? info}) : _info = info ?? NetworkInfo();

  final NetworkInfo _info;

  @override
  Future<String?> currentName({bool askPermission = false}) async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      var status = await Permission.locationWhenInUse.status;
      if (!status.isGranted && askPermission) {
        status = await Permission.locationWhenInUse.request();
      }
      if (!status.isGranted) return null;
      return cleanSsid(await _info.getWifiName());
    } catch (_) {
      return null;
    }
  }
}
