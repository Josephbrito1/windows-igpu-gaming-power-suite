$ErrorActionPreference = 'Continue'
Write-Host "=== Revirtiendo cambios de sistema (Admin) ===" -ForegroundColor Yellow

try {
    Stop-Service SysMain -Force -ErrorAction SilentlyContinue
    Set-Service SysMain -StartupType Disabled
    Write-Host "[OK] SysMain desactivado." -ForegroundColor Green
} catch {
    Write-Warning "Error al desactivar SysMain: $_"
}

try {
    Disable-MMAgent -MemoryCompression
    Write-Host "[OK] MemoryCompression deshabilitado." -ForegroundColor Green
} catch {
    Write-Warning "Error en Disable-MMAgent MemoryCompression: $_"
}

try {
    Disable-MMAgent -PageCombining
    Write-Host "[OK] PageCombining deshabilitado." -ForegroundColor Green
} catch {
    Write-Warning "Error en Disable-MMAgent PageCombining: $_"
}

try {
    $pf = Get-CimInstance Win32_PageFileSetting | Where-Object { $_.Name -ieq 'C:\pagefile.sys' }
    if ($pf) {
        Set-CimInstance -InputObject $pf -Property @{ InitialSize = 12288; MaximumSize = 16384 }
        Write-Host "[OK] Pagefile restaurado a 12288 - 16384 MB." -ForegroundColor Green
    }
} catch {
    Write-Warning "Error al restaurar Pagefile: $_"
}

try {
    $hklmRun = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
    $enabled = [byte[]](2,0,0,0,0,0,0,0,0,0,0,0)
    if (Test-Path $hklmRun) {
        Set-ItemProperty -Path $hklmRun -Name 'OfferUpdater' -Value $enabled -Type Binary
        Write-Host "[OK] OfferUpdater restaurado en inicio." -ForegroundColor Green
    }
} catch {
    Write-Warning "Error al restaurar OfferUpdater: $_"
}

Get-Service SysMain | Format-Table Name, Status, StartType -AutoSize
Get-CimInstance Win32_PageFileSetting | Format-Table Name, InitialSize, MaximumSize -AutoSize

Read-Host "Cambios revertidos. Reinicia el PC. Enter para cerrar"
