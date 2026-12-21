import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/storage.dart';
import 'state/local_tracking_notifier.dart';
import 'state/nsd_discovery.dart';
import 'state/prefs_store.dart';
import 'state/wifi_network_name.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SharedPrefsStore.open();
  runApp(
    DairmocracyApp(
      storage: AppStorage(store),
      discovery: NsdHubDiscovery(),
      notifier: LocalTrackingNotifier(),
      networkNames: WifiNetworkNameProvider(),
    ),
  );
}
