// Gravação local de verdade (shared_preferences). Fica separado de core/storage.dart
// para o núcleo continuar em Dart puro e testável sem Flutter.
import 'package:shared_preferences/shared_preferences.dart';

import '../core/storage.dart';

class SharedPrefsStore implements LocalStore {
  SharedPrefsStore(this._prefs);
  final SharedPreferences _prefs;

  static Future<SharedPrefsStore> open() async =>
      SharedPrefsStore(await SharedPreferences.getInstance());

  @override
  Future<String?> read(String key) async => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) async {
    await _prefs.setString(key, value);
  }

  @override
  Future<void> delete(String key) async {
    await _prefs.remove(key);
  }

  @override
  Future<void> refresh() => _prefs.reload();
}
