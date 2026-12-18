$ErrorActionPreference = 'Continue'
Write-Host "=== Revirtiendo Optimizacion Avanzada v2 (Admin) ===" -ForegroundColor Yellow

function Remove-PolicyValue {
    param([string]$Path, [string]$Name)
    if (Test-Path $Path) {
        Remove-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
    }
}

# 1. Eliminar valores de politicas creados
Remove-PolicyValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode'
Remove-PolicyValue 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests'

foreach ($n in @('BackgroundModeEnabled','HighEfficiencyModeEnabled','BraveNewsDisabled','BraveVPNDisabled','MetricsReportingEnabled')) {
    Remove-PolicyValue 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave' $n
}
Remove-Item -Path 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave\TabDiscardingExceptions' -Recurse -ErrorAction SilentlyContinue
foreach ($n in @('StartupBoostEnabled','BackgroundModeEnabled')) {
    Remove-PolicyValue 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' $n
}
foreach ($n in @('BackgroundModeEnabled','HighEfficiencyModeEnabled')) {
    Remove-PolicyValue 'HKLM:\SOFTWARE\Policies\Google\Chrome' $n
}
Write-Host "[OK] Politicas eliminadas." -ForegroundColor Green

# 2. Restaurar servicios a Automatic e iniciarlos
$servicesToRestore = @(
    'IntelGraphicsSoftwareService',
    'HPDiagsCap', 'HPSysInfoCap', 'HPAppHelperCap', 'HPNetworkCap', 'OmniAgent',
    'CoworkVMServiceStore',
    'brave', 'edgeupdate',
    'CDPSvc', 'PcaSvc', 'StiSvc'
)
foreach ($svcName in $servicesToRestore) {
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($svc) {
        try {
            Set-Service -Name $svcName -StartupType Automatic -ErrorAction Stop
            if ($svcName -notin @('brave','edgeupdate','CoworkVMServiceStore')) {
                Start-Service -Name $svcName -ErrorAction SilentlyContinue
            }
            Write-Host "  [OK] $svcName -> Automatic" -ForegroundColor Green
        } catch {
            $svcReg = "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName"
            if (Test-Path $svcReg) {
                try {
                    Set-ItemProperty -Path $svcReg -Name 'Start' -Value 2 -Type DWord -ErrorAction Stop
                    if ($svcName -notin @('brave','edgeupdate','CoworkVMServiceStore')) {
                        Start-Service -Name $svcName -ErrorAction SilentlyContinue
                    }
                    Write-Host "  [OK] $svcName -> Automatic (via registro)" -ForegroundColor Green
                } catch {
                    Write-Warning "  [!] Error restaurando $svcName : $_"
                }
            } else {
                Write-Warning "  [!] Error restaurando $svcName : $_"
            }
        }
    }
}

# 3. Rehabilitar tareas programadas
$tasksToEnable = @()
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
    if ($found) { $tasksToEnable += $found }
}
$tasksToEnable += Get-ScheduledTask -TaskPath '\' -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'OneDrive*' }
foreach ($folderPattern in @(
    '\GoogleUser\GoogleUpdater\*',
    '\Hewlett-Packard\HP Diagnostics\*',
    '\Hewlett-Packard\HP Support Assistant\*',
    '\HP\HP Print Scan Doctor\*',
    '\SoftLanding\*'
)) {
    $tasksToEnable += Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskPath -like $folderPattern }
}

$enabledCount = 0
foreach ($task in ($tasksToEnable | Sort-Object TaskPath, TaskName -Unique)) {
    if ($task.State -eq 'Disabled') {
        try {
            Enable-ScheduledTask -InputObject $task -ErrorAction Stop | Out-Null
            $enabledCount++
        } catch {}
    }
}
Write-Host "[OK] $enabledCount tareas programadas rehabilitadas." -ForegroundColor Green

Read-Host "Cambios v2 revertidos. Reinicia el PC. Enter para cerrar"
