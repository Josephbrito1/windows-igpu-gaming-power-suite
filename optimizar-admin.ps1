$ErrorActionPreference = 'Continue'
Write-Host "=== Optimizando memoria y servicios (Admin) ===" -ForegroundColor Cyan

# 1. Reactivar SysMain (necesario para compresion de memoria)
try {
    Set-Service SysMain -StartupType Automatic
    Start-Service SysMain
    Write-Host "[OK] SysMain activado." -ForegroundColor Green
} catch {
    Write-Warning "Error al activar SysMain: $_"
}

# 2. Habilitar compresion de memoria y combinacion de paginas
try {
    Enable-MMAgent -MemoryCompression
    Write-Host "[OK] MemoryCompression habilitado." -ForegroundColor Green
} catch {
    Write-Warning "Error en MemoryCompression: $_"
}

try {
    Enable-MMAgent -PageCombining
    Write-Host "[OK] PageCombining habilitado." -ForegroundColor Green
} catch {
    Write-Warning "Error en PageCombining (puede no aplicar en esta edicion): $_"
}

# 3. Ampliar archivo de paginacion (16 GB inicial - 32 GB maximo)
try {
    $cs = Get-CimInstance Win32_ComputerSystem
    if ($cs.AutomaticManagedPagefile) {
        Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $false }
    }
    $pf = Get-CimInstance Win32_PageFileSetting | Where-Object { $_.Name -ieq 'C:\pagefile.sys' }
    if ($pf) {
        Set-CimInstance -InputObject $pf -Property @{ InitialSize = 16384; MaximumSize = 32768 }
        Write-Host "[OK] Pagefile ajustado a 16384 - 32768 MB." -ForegroundColor Green
    } else {
        Write-Warning "No se encontro Win32_PageFileSetting para C:\pagefile.sys"
    }
} catch {
    Write-Warning "Error al ajustar Pagefile: $_"
}

# 4. Desactivar OfferUpdater (HP Select Perks) del inicio
try {
    $hklmRun = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
    $disabled = [byte[]](3,0,0,0,0,0,0,0,0,0,0,0)
    if (Test-Path $hklmRun) {
        Set-ItemProperty -Path $hklmRun -Name 'OfferUpdater' -Value $disabled -Type Binary
        Write-Host "[OK] OfferUpdater desactivado en inicio." -ForegroundColor Green
    }
} catch {
    Write-Warning "Error al desactivar OfferUpdater: $_"
}

Write-Host "`n--- Estado actual ---" -ForegroundColor Cyan
Get-Service SysMain | Format-Table Name, Status, StartType -AutoSize
try { Get-MMAgent | Format-List MemoryCompression, PageCombining, ApplicationLaunchPrefetching } catch {}
Get-CimInstance Win32_PageFileSetting | Format-Table Name, InitialSize, MaximumSize -AutoSize

Read-Host "Listo, reinicia el PC. Enter para cerrar"
