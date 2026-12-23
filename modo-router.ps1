param(
    [switch]$SelfTest
)

$ErrorActionPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$optDir = if ($PSScriptRoot) { $PSScriptRoot } else { 'C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram' }
$vaultScript = Join-Path $optDir 'RouterVault.ps1'
$mewPngPath  = Join-Path $optDir 'mew-preview.png'
$m2PngPath   = Join-Path $optDir 'mewtwo-preview.png'
$icoPath     = Join-Path $optDir 'mew-mewtwo-router.ico'

# Unicode escapes (100% ASCII-safe in PowerShell 5.1)
$cQOpen    = [char]0x00BF # inverted ?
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
$mutex = New-Object System.Threading.Mutex($true, 'Local\ModoRouterLauncherV5', [ref]$createdNew)
if (-not $createdNew) {
    if (-not $SelfTest) {
        try {
            $ws = New-Object -ComObject WScript.Shell
            [void]$ws.Popup("Modo Router ya est${cAacute} abierto.", 3, 'Modo Router', 64)
        } catch {}
    }
    exit 0
}

function Show-TopRightToast {
    param([string]$Text, [int]$DurationMs = 7000)
    $toast = New-Object System.Windows.Forms.Form
    $toast.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $toast.ShowInTaskbar = $false
    $toast.TopMost = $true
    $toast.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $toast.Size = New-Object System.Drawing.Size(390, 68)
    $toast.BackColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $toast.Location = New-Object System.Drawing.Point(($wa.Right - 406), ($wa.Top + 16))

    $bar = New-Object System.Windows.Forms.Panel
    $bar.Dock = [System.Windows.Forms.DockStyle]::Left
    $bar.Width = 6
    $bar.BackColor = [System.Drawing.Color]::FromArgb(16, 185, 129)
    $toast.Controls.Add($bar)

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $Text
    $lbl.Location = New-Object System.Drawing.Point(16, 10)
    $lbl.Size = New-Object System.Drawing.Size(362, 48)
    $lbl.ForeColor = [System.Drawing.Color]::White
    $lbl.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.2)
    $lbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $toast.Controls.Add($lbl)

    $t = New-Object System.Windows.Forms.Timer
    $t.Interval = $DurationMs
    $t.Add_Tick({ $t.Stop(); $toast.Close() })
    $toast.Add_Shown({ $t.Start() })
    $toast.Add_Click({ $t.Stop(); $toast.Close() })
    $lbl.Add_Click({ $t.Stop(); $toast.Close() })
    try {
        [void]$toast.ShowDialog()
    } finally {
        $t.Stop()
        $t.Dispose()
        $toast.Dispose()
    }
}

function New-PsychicFrame {
    param(
        [System.Drawing.Image]$SrcImage,
        [int]$Size = 92,
        [float]$OffsetY = 0,
        [float]$AngleDeg = 0,
        [float]$ScaleX = 1.0,
        [float]$ScaleY = 1.0,
        [int]$Step = 0,
        [string]$Theme = 'Mew'
    )
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

        $shadowColor = if ($Theme -eq 'Mew') {
            [System.Drawing.Color]::FromArgb(38, 244, 114, 182)
        } else {
            [System.Drawing.Color]::FromArgb(42, 126, 34, 206)
        }
        $orbColor = if ($Theme -eq 'Mew') {
            [System.Drawing.Color]::FromArgb(220, 244, 114, 182)
        } else {
            [System.Drawing.Color]::FromArgb(220, 168, 85, 247)
        }
        $sparkColor = if ($Theme -eq 'Mew') {
            [System.Drawing.Color]::FromArgb(230, 253, 164, 175)
        } else {
            [System.Drawing.Color]::FromArgb(230, 192, 132, 252)
        }

        $sf = [math]::Max(0.70, 1.0 + ($OffsetY * 0.035))
        $sw = [float](48.0 * $sf)
        $sh = [float](8.0 * $sf)
        $sBrush = New-Object System.Drawing.SolidBrush($shadowColor)
        try {
            $g.FillEllipse($sBrush, [float](($Size - $sw) / 2.0), [float]($Size - 11.0), $sw, $sh)
        } finally {
            $sBrush.Dispose()
        }

        $drawSz = [float]($Size - 16)
        $state = $g.Save()
        $g.TranslateTransform([float]($Size / 2.0), [float]($Size / 2.0 + $OffsetY))
        $g.RotateTransform($AngleDeg)
        $g.ScaleTransform($ScaleX, $ScaleY)
        $g.DrawImage($SrcImage, [float](-$drawSz / 2.0), [float](-$drawSz / 2.0), $drawSz, $drawSz)
        $g.Restore($state)

        $oBrush = New-Object System.Drawing.SolidBrush($orbColor)
        $spBrush = New-Object System.Drawing.SolidBrush($sparkColor)
        try {
            if ($Theme -eq 'Mew') {
                $oy1 = [float](28 - ($Step * 3.0))
                $ox1 = [float](8 + (($Step % 2) * 2))
                $g.FillRectangle($oBrush, $ox1, $oy1, 4, 4)
                $oy2 = [float](40 - (($Step + 2) % 6) * 2.8)
                $g.FillRectangle($spBrush, [float]($Size - 13), $oy2, 5, 5)
            } else {
                $oy1 = [float](56 - ($Step * 5.0))
                $ox1 = [float](10 + (($Step % 3) * 2))
                $g.FillEllipse($oBrush, $ox1, $oy1, 6, 6)
                $oy2 = [float](62 - (($Step + 3) % 6) * 5.2)
                $g.FillEllipse($spBrush, [float]($Size - 16), $oy2, 5, 5)
            }
        } finally {
            $oBrush.Dispose()
            $spBrush.Dispose()
        }
    } finally {
        $g.Dispose()
    }
    return $bmp
}

