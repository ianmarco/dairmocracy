"""Testa o script com modelos realistas dos arquivos que o `flutter create` gera."""
import plistlib
import re
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

import apply_platform_config as cfg

ANDROID_TEMPLATE = """<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="dairmocracy"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        <meta-data android:name="flutterEmbedding" android:value="2" />
    </application>
    <queries>
        <intent>
            <action android:name="android.intent.action.PROCESS_TEXT"/>
            <data android:mimeType="text/plain"/>
        </intent>
    </queries>
</manifest>
"""

IOS_TEMPLATE = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>CFBundleDevelopmentRegion</key>
\t<string>$(DEVELOPMENT_LANGUAGE)</string>
\t<key>CFBundleDisplayName</key>
\t<string>Dairmocracy</string>
\t<key>CFBundleName</key>
\t<string>dairmocracy</string>
\t<key>UILaunchStoryboardName</key>
\t<string>LaunchScreen</string>
</dict>
</plist>
"""

GRADLE_TEMPLATE = 'plugins {\n    id("com.android.application")\n    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.\n    id("dev.flutter.flutter-gradle-plugin")\n}\n\nandroid {\n    namespace = "com.example.dairmocracy"\n    compileSdk = flutter.compileSdkVersion\n    ndkVersion = flutter.ndkVersion\n\n    compileOptions {\n        sourceCompatibility = JavaVersion.VERSION_17\n        targetCompatibility = JavaVersion.VERSION_17\n    }\n\n    defaultConfig {\n        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).\n        applicationId = "com.example.dairmocracy"\n        // You can update the following values to match your application needs.\n        // For more information, see: https://flutter.dev/to/review-gradle-config.\n        minSdk = flutter.minSdkVersion\n        targetSdk = flutter.targetSdkVersion\n        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION\n        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)\n        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`\n        // flag during build.\n        versionCode = flutter.versionCode\n        versionName = flutter.versionName\n    }\n\n    buildTypes {\n        release {\n            // TODO: Add your own signing config for the release build.\n            // Signing with the debug keys for now, so `flutter run --release` works.\n            signingConfig = signingConfigs.getByName("debug")\n        }\n    }\n}\n\nkotlin {\n    compilerOptions {\n        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17\n    }\n}\n\nflutter {\n    source = "../.."\n}\n'

NS = "{http://schemas.android.com/apk/res/android}"


def make_project(root: Path, *, android=ANDROID_TEMPLATE, ios=IOS_TEMPLATE, gradle=GRADLE_TEMPLATE):
    (root / "android/app/src/main").mkdir(parents=True)
    (root / "ios/Runner").mkdir(parents=True)
    (root / "lib").mkdir()
    (root / "test").mkdir()
    (root / "android/app/src/main/AndroidManifest.xml").write_text(android, encoding="utf-8")
    (root / "android/app/build.gradle.kts").write_text(gradle, encoding="utf-8")
    (root / "ios/Runner/Info.plist").write_text(ios, encoding="utf-8")
    return root


class AndroidTests(unittest.TestCase):
    def test_aplica_permissoes_nome_e_http_local(self):
        new, changes = cfg.patch_android_manifest(ANDROID_TEMPLATE)
        root = ET.fromstring(new)  # continua XML válido
        perms = {e.get(NS + "name") for e in root.findall("uses-permission")}
        self.assertEqual(perms, set(cfg.ANDROID_PERMISSIONS))
        app = root.find("application")
        self.assertEqual(app.get(NS + "label"), "dAIRmocracy")
        self.assertEqual(app.get(NS + "usesCleartextTraffic"), "true")
        self.assertEqual(app.get(NS + "icon"), "@mipmap/ic_launcher")  # nada foi perdido
        self.assertTrue(changes)

    def test_idempotente(self):
        once, _ = cfg.patch_android_manifest(ANDROID_TEMPLATE)
        twice, changes = cfg.patch_android_manifest(once)
        self.assertEqual(once, twice)
        self.assertEqual(changes, [])
        self.assertEqual(once.count("CHANGE_WIFI_MULTICAST_STATE"), 1)

    def test_nao_duplica_permissao_que_ja_existe(self):
        base = ANDROID_TEMPLATE.replace(
            "    <application",
            '    <uses-permission android:name="android.permission.INTERNET" />\n    <application', 1)
        new, _ = cfg.patch_android_manifest(base)
        self.assertEqual(new.count("android.permission.INTERNET"), 1)

    def test_sem_application_da_erro_claro(self):
        with self.assertRaises(ValueError):
            cfg.patch_android_manifest("<manifest></manifest>")


class GradleTests(unittest.TestCase):
    def test_modelo_real_do_flutter(self):
        new, changes = cfg.patch_android_gradle(GRADLE_TEMPLATE)
        self.assertIn("compileSdk = maxOf(flutter.compileSdkVersion, 37)", new)
        # desugaring dentro do compileOptions, antes das linhas que já existiam
        co = new.index("compileOptions {")
        self.assertLess(co, new.index("isCoreLibraryDesugaringEnabled = true"))
        self.assertLess(new.index("isCoreLibraryDesugaringEnabled = true"), new.index("sourceCompatibility"))
        self.assertIn('coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")', new)
        self.assertEqual(new.count("dependencies {"), 1)
        # o resto do arquivo continua intacto
        for keep in ('ndkVersion = flutter.ndkVersion', 'minSdk = flutter.minSdkVersion', 'source = "../.."', "jvmTarget"):
            self.assertIn(keep, new)
        self.assertEqual(len(changes), 3)

    def test_idempotente(self):
        once, _ = cfg.patch_android_gradle(GRADLE_TEMPLATE)
        twice, changes = cfg.patch_android_gradle(once)
        self.assertEqual(once, twice)
        self.assertEqual(changes, [])
        self.assertEqual(once.count("isCoreLibraryDesugaringEnabled"), 1)
        self.assertEqual(once.count("coreLibraryDesugaring("), 1)

    def test_compilesdk_numerico_baixo_sobe_para_37(self):
        base = GRADLE_TEMPLATE.replace("compileSdk = flutter.compileSdkVersion", "compileSdk = 34")
        self.assertIn("compileSdk = 37", cfg.patch_android_gradle(base)[0])

    def test_compilesdk_numerico_maior_e_mantido(self):
        base = GRADLE_TEMPLATE.replace("compileSdk = flutter.compileSdkVersion", "compileSdk = 38")
        new, _ = cfg.patch_android_gradle(base)
        self.assertIn("compileSdk = 38", new)
        self.assertNotIn("maxOf", new)

    def test_ja_existe_bloco_dependencies(self):
        base = GRADLE_TEMPLATE + '\ndependencies {\n    implementation("androidx.core:core:1.0.0")\n}\n'
        new, _ = cfg.patch_android_gradle(base)
        self.assertEqual(new.count("dependencies {"), 1)
        self.assertIn('implementation("androidx.core:core:1.0.0")', new)
        self.assertIn("coreLibraryDesugaring(", new)

    def test_sem_compileoptions_cria_o_bloco(self):
        base = re.sub(r"    compileOptions \{.*?\n    \}\n\n", "", GRADLE_TEMPLATE, flags=re.S)
        self.assertNotIn("compileOptions", base)
        new, _ = cfg.patch_android_gradle(base)
        self.assertIn("compileOptions {", new)
        self.assertIn("isCoreLibraryDesugaringEnabled = true", new)

    def test_arquivo_sem_compilesdk_da_erro_claro(self):
        with self.assertRaises(ValueError):
            cfg.patch_android_gradle("android { }")

    def test_manifesto_pede_permissao_de_notificacao(self):
        new, _ = cfg.patch_android_manifest(ANDROID_TEMPLATE)
        self.assertIn("android.permission.POST_NOTIFICATIONS", new)
        self.assertIn("android.permission.ACCESS_FINE_LOCATION", new)
        self.assertIn("android.permission.ACCESS_NETWORK_STATE", new)


class IosTests(unittest.TestCase):
    def test_aplica_chaves(self):
        new, changes = cfg.patch_ios_plist(IOS_TEMPLATE)
        data = plistlib.loads(new.encode("utf-8"))  # continua plist válido
        self.assertEqual(data["CFBundleDisplayName"], "dAIRmocracy")
        self.assertEqual(data["NSBonjourServices"], ["_dairmocracy._tcp"])
        self.assertIn("rede local", data["NSLocalNetworkUsageDescription"])
        self.assertTrue(data["NSAppTransportSecurity"]["NSAllowsLocalNetworking"])
        self.assertEqual(data["CFBundleName"], "dairmocracy")  # nome técnico preservado
        self.assertEqual(data["UILaunchStoryboardName"], "LaunchScreen")
        self.assertTrue(changes)

    def test_idempotente(self):
        once, _ = cfg.patch_ios_plist(IOS_TEMPLATE)
        twice, changes = cfg.patch_ios_plist(once)
        self.assertEqual(once, twice)
        self.assertEqual(changes, [])

    def test_sem_nome_exibido_cria_a_chave(self):
        sem = IOS_TEMPLATE.replace("\t<key>CFBundleDisplayName</key>\n\t<string>Dairmocracy</string>\n", "")
        data = plistlib.loads(cfg.patch_ios_plist(sem)[0].encode("utf-8"))
        self.assertEqual(data["CFBundleDisplayName"], "dAIRmocracy")

    def test_bonjour_existente_recebe_nosso_servico(self):
        base = IOS_TEMPLATE.replace("</dict>\n</plist>",
            "\t<key>NSBonjourServices</key>\n\t<array>\n\t\t<string>_outro._tcp</string>\n\t</array>\n</dict>\n</plist>")
        data = plistlib.loads(cfg.patch_ios_plist(base)[0].encode("utf-8"))
        self.assertEqual(sorted(data["NSBonjourServices"]), ["_dairmocracy._tcp", "_outro._tcp"])


class ProjetoTests(unittest.TestCase):
    def test_fluxo_completo_e_limpeza(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = make_project(Path(tmp))
            (app / "test/widget_test.dart").write_text(
                "testWidgets('Counter increments smoke test', (t) async { await t.pumpWidget(const MyApp()); });", encoding="utf-8")
            (app / "lib/main.dart").write_text("void main() => runApp(const MyApp()); // Flutter Demo MyHomePage", encoding="utf-8")
            self.assertEqual(cfg.apply(app), 0)
            self.assertFalse((app / "test/widget_test.dart").exists())
            self.assertIn("dAIRmocracy", (app / "android/app/src/main/AndroidManifest.xml").read_text(encoding="utf-8"))
            self.assertIn("maxOf(flutter.compileSdkVersion, 37)", (app / "android/app/build.gradle.kts").read_text(encoding="utf-8"))
            self.assertEqual(cfg.apply(app), 0)  # segunda rodada não quebra

    def test_mantem_nosso_widget_test_e_main(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = make_project(Path(tmp))
            (app / "test/widget_test.dart").write_text("// nosso teste, sem MyApp", encoding="utf-8")
            (app / "lib/main.dart").write_text("Future<void> main() async {}", encoding="utf-8")
            cfg.apply(app)
            self.assertTrue((app / "test/widget_test.dart").exists())

    def test_sem_flutter_create_avisa_e_falha(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(cfg.apply(Path(tmp)), 1)


if __name__ == "__main__":
    unittest.main()
