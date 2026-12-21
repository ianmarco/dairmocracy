@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion
title Dairmocracy Launcher

:: ==================================================
::  CONFIGURAÇÃO (edite antes de usar)
::  Para descobrir o ID do celular, rode: flutter devices
:: ==================================================
set "BASE_DIR=C:\caminho\para\dairmocracy"
set "HUB_DIR=%BASE_DIR%\hub"
set "APP_DIR=%BASE_DIR%\app"
set "ANDROID_ID=insira o id do seu aparelho aqui"

:: Captura caractere ESC para cores ANSI (Windows 10/11)
for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "GREEN=%ESC%[92m"
set "YELLOW=%ESC%[93m"
set "RED=%ESC%[91m"
set "CYAN=%ESC%[96m"
set "RESET=%ESC%[0m"

:: Ajusta tamanho da janela
mode con: cols=64 lines=23 >nul 2>&1

:menu
cls
color 07
echo.
echo.
echo      ______________________________________________________
echo.
echo              [1] Iniciar Hub (Python --dev)
echo              [2] Rodar App no Android (USB)
echo              [3] Rodar App no iOS
echo.
echo              [4] Iniciar Hub + Android (juntos)
echo              __________________________________________
echo.
echo              [5] Encerrar todas as tarefas
echo              [0] Sair
echo      ______________________________________________________
echo.
<nul set /p "=     %GREEN%Escolha uma opção pelo teclado [1,2,3,4,5,0]: %RESET%"

choice /c 123450 /n >nul
set "OP=%errorlevel%"

if "%OP%"=="1" goto start_hub
if "%OP%"=="2" goto start_android
if "%OP%"=="3" goto start_ios
if "%OP%"=="4" goto start_both
if "%OP%"=="5" goto kill_all
if "%OP%"=="6" exit /b 0
goto menu

:start_hub
echo.
echo      %CYAN%[*] Abrindo terminal do Hub...%RESET%
start "Dairmocracy - HUB" conhost.exe cmd.exe /k "cd /d "%HUB_DIR%" && title Dairmocracy - HUB && color 0B && python -m dairmocracy --dev"
timeout /t 1 >nul
goto menu

:start_android
echo.
echo      %CYAN%[*] Abrindo terminal do Flutter (Android)...%RESET%
start "Dairmocracy - ANDROID" conhost.exe cmd.exe /k "cd /d "%APP_DIR%" && title Dairmocracy - ANDROID && color 0A && flutter pub get && flutter analyze && flutter test && flutter run -d "%ANDROID_ID%""
timeout /t 1 >nul
goto menu

:start_ios
cls
echo.
echo.
echo      ______________________________________________________
echo.
echo      %YELLOW%[!] Execução no iOS não suportada no Windows.%RESET%
echo.
echo          O build e a execução para iOS exigem um Mac
echo          com macOS e Xcode instalados.
echo      ______________________________________________________
echo.
echo      Pressione qualquer tecla para voltar ao menu...
pause >nul
goto menu

:start_both
echo.
echo      %CYAN%[*] Iniciando Hub e App Android...%RESET%
start "Dairmocracy - HUB" conhost.exe cmd.exe /k "cd /d "%HUB_DIR%" && title Dairmocracy - HUB && color 0B && python -m dairmocracy --dev"
timeout /t 2 >nul
start "Dairmocracy - ANDROID" conhost.exe cmd.exe /k "cd /d "%APP_DIR%" && title Dairmocracy - ANDROID && color 0A && flutter pub get && flutter analyze && flutter test && flutter run -d "%ANDROID_ID%""
timeout /t 1 >nul
goto menu

:kill_all
echo.
echo      %RED%[*] Procurando e encerrando tarefas do Dairmocracy...%RESET%
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$targets = Get-CimInstance Win32_Process | Where-Object { " ^
  "  ($_.CommandLine -match 'dairmocracy\s+--dev') -or " ^
  "  ($_.CommandLine -match 'Dairmocracy - HUB') -or " ^
  "  ($_.CommandLine -match 'Dairmocracy - ANDROID') -or " ^
  "  ($_.CommandLine -match [regex]::Escape('%ANDROID_ID%')) " ^
  "}; " ^
  "if (-not $targets) { " ^
  "  Write-Host '     [!] Nenhum processo do Dairmocracy encontrado.' -ForegroundColor Yellow " ^
  "} else { " ^
  "  foreach ($p in $targets) { " ^
  "    if ($p.ProcessId -ne $PID) { " ^
  "      Write-Host ('     [-] Encerrando PID ' + $p.ProcessId + ' (' + $p.Name + ')...') -ForegroundColor Cyan; " ^
  "      taskkill /PID $p.ProcessId /T /F *> $null " ^
  "    } " ^
  "  }; " ^
  "  Write-Host ''; " ^
  "  Write-Host '     [OK] Tarefas encerradas.' -ForegroundColor Green " ^
  "}"

echo.
echo      Pressione qualquer tecla para voltar ao menu...
pause >nul
goto menu