function Load-PsychicFrames {
    param([string]$PngPath, [string]$Theme)
    $arr = @()
    if (-not (Test-Path $PngPath)) { return $arr }
    $ms = $null
    $src = $null
    try {
        $bytes = [System.IO.File]::ReadAllBytes($PngPath)
        $ms = New-Object System.IO.MemoryStream(,$bytes)
        $src = [System.Drawing.Image]::FromStream($ms)
        if ($Theme -eq 'Mew') {
            $arr = @(
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY 0  -AngleDeg 0  -ScaleX 1.00 -ScaleY 1.00 -Step 0 -Theme 'Mew'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -3 -AngleDeg -4 -ScaleX 0.99 -ScaleY 1.02 -Step 1 -Theme 'Mew'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -7 -AngleDeg -6 -ScaleX 0.98 -ScaleY 1.03 -Step 2 -Theme 'Mew'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -4 -AngleDeg 2  -ScaleX 1.01 -ScaleY 0.99 -Step 3 -Theme 'Mew'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -1 -AngleDeg 6  -ScaleX 1.02 -ScaleY 0.98 -Step 4 -Theme 'Mew'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -3 -AngleDeg 3  -ScaleX 1.00 -ScaleY 1.01 -Step 5 -Theme 'Mew')
            )
        } else {
            $arr = @(
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY 0  -AngleDeg 0  -ScaleX 1.00 -ScaleY 1.00 -Step 0 -Theme 'Mewtwo'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -2 -AngleDeg 1  -ScaleX 1.00 -ScaleY 1.01 -Step 1 -Theme 'Mewtwo'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -5 -AngleDeg 2  -ScaleX 1.01 -ScaleY 1.02 -Step 2 -Theme 'Mewtwo'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -4 -AngleDeg 0  -ScaleX 1.01 -ScaleY 1.01 -Step 3 -Theme 'Mewtwo'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -2 -AngleDeg -1 -ScaleX 1.00 -ScaleY 1.00 -Step 4 -Theme 'Mewtwo'),
                (New-PsychicFrame -SrcImage $src -Size 92 -OffsetY -1 -AngleDeg -1 -ScaleX 0.99 -ScaleY 1.00 -Step 5 -Theme 'Mewtwo')
            )
        }
    } catch {} finally {
        if ($src) { try { $src.Dispose() } catch {} }
        if ($ms) { try { $ms.Dispose() } catch {} }
    }
    return $arr
}

function Show-QuickLoginHelper {
    param(
        [string]$VaultPath,
        [int]$DurationMs = 75000,
        [switch]$TestMode
    )
    $helper = New-Object System.Windows.Forms.Form
    $helper.Text = 'Login Router'
    $helper.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $helper.ShowInTaskbar = $false
    $helper.TopMost = $true
    $helper.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $helper.Size = New-Object System.Drawing.Size(376, 84)
    $helper.BackColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $helper.Location = New-Object System.Drawing.Point(($wa.Right - 392), ($wa.Top + 16))

    $bar = New-Object System.Windows.Forms.Panel
    $bar.Dock = [System.Windows.Forms.DockStyle]::Left
    $bar.Width = 5
    $bar.BackColor = [System.Drawing.Color]::FromArgb(16, 185, 129)
    $helper.Controls.Add($bar)

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = "Abre 'Modo Router' a la izq. | Clave lista (Ctrl+V)"
    $lbl.Location = New-Object System.Drawing.Point(14, 8)
    $lbl.Size = New-Object System.Drawing.Size(320, 22)
    $lbl.ForeColor = [System.Drawing.Color]::FromArgb(167, 243, 208)
    $lbl.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.3)
    $helper.Controls.Add($lbl)

    $btnX = New-Object System.Windows.Forms.Button
    $btnX.Text = 'X'
    $btnX.Location = New-Object System.Drawing.Point(342, 6)
    $btnX.Size = New-Object System.Drawing.Size(26, 22)
    $btnX.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnX.FlatAppearance.BorderSize = 0
    $btnX.BackColor = [System.Drawing.Color]::FromArgb(51, 65, 85)
    $btnX.ForeColor = [System.Drawing.Color]::White
    $btnX.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.0)
    $helper.Controls.Add($btnX)

    $btnUser = New-Object System.Windows.Forms.Button
    $btnUser.Text = '1. Copiar Usuario'
    $btnUser.Location = New-Object System.Drawing.Point(14, 38)
    $btnUser.Size = New-Object System.Drawing.Size(166, 32)
    $btnUser.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnUser.FlatAppearance.BorderSize = 0
    $btnUser.BackColor = [System.Drawing.Color]::FromArgb(30, 64, 175)
    $btnUser.ForeColor = [System.Drawing.Color]::White
    $btnUser.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.8)
    $helper.Controls.Add($btnUser)

    $btnPass = New-Object System.Windows.Forms.Button
    $btnPass.Text = '2. Copiar Clave'
    $btnPass.Location = New-Object System.Drawing.Point(190, 38)
    $btnPass.Size = New-Object System.Drawing.Size(172, 32)
    $btnPass.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnPass.FlatAppearance.BorderSize = 0
    $btnPass.BackColor = [System.Drawing.Color]::FromArgb(5, 150, 105)
    $btnPass.ForeColor = [System.Drawing.Color]::White
    $btnPass.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.8)
    $helper.Controls.Add($btnPass)

    $script:HelperTimer = New-Object System.Windows.Forms.Timer
    $script:HelperTimer.Interval = if ($TestMode) { 120 } else { $DurationMs }
    $script:HelperTimer.Add_Tick({
        try {
            if ($script:HelperTimer) { $script:HelperTimer.Stop() }
            if ($helper -and -not $helper.IsDisposed) { $helper.Close() }
        } catch {}
    })
    $btnX.Add_Click({
        try {
            if ($script:HelperTimer) { $script:HelperTimer.Stop() }
            $helper.Close()
        } catch {}
    })
    $btnUser.Add_Click({
        try {
            $ru = & $VaultPath -Action StageUser30s -InteractiveUiProof
            if ($ru -match 'USER_STAGED_30S') {
                $lbl.Text = "Usuario copiado (30 s) -> pega y pulsa 2"
            }
        } catch {
            $lbl.Text = "No se pudo copiar usuario"
        }
    })
    $btnPass.Add_Click({
        try {
            $rp = & $VaultPath -Action StagePass90s -InteractiveUiProof
            if ($rp -match 'PASS_STAGED_90S') {
                $lbl.Text = "Clave copiada (90 s) -> pega con Ctrl+V"
            }
        } catch {
            $lbl.Text = "No se pudo copiar clave"
        }
    })
    $helper.Add_Shown({ if ($script:HelperTimer) { $script:HelperTimer.Start() } })
    try {
        [void]$helper.ShowDialog()
        return $true
    } finally {
        if ($script:HelperTimer) { try { $script:HelperTimer.Stop(); $script:HelperTimer.Dispose() } catch {}; $script:HelperTimer = $null }
        $helper.Dispose()
    }
}

