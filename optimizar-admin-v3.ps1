$ErrorActionPreference = 'Continue'

# 1. Revertir DisablePagingExecutive a 0 (permite paginar drivers/kernel frios en 8 GB RAM)
$mmPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
if (Test-Path $mmPath) {
    Set-ItemProperty -Path $mmPath -Name 'DisablePagingExecutive' -Value 0 -Type DWord
}

# 2. Asegurar excepciones explicitas de pestanas en Brave desde work-urls.local.json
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

# 3. Apagar servicio en segundo plano de Claude (CoworkVMServiceStore + vmcompute ocioso) y pasarlo a Manual
& sc.exe stop CoworkVMServiceStore | Out-Null
Get-Process -Name 'Claude','cowork-svc' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

$coworkReg = 'HKLM:\SYSTEM\CurrentControlSet\Services\CoworkVMServiceStore'
if (Test-Path $coworkReg) {
    Set-ItemProperty -Path $coworkReg -Name 'Start' -Value 3 -Type DWord -ErrorAction SilentlyContinue
}

# Si CoworkVM era lo unico usando Hyper-V Host Compute Service (vmcompute), detenerlo para liberar RAM
$vmc = Get-Service -Name 'vmcompute' -ErrorAction SilentlyContinue
if ($vmc -and $vmc.Status -eq 'Running') {
    Stop-Service -Name 'vmcompute' -Force -ErrorAction SilentlyContinue
}
