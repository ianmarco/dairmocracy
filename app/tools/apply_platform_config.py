#!/usr/bin/env python3
"""Configura Android e iOS do dAIRmocracy depois do `flutter create`.

Uso (dentro da pasta app/, depois de `flutter create . --project-name dairmocracy ...`):
    python3 tools/apply_platform_config.py

O que faz (pode rodar de novo: não duplica nada):
  Android  - permissões de rede, descoberta (nsd) e notificações, tráfego HTTP local (o hub fala
             HTTP dentro da rede), o nome do app "dAIRmocracy" e, no Gradle, compileSdk 37 +
             desugaring (exigidos pelo plugin de notificações).
  iOS      - permissão de rede local, serviço Bonjour `_dairmocracy._tcp`, HTTP local (ATS)
             e o nome do app "dAIRmocracy".
  Limpeza  - apaga o teste de exemplo do `flutter create` (testa um contador que não existe
             aqui) e avisa se o lib/main.dart foi sobrescrito pelo modelo padrão.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

APP_NAME = "dAIRmocracy"
SERVICE_TYPE = "_dairmocracy._tcp"
LOCAL_NETWORK_TEXT = (
    "O dAIRmocracy usa a rede local para encontrar o hub do ar-condicionado e enviar o seu voto."
)
ANDROID_PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.ACCESS_WIFI_STATE",
    "android.permission.CHANGE_WIFI_MULTICAST_STATE",
    "android.permission.POST_NOTIFICATIONS",  # notificação de acompanhamento (Android 13+)
    "android.permission.ACCESS_FINE_LOCATION",  # o Android só entrega o nome do Wi-Fi com ela
    "android.permission.ACCESS_NETWORK_STATE",  # idem, a partir do Android 12
]
# flutter_local_notifications 23.x exige compileSdk 37 e "desugaring" de bibliotecas Java.
GRADLE_COMPILE_SDK = 37
DESUGAR_DEPENDENCY = 'coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")'


def patch_android_manifest(text: str) -> tuple[str, list[str]]:
    """Devolve (novo_texto, lista_de_mudanças)."""
    changes: list[str] = []
    app_match = re.search(r"<application\b", text)
    if not app_match:
        raise ValueError("AndroidManifest.xml sem a tag <application>")

    # 1) Atributos da tag <application ...>: nome do app e tráfego HTTP local.
    tag_end = text.index(">", app_match.start())
    tag = text[app_match.start():tag_end]
    new_tag = tag
    if re.search(r'android:label="[^"]*"', new_tag):
        updated = re.sub(r'android:label="[^"]*"', f'android:label="{APP_NAME}"', new_tag, count=1)
        if updated != new_tag:
            changes.append(f"nome do app -> {APP_NAME}")
        new_tag = updated
    else:
        new_tag += f'\n        android:label="{APP_NAME}"'
        changes.append(f"nome do app -> {APP_NAME}")
    if "android:usesCleartextTraffic" not in new_tag:
        new_tag += '\n        android:usesCleartextTraffic="true"'
        changes.append("tráfego HTTP local liberado (usesCleartextTraffic)")
    text = text[:app_match.start()] + new_tag + text[tag_end:]

    # 2) Permissões, antes da tag <application>.
    missing = [p for p in ANDROID_PERMISSIONS if f'"{p}"' not in text]
    if missing:
        app_start = re.search(r"<application\b", text).start()
        line_start = text.rfind("\n", 0, app_start) + 1
        block = "".join(f'    <uses-permission android:name="{p}" />\n' for p in missing)
        text = text[:line_start] + block + text[line_start:]
        changes.append("permissões: " + ", ".join(p.rsplit(".", 1)[1] for p in missing))
    return text, changes


def patch_android_gradle(text: str) -> tuple[str, list[str]]:
    """Ajusta android/app/build.gradle.kts para o plugin de notificações."""
    changes: list[str] = []

    # 1) compileSdk >= 37
    m = re.search(r"^([ \t]*)compileSdk\s*=\s*(.+?)\s*$", text, re.M)
    if not m:
        raise ValueError("build.gradle.kts sem a linha 'compileSdk = ...'")
    expr = m.group(2)
    new_expr = None
    if "maxOf(" in expr:
        pass
    elif expr.isdigit():
        if int(expr) < GRADLE_COMPILE_SDK:
            new_expr = str(GRADLE_COMPILE_SDK)
    else:
        new_expr = f"maxOf({expr}, {GRADLE_COMPILE_SDK})"
    if new_expr is not None:
        text = text[: m.start(2)] + new_expr + text[m.end(2):]
        changes.append(f"compileSdk -> {new_expr}")

    # 2) desugaring ligado
    if "isCoreLibraryDesugaringEnabled" not in text:
        co = re.search(r"^([ \t]*)compileOptions\s*\{[ \t]*\n", text, re.M)
        if co:
            indent = co.group(1) + "    "
            text = text[: co.end()] + f"{indent}isCoreLibraryDesugaringEnabled = true\n" + text[co.end():]
        else:
            an = re.search(r"^([ \t]*)android\s*\{[ \t]*\n", text, re.M)
            if not an:
                raise ValueError("build.gradle.kts sem o bloco android { }")
            ind = an.group(1) + "    "
            block = f"{ind}compileOptions {{\n{ind}    isCoreLibraryDesugaringEnabled = true\n{ind}}}\n"
            text = text[: an.end()] + block + text[an.end():]
        changes.append("desugaring ligado (isCoreLibraryDesugaringEnabled)")

    # 3) dependência do desugaring
    if "coreLibraryDesugaring(" not in text:
        dep = re.search(r"^dependencies\s*\{[ \t]*\n", text, re.M)
        if dep:
            text = text[: dep.end()] + f"    {DESUGAR_DEPENDENCY}\n" + text[dep.end():]
        else:
            if not text.endswith("\n"):
                text += "\n"
            text += f"\ndependencies {{\n    {DESUGAR_DEPENDENCY}\n}}\n"
        changes.append("dependência coreLibraryDesugaring (desugar_jdk_libs 2.1.4)")
    return text, changes


def _plist_has_key(text: str, key: str) -> bool:
    return re.search(rf"<key>\s*{re.escape(key)}\s*</key>", text) is not None


def patch_ios_plist(text: str) -> tuple[str, list[str]]:
    changes: list[str] = []

    # 1) Nome exibido sob o ícone.
    name_re = re.compile(r"(<key>CFBundleDisplayName</key>\s*<string>)([^<]*)(</string>)")
    if name_re.search(text):
        if name_re.search(text).group(2) != APP_NAME:
            text = name_re.sub(lambda m: f"{m.group(1)}{APP_NAME}{m.group(3)}", text, count=1)
            changes.append(f"nome do app -> {APP_NAME}")
        additions = ""
    else:
        additions = f"\t<key>CFBundleDisplayName</key>\n\t<string>{APP_NAME}</string>\n"
        changes.append(f"nome do app -> {APP_NAME}")

    # 2) Chaves novas, inseridas antes do fechamento do dicionário principal.
    if not _plist_has_key(text, "NSLocalNetworkUsageDescription"):
        additions += f"\t<key>NSLocalNetworkUsageDescription</key>\n\t<string>{LOCAL_NETWORK_TEXT}</string>\n"
        changes.append("permissão de rede local (NSLocalNetworkUsageDescription)")
    if not _plist_has_key(text, "NSBonjourServices"):
        additions += f"\t<key>NSBonjourServices</key>\n\t<array>\n\t\t<string>{SERVICE_TYPE}</string>\n\t</array>\n"
        changes.append(f"serviço Bonjour {SERVICE_TYPE}")
    elif SERVICE_TYPE not in text:
        text = re.sub(r"(<key>NSBonjourServices</key>\s*<array>)", rf"\1\n\t\t<string>{SERVICE_TYPE}</string>", text, count=1)
        changes.append(f"serviço Bonjour {SERVICE_TYPE}")
    if not _plist_has_key(text, "NSAppTransportSecurity"):
        additions += "\t<key>NSAppTransportSecurity</key>\n\t<dict>\n\t\t<key>NSAllowsLocalNetworking</key>\n\t\t<true/>\n\t</dict>\n"
        changes.append("HTTP em rede local (NSAllowsLocalNetworking)")
    elif "NSAllowsLocalNetworking" not in text:
        changes.append("AVISO: já existe NSAppTransportSecurity; adicione NSAllowsLocalNetworking=true manualmente")

    if additions:
        end = text.rfind("</dict>")
        if end == -1:
            raise ValueError("Info.plist sem </dict>")
        text = text[:end] + additions + text[end:]
    return text, changes


def cleanup_template_files(app_dir: Path) -> list[str]:
    notes: list[str] = []
    widget_test = app_dir / "test" / "widget_test.dart"
    if widget_test.exists():
        content = widget_test.read_text(encoding="utf-8")
        if "Counter increments smoke test" in content or "const MyApp()" in content:
            widget_test.unlink()
            notes.append("removido test/widget_test.dart (teste de exemplo do flutter create)")
    main = app_dir / "lib" / "main.dart"
    if main.exists():
        content = main.read_text(encoding="utf-8")
        if "MyHomePage" in content or "Flutter Demo" in content:
            notes.append(
                "ATENÇÃO: lib/main.dart parece ser o modelo padrão do flutter create. "
                "Extraia o dairmocracy.zip por cima de novo para restaurar os arquivos do projeto."
            )
    return notes


def apply(app_dir: Path) -> int:
    report: list[str] = []
    problems = 0

    manifest = app_dir / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
    gradle = app_dir / "android" / "app" / "build.gradle.kts"
    plist = app_dir / "ios" / "Runner" / "Info.plist"

    for label, path, patcher in (
        ("Android", manifest, patch_android_manifest),
        ("Android/Gradle", gradle, patch_android_gradle),
        ("iOS", plist, patch_ios_plist),
    ):
        if not path.exists():
            report.append(f"[{label}] não encontrei {path.relative_to(app_dir)}; rode antes: flutter create . --platforms android,ios")
            problems += 1
            continue
        try:
            new_text, changes = patcher(path.read_text(encoding="utf-8"))
        except ValueError as error:
            report.append(f"[{label}] erro: {error}")
            problems += 1
            continue
        if new_text != path.read_text(encoding="utf-8"):
            path.write_text(new_text, encoding="utf-8")
        report.extend(f"[{label}] {c}" for c in changes) if changes else report.append(f"[{label}] já estava configurado")

    if any(line.startswith("[Android/Gradle] compileSdk") for line in report):
        report.append(
            "[Android] ATENÇÃO: o compileSdk 37 pede a plataforma 'Android SDK Platform 37'. Se o Gradle "
            "reclamar, instale-a em Android Studio › SDK Manager › SDK Platforms."
        )
    report.extend(f"[projeto] {n}" for n in cleanup_template_files(app_dir))
    print("\n".join(report))
    return 1 if problems else 0


def main() -> None:
    parser = argparse.ArgumentParser(description="Configura Android/iOS do dAIRmocracy")
    parser.add_argument("--app-dir", default=".", help="pasta do app Flutter (padrão: atual)")
    args = parser.parse_args()
    sys.exit(apply(Path(args.app_dir).resolve()))


if __name__ == "__main__":
    main()
