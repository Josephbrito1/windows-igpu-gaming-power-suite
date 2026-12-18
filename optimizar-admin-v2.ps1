$ErrorActionPreference = 'Continue'
Write-Host "=== Optimizacion Avanzada v2 (Admin) ===" -ForegroundColor Cyan

function Set-PolicyDword {
    param([string]$Path, [string]$Name, [int]$Value)
    if (-not (Test-Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type DWord
}

# 1. Politicas oficiales (P2P a terceros OFF, Widgets OFF, Brave/Edge/Chrome segundo plano OFF)
Write-Host "`n[1/4] Aplicando politicas del sistema y navegadores..." -ForegroundColor Yellow
try {
    Set-PolicyDword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 0
    Set-PolicyDword 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0

    $bravePol = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'
    Set-PolicyDword $bravePol 'BackgroundModeEnabled' 0
    Set-PolicyDword $bravePol 'HighEfficiencyModeEnabled' 1
    Set-PolicyDword $bravePol 'BraveNewsDisabled' 1
    Set-PolicyDword $bravePol 'BraveVPNDisabled' 1
    Set-PolicyDword $bravePol 'MetricsReportingEnabled' 0

    $braveEx = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave\TabDiscardingExceptions'
    if (-not (Test-Path $braveEx)) { New-Item -Path $braveEx -Force | Out-Null }
    $optDir = if ($PSScriptRoot) { $PSScriptRoot } else { 'C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram' }
    $tabExceptions = @('mail.google.com')
    $cfgFile = Join-Path $optDir 'work-urls.local.json'
    if (-not (Test-Path $cfgFile)) { $cfgFile = Join-Path $optDir 'work-urls.example.json' }
    if (Test-Path $cfgFile) {
        try {
            $parsedEx = (Get-Content -Path $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json).tabExceptions
            if ($parsedEx -and $parsedEx.Count -gt 0) { $tabExceptions = @($parsedEx) }
        } catch {}
    }
    $idx = 1
    foreach ($dom in $tabExceptions) {
        Set-ItemProperty -Path $braveEx -Name ([string]$idx) -Value ([string]$dom) -Type String
        $idx++
    }

    $edgePol = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
    Set-PolicyDword $edgePol 'StartupBoostEnabled' 0
    Set-PolicyDword $edgePol 'BackgroundModeEnabled' 0

    $chromePol = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
    Set-PolicyDword $chromePol 'BackgroundModeEnabled' 0
    Set-PolicyDword $chromePol 'HighEfficiencyModeEnabled' 1
    Write-Host "[OK] Politicas aplicadas (P2P=0, Widgets=0, Brave/Edge/Chrome optimizados)." -ForegroundColor Green
} catch {
    Write-Warning "Error aplicando politicas: $_"
}

# 2. Pasar servicios no criticos que reviven a Manual y detenerlos
# (NO toca Cynet, Vanta, Netbird, SysMain, Xbox, Audio, Touchpad, Defender ni drivers)
Write-Host "`n[2/4] Pasando servicios secundarios a Manual..." -ForegroundColor Yellow
$servicesToManual = @(
    'IntelGraphicsSoftwareService',
    'HPDiagsCap', 'HPSysInfoCap', 'HPAppHelperCap', 'HPNetworkCap', 'OmniAgent',
    'CoworkVMServiceStore',
    'brave', 'edgeupdate',
    'CDPSvc', 'PcaSvc', 'StiSvc'
)

foreach ($svcName in $servicesToManual) {
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($svc) {
        if ($svc.Status -eq 'Running') {
            Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
            if ((Get-Service -Name $svcName -ErrorAction SilentlyContinue).Status -eq 'Running') {
                & sc.exe stop $svcName | Out-Null
            }
        }
        try {
            Set-Service -Name $svcName -StartupType Manual -ErrorAction Stop
            Write-Host "  [OK] $svcName -> Manual" -ForegroundColor Green
        } catch {
            # Fallback para servicios empaquetados MSIX (Type=528) donde Set-Service falla
            $svcReg = "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName"
            if (Test-Path $svcReg) {
                try {
                    Set-ItemProperty -Path $svcReg -Name 'Start' -Value 3 -Type DWord -ErrorAction Stop
                    Write-Host "  [OK] $svcName -> Manual (via registro)" -ForegroundColor Green
                } catch {
                    Write-Warning "  [!] No se pudo cambiar $svcName : $_"
                }
            } else {
                Write-Warning "  [!] No se pudo cambiar $svcName : $_"
            }
        }
    }
}
Get-Process -Name 'PresentMonService' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

# 3. Desactivar tareas programadas innecesarias / telemetria / actualizadores
Write-Host "`n[3/4] Deshabilitando tareas programadas innecesarias..." -ForegroundColor Yellow
$tasksToDisable = @()

# Tareas exactas
$exactTasks = @(
    @{ Path = '\'; Name = 'Driver Booster Scheduler' },
    @{ Path = '\'; Name = 'Driver Booster Update' },
    @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'Microsoft Compatibility Appraiser Exp' },
    @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'MareBackup' },
    @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'PcaPatchDbTask' },
    @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'StartupAppTask' },
    @{ Path = '\Microsoft\Windows\Customer Experience Improvement Program\'; Name = 'Consolidator' },
    @{ Path = '\Microsoft\Windows\Customer Experience Improvement Program\'; Name = 'UsbCeip' },
    @{ Path = '\Microsoft\Windows\Feedback\Siuf\'; Name = 'DmClient' },
    @{ Path = '\Microsoft\Windows\Feedback\Siuf\'; Name = 'DmClientOnScenarioDownload' },
    @{ Path = '\Microsoft\Windows\Windows Error Reporting\'; Name = 'QueueReporting' },
    @{ Path = '\Microsoft\Windows\Maps\'; Name = 'MapsToastTask' },
    @{ Path = '\Microsoft\Windows\Autochk\'; Name = 'Proxy' },
    @{ Path = '\Microsoft\Windows\Sustainability\'; Name = 'SustainabilityTelemetry' },
    @{ Path = '\Microsoft\Windows\PerformanceTrace\'; Name = 'ShowFeedbackToast' }
)

foreach ($t in $exactTasks) {
    $found = Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue
    if ($found) { $tasksToDisable += $found }
}

$tasksToDisable += Get-ScheduledTask -TaskPath '\' -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'OneDrive*' }
foreach ($folderPattern in @(
    '\GoogleUser\GoogleUpdater\*',
    '\Hewlett-Packard\HP Diagnostics\*',
    '\Hewlett-Packard\HP Support Assistant\*',
    '\HP\HP Print Scan Doctor\*',
    '\SoftLanding\*'
)) {
    $tasksToDisable += Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskPath -like $folderPattern }
}

$disabledCount = 0
foreach ($task in ($tasksToDisable | Sort-Object TaskPath, TaskName -Unique)) {
    if ($task.State -ne 'Disabled') {
        try {
            Disable-ScheduledTask -InputObject $task -ErrorAction Stop | Out-Null
            $disabledCount++
        } catch {
            Write-Warning "  [!] No se pudo deshabilitar $($task.TaskPath)$($task.TaskName): $_"
        }
    }
}
Write-Host "[OK] $disabledCount tareas programadas deshabilitadas." -ForegroundColor Green

# 4. Limpiar C:\Windows\Temp (solo archivos desbloqueados)
Write-Host "`n[4/4] Limpiando C:\Windows\Temp..." -ForegroundColor Yellow
$winTemp = 'C:\Windows\Temp'
if (Test-Path $winTemp) {
    $before = (Get-ChildItem $winTemp -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer } | Measure-Object Length -Sum).Sum
    Get-ChildItem $winTemp -Force -ErrorAction SilentlyContinue | ForEach-Object {
        try { Remove-Item $_.FullName -Recurse -Force -ErrorAction Stop } catch {}
    }
    $after = (Get-ChildItem $winTemp -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer } | Measure-Object Length -Sum).Sum
    Write-Host ("[OK] Liberados {0:N1} MB en C:\Windows\Temp." -f ([math]::Max(0, $before - $after) / 1MB)) -ForegroundColor Green
}

Write-Host "`n--- Resumen de servicios modificados ---" -ForegroundColor Cyan
Get-Service -Name $servicesToManual -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType -AutoSize

Read-Host "Listo, reinicia el PC para aplicar todos los cambios. Enter para cerrar"
