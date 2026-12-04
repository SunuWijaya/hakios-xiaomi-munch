@echo off
cd /d "%~dp0"
echo Modo sem baseband: o iOS sobe sem o driver do modem (isola uma falha de boot).
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" -NoBaseband %*
if errorlevel 1 pause