function Invoke-RouterModeSelection {
    param([string]$ChosenMode)
    # A. Local Windows download limiter (no admin required)
    $dlMsg = ''
    if ($ChosenMode -eq 'UltraLigero') {
        $null = & netsh.exe wlan set profileparameter name="Friday" cost=Fixed 2>$null
        $dlMsg = "Descargas autom${cAacute}ticas en Windows limitadas (Friday = uso medido)."
    } else {
        $null = & netsh.exe wlan set profileparameter name="Friday" cost=Unrestricted 2>$null
        $dlMsg = "Descargas en Windows restauradas (Friday = sin l${cIacute}mite)."
    }

    # B. Mint one-time cryptographic ticket tied to human click and router MAC
    $ticketId = ''
    try {
        $ticketId = (& $vaultScript -Action MintTicket -Mode $ChosenMode -InteractiveUiProof | Select-Object -Last 1).Trim()
    } catch {
        return [PSCustomObject]@{ Ok = $false; Error = $_.Exception.Message; DlMsg = $dlMsg }
    }
    if ($ticketId -notmatch '^[A-F0-9]{32}$') {
        return [PSCustomObject]@{ Ok = $false; Error = "Ticket rechazado: $ticketId"; DlMsg = $dlMsg }
    }

    # C. Build clean prompt (zero credentials inside prompt) and dispatch via Gemini Helium (Low)
    $triggerPrompt = "/modo-router $ChosenMode [Ticket:$ticketId]"
    $sentDirect = $false
    $passStaged = $false
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    if ($env:ANTIGRAVITY_LS_ADDRESS -and $env:ANTIGRAVITY_AGENTAPI_EXE -and (Test-Path $env:ANTIGRAVITY_AGENTAPI_EXE)) {
        try {
            $null = & $env:ANTIGRAVITY_AGENTAPI_EXE agentapi new-conversation --model=gemini-helium-low "--title=Modo Router: $ChosenMode" $triggerPrompt
            if ($LASTEXITCODE -eq 0) { $sentDirect = $true }
        } catch {}
    } else {
        $agExe = "$env:LOCALAPPDATA\Programs\antigravity\Antigravity.exe"
        $wasClosed = -not [bool](Get-Process -Name 'Antigravity' -ErrorAction SilentlyContinue)
        if ($wasClosed -and (Test-Path $agExe)) {
            try { Start-Process -FilePath $agExe } catch {}
        }
        $maxWaitSteps = if ($wasClosed) { 100 } else { 25 }
        $openedHubUri = $false
        $vaultDir = Join-Path $env:LOCALAPPDATA 'ModoRouterVault'
        if (Test-Path $vaultDir) {
            $reqTmp = Join-Path $vaultDir 'dispatch-request.tmp'
            $reqFile = Join-Path $vaultDir 'dispatch-request.json'
            $ackFile = Join-Path $vaultDir 'dispatch-ack.json'
            try {
                if (Test-Path $ackFile) { Remove-Item -Path $ackFile -Force -ErrorAction SilentlyContinue }
                $reqJson = [PSCustomObject]@{
                    ticketId = $ticketId
                    mode = $ChosenMode
                    createdUtcTicks = [DateTime]::UtcNow.Ticks
                } | ConvertTo-Json -Compress
                [System.IO.File]::WriteAllText($reqTmp, $reqJson, $utf8NoBom)
                Move-Item -Path $reqTmp -Destination $reqFile -Force
                for ($i = 0; $i -lt $maxWaitSteps; $i++) {
                    if ($wasClosed -and -not $openedHubUri -and $i -eq 15) {
                        $openedHubUri = $true
                        try { Start-Process "antigravity://open" } catch {}
                    }
                    Start-Sleep -Milliseconds 200
                    [System.Windows.Forms.Application]::DoEvents()
                    if (Test-Path $ackFile) {
                        $ack = [System.IO.File]::ReadAllText($ackFile, $utf8NoBom) | ConvertFrom-Json
                        if ($ack -and [string]$ack.ticketId -eq $ticketId -and [bool]$ack.ok) {
                            $sentDirect = $true
                        }
                        Remove-Item -Path $ackFile -Force -ErrorAction SilentlyContinue
                        break
                    }
                }
                if (-not $sentDirect -and (Test-Path $reqFile)) {
                    Remove-Item -Path $reqFile -Force -ErrorAction SilentlyContinue
                }
            } catch {}
        }
        if ($sentDirect -and -not $openedHubUri) {
            try { Start-Process "antigravity://open" } catch {}
        }
    }
    if ($sentDirect) {
        try {
            $rp = & $vaultScript -Action StagePass90s -InteractiveUiProof
            if ($rp -match 'PASS_STAGED_90S') { $passStaged = $true }
        } catch {}
    } else {
        try { Set-Clipboard -Value $triggerPrompt } catch {}
    }

    return [PSCustomObject]@{
        Ok = $true
        Mode = $ChosenMode
        TicketId = $ticketId
        TriggerPrompt = $triggerPrompt
        SentDirect = $sentDirect
        PassStaged = $passStaged
        DlMsg = $dlMsg
    }
}

