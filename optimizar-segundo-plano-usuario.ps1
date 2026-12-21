$ErrorActionPreference = 'Continue'

$optDir = if ($PSScriptRoot) { $PSScriptRoot } else { 'C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram' }
$bakDir = Join-Path $optDir 'backup-v2'
if (-not (Test-Path $bakDir)) {
    New-Item -Path $bakDir -ItemType Directory -Force | Out-Null
}

try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class BgRamTrimmer {
    [DllImport("psapi.dll", SetLastError = true)]
    public static extern bool EmptyWorkingSet(IntPtr hProcess);
}
"@ -ErrorAction Stop
} catch {}

Write-Host '=== Limpieza de segundo plano (HKCU, sin admin) ===' -ForegroundColor Cyan

# 1. Respaldos HKCU (solo si no existen previamente)
$regBackups = @(
    @{ Key = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run'; File = 'hkcu-run-pre-apagon-v2.reg' },
    @{ Key = 'HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'; File = 'bg-apps-pre-apagon-v2.reg' },
    @{ Key = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Search'; File = 'search-pre-apagon-v2.reg' },
    @{ Key = 'HKCU\Software\Microsoft\Windows\CurrentVersion\SearchSettings'; File = 'searchsettings-pre-apagon-v2.reg' }
)
foreach ($b in $regBackups) {
    $dest = Join-Path $bakDir $b.File
    if (-not (Test-Path $dest)) {
        & reg.exe export $b.Key $dest /y 2>$null | Out-Null
        if (Test-Path $dest) {
            Write-Host "  [BAK] $($b.File)" -ForegroundColor DarkGray
        }
    }
}

# 2. Desactivar Search Highlights / Bing Web Search en claves HKCU escribibles sin admin
$searchSettingsKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'
if (-not (Test-Path $searchSettingsKey)) { New-Item -Path $searchSettingsKey -Force | Out-Null }
Set-ItemProperty -Path $searchSettingsKey -Name 'IsDynamicSearchBoxEnabled' -Value 0 -Type DWord -ErrorAction SilentlyContinue

$searchKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
if (-not (Test-Path $searchKey)) { New-Item -Path $searchKey -Force | Out-Null }
Set-ItemProperty -Path $searchKey -Name 'BingSearchEnabled' -Value 0 -Type DWord -ErrorAction SilentlyContinue
Set-ItemProperty -Path $searchKey -Name 'CortanaConsent' -Value 0 -Type DWord -ErrorAction SilentlyContinue
Write-Host '[OK] Search Highlights y Bing desactivados en HKCU.' -ForegroundColor Green

# 3. Bloquear ejecucion UWP autonoma en segundo plano (siguen abriendo normal si las usas)
$bgPatterns = @(
    '5319275A.WhatsAppDesktop*',
    'AnthropicPBC.Claude*',
    'Microsoft.MicrosoftEdge.Stable*',
    'Microsoft.WidgetsPlatformRuntime*',
    'MicrosoftWindows.Client.WebExperience*',
    'Microsoft.Copilot*',
    'Microsoft.BingNews*',
    'Microsoft.StartExperiencesApp*',
    'MSTeams*',
    'Microsoft.XboxSpeechToTextOverlay*'
)
$bgRoot = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
$bgCount = 0
if (Test-Path $bgRoot) {
    Get-ChildItem -Path $bgRoot -ErrorAction SilentlyContinue | ForEach-Object {
        $name = $_.PSChildName
        $matched = $false
        foreach ($pat in $bgPatterns) {
            if ($name -like $pat) { $matched = $true; break }
        }
        if ($matched) {
            Set-ItemProperty -Path $_.PSPath -Name 'Disabled' -Value 1 -Type DWord -ErrorAction SilentlyContinue
            Set-ItemProperty -Path $_.PSPath -Name 'DisabledByUser' -Value 1 -Type DWord -ErrorAction SilentlyContinue
            Set-ItemProperty -Path $_.PSPath -Name 'IgnoreBatterySaver' -Value 0 -Type DWord -ErrorAction SilentlyContinue
            $bgCount++
            Write-Host "  [BG OFF] $name" -ForegroundColor Green
        }
    }
}
Write-Host "[OK] $bgCount apps UWP bloqueadas en segundo plano." -ForegroundColor Green

# 4. Limpiar autoarranques no laborales en HKCU Run (NUNCA tocar netbird ni ODB-Client)
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$removeRunExact = @('Steam', 'EpicGamesLauncher', 'OneDrive', 'Gemini', 'Proton VPN', 'HPSEU_Host_Launcher')
$removedRun = 0
if (Test-Path $runKey) {
    $props = (Get-ItemProperty -Path $runKey -ErrorAction SilentlyContinue).PSObject.Properties
    foreach ($prop in $props) {
        if ($prop.Name -like 'PS*') { continue }
        if ($prop.Name -in @('netbird', 'ODB-Client')) { continue }
        if (($prop.Name -in $removeRunExact) -or ($prop.Name -like 'GoogleUpdaterTaskUser*')) {
            Remove-ItemProperty -Path $runKey -Name $prop.Name -ErrorAction SilentlyContinue
            Write-Host "  [RUN DEL] $($prop.Name)" -ForegroundColor Green
            $removedRun++
        }
    }
}
Write-Host "[OK] $removedRun entradas no laborales eliminadas de HKCU Run." -ForegroundColor Green

# 5. Cerrar procesos parasito activos sin UI (sin matar SearchHost para evitar recarga en frio)
$headlessKill = @('WidgetBoard', 'WidgetService', 'MicrosoftEdgeUpdate', 'GoogleUpdate', 'BraveUpdate')
$killed = 0
foreach ($pName in $headlessKill) {
    Get-Process -Name $pName -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            Stop-Process -Id $_.Id -Force -ErrorAction Stop
            $killed++
        } catch {}
    }
}

