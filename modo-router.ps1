param(
    [switch]$SelfTest
)

$ErrorActionPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$optDir = if ($PSScriptRoot) { $PSScriptRoot } else { 'C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram' }
$vaultScript  = Join-Path $optDir 'RouterVault.ps1'
$mewPngPath   = Join-Path $optDir 'mew-preview.png'
$m2PngPath    = Join-Path $optDir 'mewtwo-preview.png'
$icoPath      = Join-Path $optDir 'mew-mewtwo-router.ico'
$apagonScript = Join-Path (Split-Path $optDir -Parent) 'modo-apagon\ModoApagon.ps1'
if (-not (Test-Path $apagonScript)) {
    $apagonScript = Join-Path $optDir 'modo-apagon\ModoApagon.ps1'
}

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

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\ModoRouterLauncherV1', [ref]$createdNew)
if (-not $createdNew) {
    if (-not $SelfTest) {
        try {
            $ws = New-Object -ComObject WScript.Shell
            [void]$ws.Popup("Modo Router ya est${cAacute} abierto.", 3, 'Modo Router', 64)
        } catch {}
    }
    exit 0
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

function Show-MewMewtwoSelector {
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

    $script:SelfTestStats = [PSCustomObject]@{
        MewFrames = 0
        MewtwoFrames = 0
        MewClicked = $false
        MewtwoClicked = $false
        Ticks = 0
        ControlsOk = $false
    }

    try {
        $mewFrames = Load-PsychicFrames -PngPath $mewPngPath -Theme 'Mew'
        $m2Frames  = Load-PsychicFrames -PngPath $m2PngPath -Theme 'Mewtwo'
        $script:SelfTestStats.MewFrames = $mewFrames.Count
        $script:SelfTestStats.MewtwoFrames = $m2Frames.Count

        $form = New-Object System.Windows.Forms.Form
        $form.Text = "Modo Router ${cDot} Mew & Mewtwo"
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

        $script:SelectedMode = $null

        $btnUltra = New-Object System.Windows.Forms.Button
        $btnUltra.Text = "1. Ultra Ligero ${cDot} Apag${cOacute}n (25% TX ${cDot} Sin Wi-Fi 6 + L${cIacute}mite Descargas)"
        $btnUltra.Location = New-Object System.Drawing.Point(24, 128)
        $btnUltra.Size = New-Object System.Drawing.Size(508, 44)
        $btnUltra.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnUltra.FlatAppearance.BorderSize = 0
        $btnUltra.BackColor = [System.Drawing.Color]::FromArgb(219, 39, 119)
        $btnUltra.ForeColor = [System.Drawing.Color]::White
        $btnUltra.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btnUltra.Add_MouseEnter({ $lblBubble.Text = $msgUltra })
        $btnUltra.Add_MouseLeave({ $lblBubble.Text = $msgDefault })
        $btnUltra.Add_Click({
            $script:SelectedMode = 'UltraLigero'
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        })
        $form.Controls.Add($btnUltra)

        $btnMedio = New-Object System.Windows.Forms.Button
        $btnMedio.Text = "2. Modo Medio ${cDot} Wi-Fi 6 Ahorro (50% TX ${cDot} Vuelve el '6' al m${cOacute}vil)"
        $btnMedio.Location = New-Object System.Drawing.Point(24, 182)
        $btnMedio.Size = New-Object System.Drawing.Size(508, 44)
        $btnMedio.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnMedio.FlatAppearance.BorderSize = 0
        $btnMedio.BackColor = [System.Drawing.Color]::FromArgb(14, 116, 144)
        $btnMedio.ForeColor = [System.Drawing.Color]::White
        $btnMedio.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btnMedio.Add_MouseEnter({ $lblBubble.Text = $msgMedio })
        $btnMedio.Add_MouseLeave({ $lblBubble.Text = $msgDefault })
        $btnMedio.Add_Click({
            $script:SelectedMode = 'Medio'
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        })
        $form.Controls.Add($btnMedio)

        $btnFast = New-Object System.Windows.Forms.Button
        $btnFast.Text = "3. Ultra R${cAacute}pido ${cDot} Fibra Total (5 GHz 160 MHz + 100% TX + MU-MIMO)"
        $btnFast.Location = New-Object System.Drawing.Point(24, 236)
        $btnFast.Size = New-Object System.Drawing.Size(508, 44)
        $btnFast.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnFast.FlatAppearance.BorderSize = 0
        $btnFast.BackColor = [System.Drawing.Color]::FromArgb(109, 40, 217)
        $btnFast.ForeColor = [System.Drawing.Color]::White
        $btnFast.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btnFast.Add_MouseEnter({ $lblBubble.Text = $msgFast })
        $btnFast.Add_MouseLeave({ $lblBubble.Text = $msgDefault })
        $btnFast.Add_Click({
            $script:SelectedMode = 'UltraRapido'
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        })
        $form.Controls.Add($btnFast)

        $btnPin = New-Object System.Windows.Forms.Button
        $btnPin.Text = 'Proteger con PIN (opcional)'
        $btnPin.Location = New-Object System.Drawing.Point(24, 298)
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
        $lblSec.Text = "B${cOacute}veda cifrada ${cDot} Ticket 1 uso ${cDot} Helium"
        $lblSec.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
        $lblSec.Location = New-Object System.Drawing.Point(226, 304)
        $lblSec.Size = New-Object System.Drawing.Size(188, 22)
        $lblSec.Font = New-Object System.Drawing.Font('Segoe UI Italic', 7.8)
        $lblSec.ForeColor = [System.Drawing.Color]::FromArgb(100, 116, 139)
        $form.Controls.Add($lblSec)

        $btnCancel = New-Object System.Windows.Forms.Button
        $btnCancel.Text = 'Cancelar'
        $btnCancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $btnCancel.Location = New-Object System.Drawing.Point(418, 298)
        $btnCancel.Size = New-Object System.Drawing.Size(114, 34)
        $btnCancel.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $form.Controls.Add($btnCancel)

        $form.CancelButton = $btnCancel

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
            $lblBubble.Text = $msgMewHi
            $script:SelfTestStats.MewClicked = $true
        }
        $clickM2 = {
            $lblBubble.Text = $msgM2Hi
            $script:SelfTestStats.MewtwoClicked = $true
        }
        $picMew.Add_Click($clickMew)
        $picM2.Add_Click($clickM2)

        $script:SelfTestStats.ControlsOk = (
            ($null -ne $btnUltra) -and ($null -ne $btnMedio) -and ($null -ne $btnFast) -and
            ($null -ne $btnPin) -and ($null -ne $lblBubble) -and ($null -ne $btnCancel)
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
                    $form.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
                    $form.Close()
                }
            })
        }

        $form.Add_Shown({
            $form.Activate()
            $form.BringToFront()
            $animTimer.Start()
            if ($testTimer) { $testTimer.Start() }
        })

        $res = $form.ShowDialog()
        if ($SelfTestMode) { return $script:SelfTestStats }
        if ($res -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
        return $script:SelectedMode
    } finally {
        if ($testTimer) { try { $testTimer.Stop(); $testTimer.Dispose() } catch {} }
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
        $st = Show-MewMewtwoSelector -SelfTestMode
        $vaultOk = Test-Path $vaultScript
        Write-Output ("MewFrames={0} MewtwoFrames={1} ControlsOk={2} MewClicked={3} MewtwoClicked={4} Ticks={5} VaultScript={6}" -f $st.MewFrames, $st.MewtwoFrames, $st.ControlsOk, $st.MewClicked, $st.MewtwoClicked, $st.Ticks, $vaultOk)
        if ($st.MewFrames -eq 6 -and $st.MewtwoFrames -eq 6 -and $st.ControlsOk -and $st.MewClicked -and $st.MewtwoClicked -and $vaultOk) {
            Write-Output '[SELF-TEST OK]'
            exit 0
        }
        Write-Output '[SELF-TEST FAIL]'
        exit 1
    }

    $chosenMode = Show-MewMewtwoSelector
    if (-not $chosenMode) { exit 0 }

    # A. Local Windows download limiter (no admin required)
    $dlMsg = ''
    if ($chosenMode -eq 'UltraLigero') {
        $null = & netsh.exe wlan set profileparameter name="Friday" cost=Fixed 2>$null
        $dlMsg = "Descargas autom${cAacute}ticas en Windows limitadas (Friday = uso medido)."
    } else {
        $null = & netsh.exe wlan set profileparameter name="Friday" cost=Unrestricted 2>$null
        $dlMsg = "Descargas en Windows restauradas (Friday = sin l${cIacute}mite)."
    }

    # B. Mint one-time cryptographic ticket tied to human click and router MAC
    $ticketId = (& $vaultScript -Action MintTicket -Mode $chosenMode -InteractiveUiProof | Select-Object -Last 1).Trim()
    if ($ticketId -notmatch '^[A-F0-9]{32}$') {
        $wsErr = New-Object -ComObject WScript.Shell
        [void]$wsErr.Popup("Seguridad: no se pudo emitir el ticket ($ticketId).", 8, 'Modo Router - Bloqueado', 48)
        exit 1
    }

    # C. Build clean prompt (zero credentials inside prompt)
    $triggerPrompt = "/modo-router $chosenMode [Ticket:$ticketId]"
    $sentDirect = $false
    if ($env:ANTIGRAVITY_LS_ADDRESS -and $env:ANTIGRAVITY_AGENTAPI_EXE -and (Test-Path $env:ANTIGRAVITY_AGENTAPI_EXE)) {
        try {
            $null = & $env:ANTIGRAVITY_AGENTAPI_EXE agentapi new-conversation --model="Gemini Helium (Low)" --title="Modo Router: $chosenMode" $triggerPrompt
            if ($LASTEXITCODE -eq 0) { $sentDirect = $true }
        } catch {}
    }

    $ws = New-Object -ComObject WScript.Shell
    if ($sentDirect) {
        [void]$ws.Popup("${dlMsg}`n`nTrigger enviado a Antigravity (Gemini Helium Low) para aplicar $chosenMode.`nTicket de un solo uso v${cAacute}lido 3 min (sin clave expuesta).", 6, 'Modo Router', 64)
    } else {
        Set-Clipboard -Value $triggerPrompt
        $agExe = "$env:LOCALAPPDATA\Programs\antigravity\Antigravity.exe"
        if (Get-Process -Name 'Antigravity' -ErrorAction SilentlyContinue) {
            [void]$ws.AppActivate('Antigravity')
        } elseif (Test-Path $agExe) {
            Start-Process -FilePath $agExe
        }
        [void]$ws.Popup("${dlMsg}`n`nComando copiado al portapapeles (expira en 3 min, sin tu clave):`n$triggerPrompt`n`nP${cEacute}galo en Antigravity (Ctrl+V y Enter) para ejecutarlo con Gemini Helium (Low).", 8, "Modo Router ${cDot} $chosenMode", 64)
    }
} finally {
    if ($mutex) {
        try { $mutex.ReleaseMutex() } catch {}
        $mutex.Dispose()
    }
}