function Show-MewMewtwoWindow {
    param([switch]$SelfTestMode)

    [System.Windows.Forms.Application]::EnableVisualStyles()
    $hour = (Get-Date).Hour
    $greeting = if ($hour -lt 12) {
        "${cExclOpen}Buenos d${cIacute}as, Joseph!"
    } elseif ($hour -lt 19) {
        "${cExclOpen}Buenas tardes, Joseph!"
    } else {
        "${cExclOpen}Buenas noches, Joseph!"
    }

    $msgDefault = "Mew y Mewtwo protegen tu router Nokia G-0126G-A. Elige cu${cAacute}nta energ${cIacute}a o velocidad necesitas ahora."
    $msgUltra   = "Mew apaga 5 GHz y el Wi-Fi 6 (el '6' del m${cOacute}vil), baja 2.4 GHz a 25% (~4.8 W) y frena descargas de fondo en Windows."
    $msgMedio   = "Equilibrio ideal (~5.2 W): 5 GHz apagado, 2.4 GHz al 50% con Wi-Fi 6 activo (vuelve el '6' a tu tel${cEacute}fono) y descargas normales."
    $msgFast    = "${cExclOpen}Mewtwo libera el 100% de velocidad! Activa 5 GHz (160 MHz Wi-Fi 6) + 2.4 GHz al 100% con MU-MIMO y descargas sin l${cIacute}mite."
    $msgMewHi   = "${cExclOpen}Mew! ${cExclOpen}Listo para ahorrar cada vatio en los apagones, Joseph!"
    $msgM2Hi    = "Mewtwo listo. Cuando quieras fibra total a 160 MHz, solo pulsa Ultra R${cAacute}pido."

    $mewFrames = @()
    $m2Frames  = @()
    $icoObj    = $null
    $form      = $null
    $animTimer = $null
    $testTimer = $null
    $script:AutoCloseTimer = $null
    $script:SkipFocusOnClose = [bool]$SelfTestMode

    $script:ReadyMode = $false
    $script:CurrentTrigger = ''
    $script:ShowToastAfterClose = $false
    $script:ShowLoginHelperAfterClose = $false

    $script:SelfTestStats = [PSCustomObject]@{
        MewFrames = 0
        MewtwoFrames = 0
        MewClicked = $false
        MewtwoClicked = $false
        Ticks = 0
        ControlsOk = $false
        AutoCloseFired = $false
    }

    try {
        $mewFrames = Load-PsychicFrames -PngPath $mewPngPath -Theme 'Mew'
        $m2Frames  = Load-PsychicFrames -PngPath $m2PngPath -Theme 'Mewtwo'
        $script:SelfTestStats.MewFrames = $mewFrames.Count
        $script:SelfTestStats.MewtwoFrames = $m2Frames.Count

        $form = New-Object System.Windows.Forms.Form
        $form.Text = "Modo Router v5 ${cDot} Mew & Mewtwo"
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.TopMost = $true
        $form.ClientSize = New-Object System.Drawing.Size(556, 356)
        $form.BackColor = [System.Drawing.Color]::White
        $form.Font = New-Object System.Drawing.Font('Segoe UI', 9.2)

        if (Test-Path $icoPath) {
            try { $icoObj = New-Object System.Drawing.Icon($icoPath); $form.Icon = $icoObj } catch {}
        }

        $picMew = New-Object System.Windows.Forms.PictureBox
        $picMew.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::CenterImage
        $picMew.Location = New-Object System.Drawing.Point(14, 16)
        $picMew.Size = New-Object System.Drawing.Size(92, 92)
        $picMew.Cursor = [System.Windows.Forms.Cursors]::Hand
        if ($mewFrames.Count -gt 0) { $picMew.Image = $mewFrames[0] }
        $form.Controls.Add($picMew)

        $picM2 = New-Object System.Windows.Forms.PictureBox
        $picM2.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::CenterImage
        $picM2.Location = New-Object System.Drawing.Point(450, 16)
        $picM2.Size = New-Object System.Drawing.Size(92, 92)
        $picM2.Cursor = [System.Windows.Forms.Cursors]::Hand
        if ($m2Frames.Count -gt 0) { $picM2.Image = $m2Frames[0] }
        $form.Controls.Add($picM2)

        $lblTitle = New-Object System.Windows.Forms.Label
        $lblTitle.Text = "${greeting} ${cQOpen}Qu${cEacute} poder necesita tu router?"
        $lblTitle.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
        $lblTitle.Location = New-Object System.Drawing.Point(108, 16)
        $lblTitle.Size = New-Object System.Drawing.Size(340, 26)
        $lblTitle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10.8)
        $lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
        $form.Controls.Add($lblTitle)

        $pnlBubble = New-Object System.Windows.Forms.Panel
        $pnlBubble.Location = New-Object System.Drawing.Point(112, 46)
        $pnlBubble.Size = New-Object System.Drawing.Size(332, 62)
        $pnlBubble.BackColor = [System.Drawing.Color]::FromArgb(245, 243, 255)
        $pnlBubble.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $form.Controls.Add($pnlBubble)

        $lblBubble = New-Object System.Windows.Forms.Label
        $lblBubble.Text = $msgDefault
        $lblBubble.Location = New-Object System.Drawing.Point(8, 6)
        $lblBubble.Size = New-Object System.Drawing.Size(314, 50)
        $lblBubble.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.3)
        $lblBubble.ForeColor = [System.Drawing.Color]::FromArgb(88, 28, 135)
        $pnlBubble.Controls.Add($lblBubble)

        # Selection panel controls
        $pnlSelect = New-Object System.Windows.Forms.Panel
        $pnlSelect.Location = New-Object System.Drawing.Point(0, 120)
        $pnlSelect.Size = New-Object System.Drawing.Size(556, 170)
        $form.Controls.Add($pnlSelect)

        $btnUltra = New-Object System.Windows.Forms.Button
        $btnUltra.Text = "1. Ultra Ligero ${cDot} Apag${cOacute}n (25% TX ${cDot} Sin Wi-Fi 6 + L${cIacute}mite Descargas)"
        $btnUltra.Location = New-Object System.Drawing.Point(24, 8)
        $btnUltra.Size = New-Object System.Drawing.Size(508, 44)
        $btnUltra.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnUltra.FlatAppearance.BorderSize = 0
        $btnUltra.BackColor = [System.Drawing.Color]::FromArgb(219, 39, 119)
        $btnUltra.ForeColor = [System.Drawing.Color]::White
        $btnUltra.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btnUltra.Add_MouseEnter({ if (-not $script:ReadyMode) { $lblBubble.Text = $msgUltra } })
        $btnUltra.Add_MouseLeave({ if (-not $script:ReadyMode) { $lblBubble.Text = $msgDefault } })
        $pnlSelect.Controls.Add($btnUltra)

        $btnMedio = New-Object System.Windows.Forms.Button
        $btnMedio.Text = "2. Modo Medio ${cDot} Wi-Fi 6 Ahorro (50% TX ${cDot} Vuelve el '6' al m${cOacute}vil)"
        $btnMedio.Location = New-Object System.Drawing.Point(24, 62)
        $btnMedio.Size = New-Object System.Drawing.Size(508, 44)
        $btnMedio.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnMedio.FlatAppearance.BorderSize = 0
        $btnMedio.BackColor = [System.Drawing.Color]::FromArgb(14, 116, 144)
        $btnMedio.ForeColor = [System.Drawing.Color]::White
        $btnMedio.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btnMedio.Add_MouseEnter({ if (-not $script:ReadyMode) { $lblBubble.Text = $msgMedio } })
        $btnMedio.Add_MouseLeave({ if (-not $script:ReadyMode) { $lblBubble.Text = $msgDefault } })
        $pnlSelect.Controls.Add($btnMedio)

        $btnFast = New-Object System.Windows.Forms.Button
        $btnFast.Text = "3. Ultra R${cAacute}pido ${cDot} Fibra Total (5 GHz 160 MHz + 100% TX + MU-MIMO)"
        $btnFast.Location = New-Object System.Drawing.Point(24, 116)
        $btnFast.Size = New-Object System.Drawing.Size(508, 44)
        $btnFast.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnFast.FlatAppearance.BorderSize = 0
        $btnFast.BackColor = [System.Drawing.Color]::FromArgb(109, 40, 217)
        $btnFast.ForeColor = [System.Drawing.Color]::White
        $btnFast.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btnFast.Add_MouseEnter({ if (-not $script:ReadyMode) { $lblBubble.Text = $msgFast } })
        $btnFast.Add_MouseLeave({ if (-not $script:ReadyMode) { $lblBubble.Text = $msgDefault } })
        $pnlSelect.Controls.Add($btnFast)

        # Confirmation panel (shown in-place after selecting a mode)
        $pnlDone = New-Object System.Windows.Forms.Panel
        $pnlDone.Location = New-Object System.Drawing.Point(0, 120)
        $pnlDone.Size = New-Object System.Drawing.Size(556, 170)
        $pnlDone.Visible = $false
        $form.Controls.Add($pnlDone)

        $lblDoneStatus = New-Object System.Windows.Forms.Label
        $lblDoneStatus.Text = ''
        $lblDoneStatus.Location = New-Object System.Drawing.Point(24, 6)
        $lblDoneStatus.Size = New-Object System.Drawing.Size(508, 22)
        $lblDoneStatus.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.0)
        $lblDoneStatus.ForeColor = [System.Drawing.Color]::FromArgb(22, 101, 52)
        $pnlDone.Controls.Add($lblDoneStatus)

        $txtTrigger = New-Object System.Windows.Forms.TextBox
        $txtTrigger.Location = New-Object System.Drawing.Point(24, 32)
        $txtTrigger.Size = New-Object System.Drawing.Size(420, 28)
        $txtTrigger.ReadOnly = $true
        $txtTrigger.BackColor = [System.Drawing.Color]::FromArgb(241, 245, 249)
        $txtTrigger.Font = New-Object System.Drawing.Font('Consolas', 8.8)
        $pnlDone.Controls.Add($txtTrigger)

        $btnCopyAgain = New-Object System.Windows.Forms.Button
        $btnCopyAgain.Text = 'Copiar'
        $btnCopyAgain.Location = New-Object System.Drawing.Point(450, 31)
        $btnCopyAgain.Size = New-Object System.Drawing.Size(82, 27)
        $btnCopyAgain.Add_Click({
            if ($script:CurrentTrigger) {
                try { Set-Clipboard -Value $script:CurrentTrigger } catch {}
                $btnCopyAgain.Text = 'Copiado'
            }
        })
        $pnlDone.Controls.Add($btnCopyAgain)

        $btnFocusAg = New-Object System.Windows.Forms.Button
        $btnFocusAg.Text = "Enfocar Antigravity para pegar (Ctrl+V y Enter)"
        $btnFocusAg.Location = New-Object System.Drawing.Point(24, 68)
        $btnFocusAg.Size = New-Object System.Drawing.Size(508, 44)
        $btnFocusAg.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnFocusAg.FlatAppearance.BorderSize = 0
        $btnFocusAg.BackColor = [System.Drawing.Color]::FromArgb(22, 128, 92)
        $btnFocusAg.ForeColor = [System.Drawing.Color]::White
        $btnFocusAg.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btnFocusAg.Add_Click({
            if ($script:AutoCloseTimer) { try { $script:AutoCloseTimer.Stop() } catch {} }
            if ($script:CurrentTrigger) {
                try { Set-Clipboard -Value $script:CurrentTrigger } catch {}
            }
            $wsLocal = New-Object -ComObject WScript.Shell
            $agExe = "$env:LOCALAPPDATA\Programs\antigravity\Antigravity.exe"
            if (Get-Process -Name 'Antigravity' -ErrorAction SilentlyContinue) {
                [void]$wsLocal.AppActivate('Antigravity')
            } elseif (Test-Path $agExe) {
                Start-Process -FilePath $agExe
            }
            $script:ShowToastAfterClose = $true
            $form.Close()
        })
        $pnlDone.Controls.Add($btnFocusAg)

        $btnCopyPass = New-Object System.Windows.Forms.Button
        $btnCopyPass.Text = 'Copiar clave router (10s)'
        $btnCopyPass.Location = New-Object System.Drawing.Point(24, 122)
        $btnCopyPass.Size = New-Object System.Drawing.Size(210, 34)
        $btnCopyPass.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $btnCopyPass.Add_Click({
            if ($script:AutoCloseTimer) { try { $script:AutoCloseTimer.Stop() } catch {} }
            try {
                $r = & $vaultScript -Action CopyPassTemp10s -InteractiveUiProof
                if ($r -match 'PASS_COPIED_10S') {
                    $btnCopyPass.Text = 'Clave copiada (10s)'
                    $lblBubble.Text = "Clave copiada por 10 s (se borrar${cAacute} sola del portapapeles). ${cExclOpen}Sin mostrarla a nadie!"
                }
            } catch {
                $lblBubble.Text = "No se copi${cOacute} la clave ($($_.Exception.Message))."
            }
        })
        $pnlDone.Controls.Add($btnCopyPass)

        $btnBack = New-Object System.Windows.Forms.Button
        $btnBack.Text = 'Elegir otro modo'
        $btnBack.Location = New-Object System.Drawing.Point(372, 122)
        $btnBack.Size = New-Object System.Drawing.Size(160, 34)
        $btnBack.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $btnBack.Add_Click({
            if ($script:AutoCloseTimer) { try { $script:AutoCloseTimer.Stop() } catch {} }
            $script:ReadyMode = $false
            $pnlDone.Visible = $false
            $pnlSelect.Visible = $true
            $pnlBubble.BackColor = [System.Drawing.Color]::FromArgb(245, 243, 255)
            $lblBubble.ForeColor = [System.Drawing.Color]::FromArgb(88, 28, 135)
            $lblBubble.Text = $msgDefault
            $btnCopyAgain.Text = 'Copiar'
        })
        $pnlDone.Controls.Add($btnBack)

        $handleSelect = {
            param([string]$ModeName)
            $pnlSelect.Enabled = $false
            $lblBubble.Text = "Ajustando red local en Windows y emitiendo ticket seguro para $ModeName..."
            [System.Windows.Forms.Application]::DoEvents()
            $resObj = Invoke-RouterModeSelection -ChosenMode $ModeName
            $pnlSelect.Enabled = $true

            if (-not $resObj.Ok) {
                $pnlBubble.BackColor = [System.Drawing.Color]::FromArgb(254, 242, 242)
                $lblBubble.ForeColor = [System.Drawing.Color]::FromArgb(153, 27, 27)
                $lblBubble.Text = "Bloqueado por seguridad: $($resObj.Error)"
                return
            }

            $script:ReadyMode = $true
            $script:CurrentTrigger = $resObj.TriggerPrompt
            $lblDoneStatus.Text = $resObj.DlMsg
            $txtTrigger.Text = $resObj.TriggerPrompt
            $pnlBubble.BackColor = [System.Drawing.Color]::FromArgb(240, 253, 244)
            $lblBubble.ForeColor = [System.Drawing.Color]::FromArgb(22, 101, 52)
            if ($resObj.SentDirect) {
                $script:ShowLoginHelperAfterClose = [bool]$resObj.PassStaged
                if ($resObj.PassStaged) {
                    $lblBubble.Text = "${cExclOpen}Chat en Gemini Helium (Low) abierto! Clave YA copiada al portapapeles (Ctrl+V). Cerrando..."
                } else {
                    $lblBubble.Text = "${cExclOpen}Chat en Gemini Helium (Low) abierto autom${cAacute}ticamente ejecutando Modo $ModeName!"
                }
                $btnFocusAg.Text = "${cExclOpen}Chat en Helium abierto! (cerrando en 2 s...)"
                $wsFocus = New-Object -ComObject WScript.Shell
                if (Get-Process -Name 'Antigravity' -ErrorAction SilentlyContinue) {
                    [void]$wsFocus.AppActivate('Antigravity')
                }
                if ($script:AutoCloseTimer) {
                    $script:AutoCloseTimer.Interval = 2200
                    $script:AutoCloseTimer.Stop()
                    $script:AutoCloseTimer.Start()
                }
            } else {
                $lblBubble.Text = "Activa una vez 'Modo Router Auto-Chat Trigger' en Antigravity para abrir chats solos. Por ahora ya copi${cEacute} el comando: pulsa el bot${cOacute}n verde (Ctrl+V)."
                $btnFocusAg.Text = 'Enfocar Antigravity para pegar (Ctrl+V y Enter)'
            }
            $pnlSelect.Visible = $false
            $pnlDone.Visible = $true
            $btnFocusAg.Focus()
        }

        $btnUltra.Add_Click({ & $handleSelect 'UltraLigero' })
        $btnMedio.Add_Click({ & $handleSelect 'Medio' })
        $btnFast.Add_Click({ & $handleSelect 'UltraRapido' })

        # Footer
        $btnPin = New-Object System.Windows.Forms.Button
        $btnPin.Text = 'Proteger con PIN (opcional)'
        $btnPin.Location = New-Object System.Drawing.Point(24, 304)
        $btnPin.Size = New-Object System.Drawing.Size(198, 34)
        $btnPin.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $btnPin.Add_Click({
            if (-not (Test-Path $vaultScript)) { return }
            try {
                $hp = & $vaultScript -Action HasPin
                if ($hp -match 'True') {
                    $ans = [System.Windows.Forms.MessageBox]::Show("El PIN ya est${cAacute} activo. ${cQOpen}Quieres quitarlo y dejar solo cifrado DPAPI + AES?", 'PIN de Boveda', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
                    if ($ans -eq [System.Windows.Forms.DialogResult]::Yes) {
                        $null = & $vaultScript -Action ClearPin
                        $btnPin.Text = 'Proteger con PIN (opcional)'
                        $lblBubble.Text = 'PIN quitado. Tu clave sigue cifrada con DPAPI + AES-256 + MAC.'
                    }
                } else {
                    $null = & $vaultScript -Action SetPin
                    $btnPin.Text = 'PIN activo (clic para quitar)'
                    $lblBubble.Text = "${cExclOpen}PIN activado! PBKDF2-SHA256 (210,000 rondas) + AES-256 listos."
                }
            } catch {
                $lblBubble.Text = "No se cambi${cOacute} el PIN ($($_.Exception.Message))."
            }
        })
        $form.Controls.Add($btnPin)

        if (-not $SelfTestMode -and (Test-Path $vaultScript)) {
            try {
                $curPin = & $vaultScript -Action HasPin
                if ($curPin -match 'True') { $btnPin.Text = 'PIN activo (clic para quitar)' }
            } catch {}
        }

        $lblSec = New-Object System.Windows.Forms.Label
        $lblSec.Text = "B${cOacute}veda cifrada ${cDot} Auto-Chat Helium"
        $lblSec.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
        $lblSec.Location = New-Object System.Drawing.Point(226, 310)
        $lblSec.Size = New-Object System.Drawing.Size(188, 22)
        $lblSec.Font = New-Object System.Drawing.Font('Segoe UI Italic', 7.8)
        $lblSec.ForeColor = [System.Drawing.Color]::FromArgb(100, 116, 139)
        $form.Controls.Add($lblSec)

        $btnCancel = New-Object System.Windows.Forms.Button
        $btnCancel.Text = 'Cerrar'
        $btnCancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $btnCancel.Location = New-Object System.Drawing.Point(418, 304)
        $btnCancel.Size = New-Object System.Drawing.Size(114, 34)
        $btnCancel.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $form.Controls.Add($btnCancel)

        $form.CancelButton = $btnCancel

        $script:AutoCloseTimer = New-Object System.Windows.Forms.Timer
        $script:AutoCloseTimer.Interval = 3200
        $script:AutoCloseTimer.Add_Tick({
            try {
                if ($script:AutoCloseTimer) { $script:AutoCloseTimer.Stop() }
                $script:SelfTestStats.AutoCloseFired = $true
                if (-not $script:SkipFocusOnClose) {
                    $wsClose = New-Object -ComObject WScript.Shell
                    if (Get-Process -Name 'Antigravity' -ErrorAction SilentlyContinue) {
                        [void]$wsClose.AppActivate('Antigravity')
                    }
                }
                if ($form -and -not $form.IsDisposed) {
                    $form.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
                    $form.Close()
                }
            } catch {}
        })

        $script:AnimIdx = 0
        $animTimer = New-Object System.Windows.Forms.Timer
        $animTimer.Interval = 150
        $animTimer.Add_Tick({
            $script:SelfTestStats.Ticks++
            if ($mewFrames.Count -gt 0) {
                $picMew.Image = $mewFrames[$script:AnimIdx % $mewFrames.Count]
            }
            if ($m2Frames.Count -gt 0) {
                $picM2.Image = $m2Frames[($script:AnimIdx + 2) % $m2Frames.Count]
            }
            $script:AnimIdx = ($script:AnimIdx + 1) % 6
        })

        $clickMew = {
            if (-not $script:ReadyMode) { $lblBubble.Text = $msgMewHi }
            $script:SelfTestStats.MewClicked = $true
        }
        $clickM2 = {
            if (-not $script:ReadyMode) { $lblBubble.Text = $msgM2Hi }
            $script:SelfTestStats.MewtwoClicked = $true
        }
        $picMew.Add_Click($clickMew)
        $picM2.Add_Click($clickM2)

        $script:SelfTestStats.ControlsOk = (
            ($null -ne $btnUltra) -and ($null -ne $btnMedio) -and ($null -ne $btnFast) -and
            ($null -ne $btnPin) -and ($null -ne $btnFocusAg) -and ($null -ne $btnCopyPass) -and
            ($null -ne $txtTrigger) -and ($null -ne $lblBubble) -and ($null -ne $btnCancel)
        )

        if ($SelfTestMode) {
            $script:TestMs = 0
            $testTimer = New-Object System.Windows.Forms.Timer
            $testTimer.Interval = 150
            $testTimer.Add_Tick({
                $script:TestMs += 150
                if ($script:TestMs -ge 450 -and -not $script:SelfTestStats.MewClicked) { & $clickMew }
                if ($script:TestMs -ge 900 -and -not $script:SelfTestStats.MewtwoClicked) { & $clickM2 }
                if ($script:TestMs -ge 1500) {
                    $testTimer.Stop()
                    $script:AutoCloseTimer.Interval = 120
                    $script:AutoCloseTimer.Start()
                }
            })
        }

        $form.Add_Shown({
            $form.Activate()
            $form.BringToFront()
            $animTimer.Start()
            if ($testTimer) { $testTimer.Start() }
        })

        $null = $form.ShowDialog()
        if ($SelfTestMode) { return $script:SelfTestStats }
        return [PSCustomObject]@{
            ShowToast = $script:ShowToastAfterClose
            ShowLoginHelper = $script:ShowLoginHelperAfterClose
        }
    } finally {
        if ($testTimer) { try { $testTimer.Stop(); $testTimer.Dispose() } catch {} }
        if ($script:AutoCloseTimer) { try { $script:AutoCloseTimer.Stop(); $script:AutoCloseTimer.Dispose() } catch {}; $script:AutoCloseTimer = $null }
        if ($animTimer) { try { $animTimer.Stop(); $animTimer.Dispose() } catch {} }
        if ($form) { try { $form.Dispose() } catch {} }
        foreach ($f in $mewFrames) { if ($f) { try { $f.Dispose() } catch {} } }
        foreach ($f in $m2Frames)  { if ($f) { try { $f.Dispose() } catch {} } }
        if ($icoObj) { try { $icoObj.Dispose() } catch {} }
        [System.GC]::Collect()
    }
}