# Cerrar solo msedgewebview2 huerfanos de WidgetBoard o WidgetService (NO los de SearchHost)
$allProcs = @{}
Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | ForEach-Object {
    $allProcs[[int]$_.ProcessId] = $_
}
$wvTargets = @()
foreach ($wp in $allProcs.Values) {
    if ($wp.Name -ne 'msedgewebview2.exe') { continue }
    $cur = $wp
    $isWidgetChild = $false
    for ($depth = 0; $depth -lt 3; $depth++) {
        $ppid = [int]$cur.ParentProcessId
        if (-not $allProcs.ContainsKey($ppid)) { break }
        $parent = $allProcs[$ppid]
        if ($parent.Name -match '^(WidgetBoard|WidgetService)\.exe$') {
            $isWidgetChild = $true
            break
        }
        $cur = $parent
    }
    if ($isWidgetChild) {
        $wvTargets += [int]$wp.ProcessId
    }
}
foreach ($wpid in $wvTargets) {
    try {
        Stop-Process -Id $wpid -Force -ErrorAction Stop
        $killed++
    } catch {}
}

# Recortar WorkingSet de SearchHost y msedgewebview2 para bajarlos a pocos MB sin reiniciarlos
$trimmed = 0
foreach ($tName in @('SearchHost', 'msedgewebview2')) {
    Get-Process -Name $tName -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            if ($_.Handle -ne [IntPtr]::Zero) {
                if ([BgRamTrimmer]::EmptyWorkingSet($_.Handle)) { $trimmed++ }
            }
        } catch {}
    }
}
$wvWS = [math]::Round(((Get-Process -Name 'msedgewebview2' -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum) / 1MB, 1)
Write-Host "[OK] Procesos basura cerrados: $killed | Recortados: $trimmed | msedgewebview2 WS total: ${wvWS} MB" -ForegroundColor Green
