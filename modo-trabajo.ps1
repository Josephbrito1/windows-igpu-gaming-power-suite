$ErrorActionPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$optDir = if ($PSScriptRoot) { $PSScriptRoot } else { "C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram" }
$piplupIcoPath = Join-Path $optDir "piplup-trabajo.ico"
$piplupPngPath = Join-Path $optDir "piplup-preview.png"
$workUrlsLocalPath = Join-Path $optDir "work-urls.local.json"
$workUrlsExamplePath = Join-Path $optDir "work-urls.example.json"

# Unicode escapes (PowerShell 5.1 safe)
$cExclOpen = [char]0x00A1 # inverted !
$cAacute   = [char]0x00E1 # a acute
$cEacute   = [char]0x00E9 # e acute
$cIacute   = [char]0x00ED # i acute
$cOacute   = [char]0x00F3 # o acute
$cUacute   = [char]0x00FA # u acute
$cNtilde   = [char]0x00F1 # n tilde
$cDot      = [char]0x00B7 # middle dot
$cArrow    = [char]0x2192 # right arrow

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, "Local\ModoTrabajoLauncherV2", [ref]$createdNew)
if (-not $createdNew) {
    exit 0
}

try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class RamTrimmerWork {
    [DllImport("psapi.dll", SetLastError = true)]
    public static extern bool EmptyWorkingSet(IntPtr hProcess);
}
"@ -ErrorAction Stop
} catch {}

function Get-FreeRamMB {
    $os = Get-CimInstance Win32_OperatingSystem
    return [math]::Round($os.FreePhysicalMemory / 1024)
}

function Start-IfNotRunning {
    param(
        [string]$ProcessPattern,
        [string[]]$CandidatePaths,
        [switch]$HiddenConsole
    )
    if (Get-Process -Name $ProcessPattern -ErrorAction SilentlyContinue) {
        return
    }
    foreach ($path in $CandidatePaths) {
        if ($path -and (Test-Path $path)) {
            if ($HiddenConsole) {
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $path
                $psi.WorkingDirectory = Split-Path $path -Parent
                $psi.UseShellExecute = $false
                $psi.CreateNoWindow = $true
                $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
                $null = [System.Diagnostics.Process]::Start($psi)
            } else {
                Start-Process $path
            }
            return
        }
    }
}

function New-PiplupFrame {
    param(
        [System.Drawing.Image]$SrcImage,
        [int]$Size = 88,
        [int]$OffsetY = 0,
        [float]$AngleDeg = 0
    )
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

    $drawSz = $Size - 10
    $cx = $Size / 2.0
    $cy = ($Size / 2.0) + $OffsetY
    $g.TranslateTransform($cx, $cy)
    $g.RotateTransform($AngleDeg)
    $g.DrawImage($SrcImage, [float](-$drawSz / 2.0), [float](-$drawSz / 2.0), [float]$drawSz, [float]$drawSz)
    $g.Dispose()
    return $bmp
}

$icoObj = $null
$srcImg = $null
$frames = @()
$form = $null
$animTimer = $null
$closeTimer = $null

