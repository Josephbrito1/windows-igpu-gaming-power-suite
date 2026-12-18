@echo off
taskkill /f /im ModoApagonWatcher.exe 2>nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | Where-Object { $_.CommandLine -like '*ModoApagon.ps1*-Action Watch*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
del /f /q "%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\ModoApagon-Watcher.vbs" 2>nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$d = [Environment]::GetFolderPath('Desktop'); $lnk = Join-Path $d ('Modo Apag' + [char]0x00F3 + 'n.lnk'); if (Test-Path $lnk) { Remove-Item $lnk -Force }"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\Users\Josep\.gemini\antigravity\scratch\modo-apagon\ModoApagon.ps1" -Action Disable
powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e
powercfg /delete d4e5f6a7-b8c9-4d0e-9f1a-2b3c4d5e6f70
echo Modo Apagon desinstalado y plan Balanced restaurado.
pause