try {
    if ($SelfTest) {
        $st = Show-MewMewtwoWindow -SelfTestMode
        $helperOk = Show-QuickLoginHelper -VaultPath $vaultScript -TestMode
        $vaultOk = Test-Path $vaultScript
        Write-Output ("MewFrames={0} MewtwoFrames={1} ControlsOk={2} MewClicked={3} MewtwoClicked={4} Ticks={5} VaultScript={6} AutoCloseFired={7} HelperOk={8}" -f $st.MewFrames, $st.MewtwoFrames, $st.ControlsOk, $st.MewClicked, $st.MewtwoClicked, $st.Ticks, $vaultOk, $st.AutoCloseFired, $helperOk)
        if ($st.MewFrames -eq 6 -and $st.MewtwoFrames -eq 6 -and $st.ControlsOk -and $st.MewClicked -and $st.MewtwoClicked -and $vaultOk -and $st.AutoCloseFired -and $helperOk) {
            Write-Output '[SELF-TEST OK]'
            exit 0
        }
        Write-Output '[SELF-TEST FAIL]'
        exit 1
    }

    $after = Show-MewMewtwoWindow
    if ($after -and $after.ShowLoginHelper) {
        $null = Show-QuickLoginHelper -VaultPath $vaultScript -DurationMs 75000
    } elseif ($after -and $after.ShowToast) {
        Show-TopRightToast -Text "Comando en portapapeles ${cArrow} Pulsa Ctrl+V y Enter en el chat de Antigravity." -DurationMs 7000
    }
} finally {
    if ($mutex) {
        try { $mutex.ReleaseMutex() } catch {}
        $mutex.Dispose()
    }
}
