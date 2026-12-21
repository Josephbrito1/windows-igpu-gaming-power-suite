$ErrorActionPreference = 'Continue'
Write-Host "=== Revirtiendo optimizaciones de usuario v2 ===" -ForegroundColor Yellow

$bakDir = "C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\backup-v2"

# 1. Cerrar Steam antes de restaurar VDFs
$steamExe = "C:\Program Files (x86)\Steam\steam.exe"
if (Get-Process -Name steam -ErrorAction SilentlyContinue) {
    if (Test-Path $steamExe) { & $steamExe -shutdown }
    for ($i = 0; $i -lt 10; $i++) {
        Start-Sleep -Seconds 1
        if (-not (Get-Process -Name steam -ErrorAction SilentlyContinue)) { break }
    }
    Get-Process -Name steam,steamwebhelper -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}

# 2. Restaurar localconfig.vdf dinamicamente desde respaldos locales existentes
Get-ChildItem -Path $bakDir -Filter 'localconfig-*.vdf.bak' -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.Name -match '^localconfig-(\d+)\.vdf\.bak$') {
        $steamId = $Matches[1]
        $destVdf = "C:\Program Files (x86)\Steam\userdata\$steamId\config\localconfig.vdf"
        if (Test-Path (Split-Path $destVdf -Parent)) {
            Copy-Item $_.FullName $destVdf -Force
        }
    }
}

# 3. Restaurar claves .reg
foreach ($regFile in @('steam-hkcu.reg', 'gameconfigstore.reg', 'gamebar.reg', 'contentdelivery.reg')) {
    $full = Join-Path $bakDir $regFile
    if (Test-Path $full) {
        reg import $full
    }
}

# 4. Restaurar StartupTasks UWP a State = 2
$uwpBase = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
foreach ($sub in @(
    'Microsoft.StartExperiencesApp_8wekyb3d8bbwe\MicrosoftStartFeedProvider',
    'AppUp.IntelArcSoftware_8j3eq9eme6ctt\IntelGraphicsSoftwareStartup'
)) {
    $p = Join-Path $uwpBase $sub
    if (Test-Path $p) {
        Set-ItemProperty -Path $p -Name 'State' -Value 2 -Type DWord
    }
}

# 5. Restaurar GameDVR y quitar capa de compatibilidad de FH4
$gcs = 'HKCU:\System\GameConfigStore'
if (Test-Path $gcs) { Set-ItemProperty -Path $gcs -Name 'GameDVR_Enabled' -Value 1 -Type DWord }
$gdvr = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
if (Test-Path $gdvr) { Set-ItemProperty -Path $gdvr -Name 'AppCaptureEnabled' -Value 1 -Type DWord }
$layersPath = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
$fh4Exe = 'C:\Program Files (x86)\Steam\steamapps\common\ForzaHorizon4\ForzaHorizon4.exe'
if (Test-Path $layersPath) { Remove-ItemProperty -Path $layersPath -Name $fh4Exe -ErrorAction SilentlyContinue }

# 6. Detener guardian nativo y revertir ajustes v5 (SearchSettings y DirectX UserGpuPreferences)
Stop-Process -Name 'fh4-guardian' -Force -ErrorAction SilentlyContinue
$searchReg = "$bakDir\searchsettings-pre-v5.reg"
if (Test-Path $searchReg) { reg import $searchReg }
$dxPath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
if (Test-Path $dxPath) { Remove-ItemProperty -Path $dxPath -Name $fh4Exe -ErrorAction SilentlyContinue }

# 7. Revertir limpieza de segundo plano de Modo Apagon v2 (Run, BackgroundAccessApplications, Search y SearchSettings)
foreach ($regFile in @('hkcu-run-pre-apagon-v2.reg', 'bg-apps-pre-apagon-v2.reg', 'search-pre-apagon-v2.reg', 'searchsettings-pre-apagon-v2.reg')) {
    $full = Join-Path $bakDir $regFile
    if (Test-Path $full) {
        reg import $full
    }
}

Write-Host "[OK] Cambios de usuario v2 revertidos." -ForegroundColor Green
