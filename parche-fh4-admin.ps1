$ErrorActionPreference = 'Continue'
Write-Host "=== Parche de Red Xbox Live / Teredo para Forza Horizon 4 ===" -ForegroundColor Cyan

# 1. Reactivar Teredo para sesiones LobbySession de Xbox Live
Write-Host "`n[1/3] Configurando Teredo..." -ForegroundColor Yellow
netsh interface teredo set state type=enterpriseclient
netsh interface teredo set state servername=win1910.ipv6.microsoft.com

# 2. Activar e iniciar servicios esenciales de Xbox Live e IP Helper
Write-Host "`n[2/3] Activando servicios de red Xbox Live..." -ForegroundColor Yellow
$xboxServices = @('iphlpsvc', 'XblAuthManager', 'XblGameSave', 'XboxNetApiSvc')
foreach ($svcName in $xboxServices) {
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($svc) {
        try {
            Set-Service -Name $svcName -StartupType Automatic -ErrorAction Stop
            if ($svc.Status -ne 'Running') {
                Start-Service -Name $svcName -ErrorAction Stop
            }
            Write-Host "  [OK] $svcName -> Automatic / Running" -ForegroundColor Green
        } catch {
            Write-Warning "  [!] Error con $svcName : $_"
        }
    }
}

# 3. Limpiar cache DNS
Write-Host "`n[3/3] Limpiando cache DNS..." -ForegroundColor Yellow
ipconfig /flushdns | Out-Null

Write-Host "`n--- Estado Teredo ---" -ForegroundColor Cyan
netsh interface teredo show state

Write-Host "`n--- Estado Servicios Xbox Live ---" -ForegroundColor Cyan
Get-Service -Name $xboxServices -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType -AutoSize

Read-Host "Parche FH4 aplicado. Ya puedes probar Modo Juego. Enter para cerrar"
