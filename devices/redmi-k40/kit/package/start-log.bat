@echo off
cd /d "%~dp0"
echo Modos de saida para capturar log: segure 5 dedos na tela por 2s (touch_exit=1) e depois execute fetch-log.bat
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" -TouchExit %*
if errorlevel 1 pause