try {
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $hour = (Get-Date).Hour
    $greeting = if ($hour -lt 12) {
        "${cExclOpen}Buenos d${cIacute}as, Joseph!"
    } elseif ($hour -lt 19) {
        "${cExclOpen}Buenas tardes, Joseph!"
    } else {
        "${cExclOpen}Buenas noches, Joseph!"
    }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Modo Trabajo ${cDot} Piplup"
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $form.MaximizeBox = $false
    $form.MinimizeBox = $true
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.TopMost = $true
    $form.ClientSize = New-Object System.Drawing.Size(478, 224)
    $form.BackColor = [System.Drawing.Color]::White
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)

    if (Test-Path $piplupIcoPath) {
        try { $icoObj = New-Object System.Drawing.Icon($piplupIcoPath); $form.Icon = $icoObj } catch {}
    }

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::CenterImage
    $pic.Location = New-Object System.Drawing.Point(16, 22)
    $pic.Size = New-Object System.Drawing.Size(88, 88)
    $form.Controls.Add($pic)

    if (Test-Path $piplupPngPath) {
        try {
            $bytes = [System.IO.File]::ReadAllBytes($piplupPngPath)
            $ms = New-Object System.IO.MemoryStream(,$bytes)
            $srcImg = [System.Drawing.Image]::FromStream($ms)
            $frames = @(
                (New-PiplupFrame -SrcImage $srcImg -Size 88 -OffsetY 0 -AngleDeg 0),
                (New-PiplupFrame -SrcImage $srcImg -Size 88 -OffsetY -4 -AngleDeg -6),
                (New-PiplupFrame -SrcImage $srcImg -Size 88 -OffsetY -2 -AngleDeg 6)
            )
            $pic.Image = $frames[0]
        } catch {}
    }

    $lblTitle = New-Object System.Windows.Forms.Label
    $lblTitle.Text = "${greeting} Piplup preparando Modo Trabajo"
    $lblTitle.Location = New-Object System.Drawing.Point(116, 18)
    $lblTitle.Size = New-Object System.Drawing.Size(348, 26)
    $lblTitle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10.5)
    $lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
    $form.Controls.Add($lblTitle)

    $lblStep = New-Object System.Windows.Forms.Label
    $lblStep.Text = "Iniciando limpieza y entorno laboral..."
    $lblStep.Location = New-Object System.Drawing.Point(116, 48)
    $lblStep.Size = New-Object System.Drawing.Size(348, 24)
    $lblStep.ForeColor = [System.Drawing.Color]::FromArgb(14, 116, 144)
    $lblStep.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
    $form.Controls.Add($lblStep)

    $progress = New-Object System.Windows.Forms.ProgressBar
    $progress.Location = New-Object System.Drawing.Point(116, 78)
    $progress.Size = New-Object System.Drawing.Size(342, 14)
    $progress.Minimum = 0
    $progress.Maximum = 100
    $progress.Value = 5
    $form.Controls.Add($progress)

    $lblDetail = New-Object System.Windows.Forms.Label
    $lblDetail.Text = "Protegiendo navegador de trabajo, apps y utilidades..."
    $lblDetail.Location = New-Object System.Drawing.Point(116, 102)
    $lblDetail.Size = New-Object System.Drawing.Size(346, 48)
    $lblDetail.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
    $lblDetail.ForeColor = [System.Drawing.Color]::FromArgb(71, 85, 105)
    $form.Controls.Add($lblDetail)

    $btnOk = New-Object System.Windows.Forms.Button
    $btnOk.Text = "Preparando..."
    $btnOk.Enabled = $false
    $btnOk.Location = New-Object System.Drawing.Point(242, 168)
    $btnOk.Size = New-Object System.Drawing.Size(216, 36)
    $btnOk.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnOk.FlatAppearance.BorderSize = 0
    $btnOk.BackColor = [System.Drawing.Color]::FromArgb(22, 128, 92)
    $btnOk.ForeColor = [System.Drawing.Color]::White
    $btnOk.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
    $btnOk.Add_Click({ $form.Close() })
    $form.Controls.Add($btnOk)
    $form.AcceptButton = $btnOk
    $form.CancelButton = $btnOk

    $script:AnimSeq = @(0, 1, 0, 2)
    $script:AnimIdx = 0
    if ($frames.Count -eq 3) {
        $animTimer = New-Object System.Windows.Forms.Timer
        $animTimer.Interval = 190
        $animTimer.Add_Tick({
            $script:AnimIdx = ($script:AnimIdx + 1) % $script:AnimSeq.Count
            $pic.Image = $frames[$script:AnimSeq[$script:AnimIdx]]
        })
    }

    $script:RemainingSec = 4
    $closeTimer = New-Object System.Windows.Forms.Timer
    $closeTimer.Interval = 1000
    $closeTimer.Add_Tick({
        $script:RemainingSec--
        if ($script:RemainingSec -le 0) {
            $closeTimer.Stop()
            $form.Close()
        } else {
            $btnOk.Text = "${cExclOpen}A trabajar! ($($script:RemainingSec)s)"
        }
    })

    $setStage = {
        param([int]$Pct, [string]$Text)
        $progress.Value = $Pct
        $lblStep.Text = $Text
        [System.Windows.Forms.Application]::DoEvents()
    }

    $form.Add_Shown({
        $form.Activate()
        $form.BringToFront()
        if ($animTimer) { $animTimer.Start() }
        [System.Windows.Forms.Application]::DoEvents()

        $freeBefore = Get-FreeRamMB

        # 1. Sincronizar plan Balanced normal y Modo Apagon + cerrar residuos de juego
        & $setStage 20 "1/5 Cerrando residuos de juego y ajustando plan..."
        if ([string][System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus -eq 'Online') {
            $null = powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e
            $apagonScript = Join-Path (Split-Path $optDir -Parent) 'modo-apagon\ModoApagon.ps1'
            if (-not (Test-Path $apagonScript)) {
                $apagonScript = Join-Path $optDir 'modo-apagon\ModoApagon.ps1'
            }
            if (Test-Path $apagonScript) {
                & $apagonScript -Action OnPowerChange
            }
        }

        Stop-Process -Name 'fh4-guardian' -Force -ErrorAction SilentlyContinue
        $fh4 = Get-Process -Name 'ForzaHorizon4' -ErrorAction SilentlyContinue
        if ($fh4) {
            foreach ($p in $fh4) {
                if ($p.MainWindowHandle -ne [IntPtr]::Zero) { [void]$p.CloseMainWindow() }
            }
            for ($s = 0; $s -lt 10; $s++) {
                Start-Sleep -Milliseconds 500
                [System.Windows.Forms.Application]::DoEvents()
                if (-not (Get-Process -Name 'ForzaHorizon4' -ErrorAction SilentlyContinue)) { break }
            }
            Get-Process -Name 'ForzaHorizon4' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        }

        $steamExe = "C:\Program Files (x86)\Steam\steam.exe"
        if (Get-Process -Name 'steam' -ErrorAction SilentlyContinue) {
            if (Test-Path $steamExe) { & $steamExe -shutdown }
            for ($i = 0; $i -lt 12; $i++) {
                Start-Sleep -Milliseconds 500
                [System.Windows.Forms.Application]::DoEvents()
                if (-not (Get-Process -Name 'steam' -ErrorAction SilentlyContinue)) { break }
            }
            Get-Process -Name 'steam','steamwebhelper' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        }
        Get-Process -Name 'EpicGamesLauncher','Counterz','Claude','cowork-svc' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

        # 2. Limpiar temporales desbloqueados (nunca D3DSCache ni ShaderCache)
        & $setStage 40 "2/5 Limpiando archivos temporales..."
        if ($env:TEMP -and (Test-Path $env:TEMP)) {
            Get-ChildItem $env:TEMP -Force -ErrorAction SilentlyContinue | ForEach-Object {
                if ($_.Name -notmatch 'D3DSCache|ShaderCache') {
                    try { Remove-Item $_.FullName -Recurse -Force -ErrorAction Stop } catch {}
                }
            }
        }

        # 3. Recorte dirigido unicamente a procesos pesados no esenciales
        & $setStage 60 "3/5 Liberando RAM en procesos secundarios..."
        $targetTrim = @(
            'steamwebhelper', 'msedgewebview2', 'SearchHost', 'StartMenuExperienceHost',
            'WidgetService', 'WhatsApp.Root', 'CrossDeviceResume', 'PhoneExperienceHost', 'LockApp'
        )
        foreach ($procName in $targetTrim) {
            Get-Process -Name $procName -ErrorAction SilentlyContinue | ForEach-Object {
                try {
                    if ($_.Handle -ne [IntPtr]::Zero) {
                        [void][RamTrimmerWork]::EmptyWorkingSet($_.Handle)
                    }
                } catch {}
            }
        }
        [System.GC]::Collect()

        # 4. Abrir herramientas de trabajo (PowerToys, NetBird, ODB-Client sin consola y LogCounter)
        & $setStage 80 "4/5 Abriendo herramientas de trabajo..."
        Start-IfNotRunning -ProcessPattern 'PowerToys*' -CandidatePaths @(
            "$env:LOCALAPPDATA\PowerToys\PowerToys.exe",
            "C:\Program Files\PowerToys\PowerToys.exe"
        )
        Start-IfNotRunning -ProcessPattern 'netbird-ui' -CandidatePaths @(
            "C:\Program Files\Netbird\netbird-ui.exe"
        )
        Start-IfNotRunning -ProcessPattern 'ODB-Client' -CandidatePaths @(
            "C:\Program Files\ODB-Client\ODB-Client.exe",
            "$env:LOCALAPPDATA\Programs\ODB-Client\ODB-Client.exe"
        ) -HiddenConsole
        Start-IfNotRunning -ProcessPattern 'LogCounter' -CandidatePaths @(
            "C:\Users\Josep\.gemini\antigravity\scratch\log-counter\LogCounter.exe"
        )
        [System.Windows.Forms.Application]::DoEvents()

        # 5. Abrir Brave Work (Profile 4) SOLO si Brave no esta abierto
        & $setStage 95 "5/5 Verificando Brave Work y entorno..."
        $braveAlreadyOpen = [bool](Get-Process -Name 'brave' -ErrorAction SilentlyContinue)
        if (-not $braveAlreadyOpen) {
            $bravePaths = @(
                "C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe",
                "C:\Program Files (x86)\BraveSoftware\Brave-Browser\Application\brave.exe",
                "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe"
            )
            $braveExe = $bravePaths | Where-Object { Test-Path $_ } | Select-Object -First 1
            if ($braveExe) {
                $workUrls = @("https://mail.google.com/mail/u/0/#inbox")
                $cfgFile = if (Test-Path $workUrlsLocalPath) { $workUrlsLocalPath } elseif (Test-Path $workUrlsExamplePath) { $workUrlsExamplePath } else { $null }
                if ($cfgFile) {
                    try {
                        $parsedUrls = (Get-Content -Path $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json).urls
                        if ($parsedUrls -and $parsedUrls.Count -gt 0) {
                            $workUrls = @($parsedUrls)
                        }
                    } catch {}
                }
                $quotedUrls = ($workUrls | ForEach-Object { '"' + $_ + '"' }) -join ' '
                $workArgs = '--profile-directory="Profile 4" ' + $quotedUrls
                Start-Process -FilePath $braveExe -ArgumentList $workArgs
            }
        }

        Start-Sleep -Milliseconds 500
        $freeAfter = Get-FreeRamMB
        $braveNote = if ($braveAlreadyOpen) {
            "Brave Work ya abierto (protegido sin duplicar pesta${cNtilde}as)."
        } else {
            "Entorno Work abierto (pesta${cNtilde}as desde work-urls.local.json)."
        }

        $progress.Value = 100
        $lblTitle.Text = "${greeting} ${cExclOpen}Modo Trabajo listo!"
        $lblStep.Text = "RAM libre: $freeBefore MB ${cArrow} $freeAfter MB  ${cDot}  LogCounter activo"
        $lblStep.ForeColor = [System.Drawing.Color]::FromArgb(22, 128, 92)
        $lblDetail.Text = "${braveNote}$([Environment]::NewLine)Esta ventana se cierra sola en 4 s (0 MB de consumo trabajando)."
        $btnOk.Text = "${cExclOpen}A trabajar! ($($script:RemainingSec)s)"
        $btnOk.Enabled = $true
        $btnOk.Focus()
        $closeTimer.Start()
    })

    $null = $form.ShowDialog()
} finally {
    if ($animTimer) { try { $animTimer.Stop(); $animTimer.Dispose() } catch {} }
    if ($closeTimer) { try { $closeTimer.Stop(); $closeTimer.Dispose() } catch {} }
    if ($form) { try { $form.Dispose() } catch {} }
    foreach ($f in $frames) { if ($f) { try { $f.Dispose() } catch {} } }
    if ($srcImg) { try { $srcImg.Dispose() } catch {} }
    if ($icoObj) { try { $icoObj.Dispose() } catch {} }
    if ($mutex) {
        try { $mutex.ReleaseMutex() } catch {}
        $mutex.Dispose()
    }
}
