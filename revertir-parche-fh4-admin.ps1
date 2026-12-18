$ErrorActionPreference = 'Continue'
Write-Host "=== Revirtiendo Parche FH4 (Admin) ===" -ForegroundColor Yellow

$fh4Dir = 'C:\Program Files (x86)\Steam\steamapps\common\ForzaHorizon4'
$bak = Join-Path $fh4Dir 'TargetHardwareProfiler.dll.bak'
$dll = Join-Path $fh4Dir 'TargetHardwareProfiler.dll'
if ((Test-Path $bak) -and -not (Test-Path $dll)) {
    try {
        Rename-Item -Path $bak -NewName 'TargetHardwareProfiler.dll' -ErrorAction Stop
        Write-Host "[OK] TargetHardwareProfiler.dll restaurado." -ForegroundColor Green
    } catch {
        Write-Warning "[!] Error restaurando TargetHardwareProfiler.dll: $_"
    }
}

foreach ($svcName in @('XblAuthManager', 'XblGameSave', 'XboxNetApiSvc')) {
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($svc) {
        try {
            Set-Service -Name $svcName -StartupType Manual -ErrorAction Stop
            Write-Host "[OK] $svcName -> Manual" -ForegroundColor Green
        } catch {
            Write-Warning "[!] Error en $svcName : $_"
        }
    }
}

netsh interface teredo set state disabled
Write-Host "[OK] Teredo deshabilitado." -ForegroundColor Green

Read-Host "Parche FH4 revertido. Enter para cerrar"
