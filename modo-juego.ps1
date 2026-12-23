param(
    [switch]$SelfTest
)

$ErrorActionPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$optDir = if ($PSScriptRoot) { $PSScriptRoot } else { "C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram" }
$logPath = Join-Path $optDir "modo-juego.log"
$fh4ConfigPath = "$env:LOCALAPPDATA\ForzaHorizon4\User_PCLocalStorageDirectory\ConnectedStorage\ForzaUserConfigSelections\UserConfigSelections"
$profileUltraPath = Join-Path $optDir "UserConfigSelections-ultra-1080p-30fps.xml"
$profile1080Path  = Join-Path $optDir "UserConfigSelections-1080p-30fps.xml"
$profile720Path   = Join-Path $optDir "UserConfigSelections-720p-60fps.xml"
$lastProfilePath = Join-Path $optDir "last-profile.txt"
$guardianExe     = Join-Path $optDir "fh4-guardian.exe"
$oshawottIcoPath = Join-Path $optDir "oshawott-juego.ico"
$oshawottPngPath = Join-Path $optDir "oshawott-preview.png"
$apagonScript    = Join-Path (Split-Path $optDir -Parent) "modo-apagon\ModoApagon.ps1"
if (-not (Test-Path $apagonScript)) {
    $apagonScript = Join-Path $optDir "modo-apagon\ModoApagon.ps1"
}
$apagonGuid      = "d4e5f6a7-b8c9-4d0e-9f1a-2b3c4d5e6f70"

# Unicode escapes (100% ASCII-safe in PowerShell 5.1)
$cQOpen    = [char]0x00BF # inverted ?
$cExclOpen = [char]0x00A1 # inverted !
$cAacute   = [char]0x00E1 # a acute
$cEacute   = [char]0x00E9 # e acute
$cIacute   = [char]0x00ED # i acute
$cOacute   = [char]0x00F3 # o acute
$cUacute   = [char]0x00FA # u acute
$cNtilde   = [char]0x00F1 # n tilde
$cBullet   = [char]0x2022 # bullet
$cDot      = [char]0x00B7 # middle dot

# Mutex de instancia unica
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, "Local\ModoJuegoLauncherV11", [ref]$createdNew)
if (-not $createdNew) {
    if (-not $SelfTest) {
        try {
            $ws = New-Object -ComObject WScript.Shell
            [void]$ws.Popup("Modo Juego ya se est${cAacute} ejecutando.", 3, "Modo Juego v11", 64)
        } catch {}
    }
    exit 0
}

try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class RamTrimmer {
    [DllImport("psapi.dll", SetLastError = true)]
    public static extern bool EmptyWorkingSet(IntPtr hProcess);
}
"@ -ErrorAction Stop
} catch {}

function Get-FreeRamMB {
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        return [math]::Round($os.FreePhysicalMemory / 1024)
    } catch {
        return 0
    }
}

function Test-MatchesPattern {
    param([string]$Name, [string[]]$Patterns)
    foreach ($p in $Patterns) {
        if ($Name -like $p) { return $true }
    }
    return $false
}

function Test-Fh4ProfileXml {
    param(
        [string]$XmlPath,
        [string]$Label,
        [ValidateSet('Safe', 'Ultra')]
        [string]$Contract = 'Safe'
    )
    $result = [PSCustomObject]@{ Ok = $false; Detail = "" }
    if (-not (Test-Path $XmlPath)) {
        $result.Detail = "${Label}: no encontrado ($XmlPath)"
        return $result
    }
    try {
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        $txt = [System.IO.File]::ReadAllText($XmlPath, $utf8NoBom)
        [xml]$doc = $txt
        $selMap = @{}
        foreach ($opt in $doc.UserConfig.selections.option) {
            $selMap[$opt.id] = [string]$opt.value
        }
        if ($Contract -eq 'Ultra') {
            $checks = @(
                @{ Name = 'EnvStreamingTex'; Expected = '1'; Actual = $selMap['EnvStreamingTex'] },
                @{ Name = 'ShaderQuality';   Expected = '1'; Actual = $selMap['ShaderQuality'] },
                @{ Name = 'CarLOD';          Expected = '1'; Actual = $selMap['CarLOD'] },
                @{ Name = 'LensEffects';     Expected = '1'; Actual = $selMap['LensEffects'] },
                @{ Name = 'SSAO';            Expected = '1'; Actual = $selMap['SSAO'] },
                @{ Name = 'SSRQuality';      Expected = '1'; Actual = $selMap['SSRQuality'] },
                @{ Name = 'Anisotropic';     Expected = '2'; Actual = $selMap['Anisotropic'] },
                @{ Name = 'CubemapResolution'; Expected = '0'; Actual = $selMap['CubemapResolution'] },
                @{ Name = 'MSAA';            Expected = '0'; Actual = $selMap['MSAA'] },
                @{ Name = 'DeformableSnowQuality'; Expected = '0'; Actual = $selMap['DeformableSnowQuality'] },
                @{ Name = 'StreamingPoolSizeMB'; Expected = '550'; Actual = [string]$doc.UserConfig.settings.EnvStreamingTex.StreamingPoolSizeMB },
                @{ Name = 'FWDPlusQuality';  Expected = 'High'; Actual = [string]$doc.UserConfig.settings.FWDPlusQuality.dynamicValue }
            )
        } else {
            $checks = @(
                @{ Name = 'EnvStreamingTex'; Expected = '0'; Actual = $selMap['EnvStreamingTex'] },
                @{ Name = 'ShaderQuality';   Expected = '0'; Actual = $selMap['ShaderQuality'] },
                @{ Name = 'CarLOD';          Expected = '0'; Actual = $selMap['CarLOD'] },
                @{ Name = 'LensEffects';     Expected = '0'; Actual = $selMap['LensEffects'] },
                @{ Name = 'SSRQuality';      Expected = '0'; Actual = $selMap['SSRQuality'] },
                @{ Name = 'UIHUDGlassCaptureEnabled'; Expected = '0'; Actual = [string]$doc.UserConfig.settings.UIHUDGlassCaptureEnabled.value },
                @{ Name = 'FWDPlusQuality';  Expected = 'Low'; Actual = [string]$doc.UserConfig.settings.FWDPlusQuality.dynamicValue },
                @{ Name = 'StreamingPoolSizeMB'; Expected = '310'; Actual = [string]$doc.UserConfig.settings.EnvStreamingTex.StreamingPoolSizeMB },
                @{ Name = 'DropQualityLevels'; Expected = '2'; Actual = [string]$doc.UserConfig.settings.EnvStreamingTex.DropQualityLevels }
            )
        }
        $fails = @()
        foreach ($c in $checks) {
            if ($c.Actual -ne $c.Expected) {
                $fails += "$($c.Name)=$($c.Actual) (esperado $($c.Expected))"
            }
        }
        if ($fails.Count -gt 0) {
            $result.Detail = "${Label}: " + ($fails -join ', ')
            return $result
        }
        $result.Ok = $true
        $result.Detail = "${Label}: OK"
        return $result
    } catch {
        $result.Detail = "${Label}: error XML - $($_.Exception.Message)"
        return $result
    }
}

function New-OshawottFrame {
    param(
        [System.Drawing.Image]$SrcImage,
        [int]$Size = 96,
        [float]$OffsetY = 0,
        [float]$AngleDeg = 0,
        [float]$ScaleX = 1.0,
        [float]$ScaleY = 1.0,
        [int]$Step = 0
    )
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

        # Sombra eliptica suave en la base que se contrae al saltar
        $shadowFactor = [math]::Max(0.72, 1.0 + ($OffsetY * 0.035))
        $shadowW = [float](54.0 * $shadowFactor)
        $shadowH = [float](9.0 * $shadowFactor)
        $shadowX = [float](($Size - $shadowW) / 2.0)
        $shadowY = [float]($Size - 13.0)
        $shadowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(34, 14, 116, 144))
        try {
            $g.FillEllipse($shadowBrush, $shadowX, $shadowY, $shadowW, $shadowH)
        } finally {
            $shadowBrush.Dispose()
        }

        # Transformacion con pivote en el centro-base para un saludo tierno
        $drawSz = [float]($Size - 18)
        $cx = [float]($Size / 2.0)
        $cy = [float]($Size / 2.0 + 1.0 + $OffsetY)
        $state = $g.Save()
        $g.TranslateTransform($cx, $cy)
        $g.RotateTransform($AngleDeg)
        $g.ScaleTransform($ScaleX, $ScaleY)
        $g.DrawImage($SrcImage, [float](-$drawSz / 2.0), [float](-$drawSz / 2.0), $drawSz, $drawSz)
        $g.Restore($state)

        # Burbujitas/destellos pixel-art flotando cerca de la patita que saluda
        $bubbleBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(210, 56, 189, 248))
        $sparkleBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 250, 204, 21))
        try {
            $b1y = [float](36 - ($Step * 3.2))
            $b1x = [float](7 + (($Step % 2) * 2))
            $g.FillRectangle($bubbleBrush, $b1x, $b1y, 5, 5)

            $b2y = [float](24 - (($Step + 2) % 6) * 2.5)
            $b2x = [float](14 - (($Step % 2) * 1.5))
            $g.FillRectangle($bubbleBrush, $b2x, $b2y, 3, 3)

            if (($Step % 2) -eq 1) {
                $sx = [float]($Size - 16)
                $sy = [float](16 - ($Step % 3) * 2)
                $g.FillRectangle($sparkleBrush, $sx, $sy + 2, 7, 2)
                $g.FillRectangle($sparkleBrush, $sx + 2, $sy, 3, 6)
            } else {
                $sx = [float]($Size - 15)
                $sy = [float](20 - ($Step % 3) * 2)
                $g.FillRectangle($sparkleBrush, $sx, $sy, 4, 4)
            }
        } finally {
            $bubbleBrush.Dispose()
            $sparkleBrush.Dispose()
        }
    } finally {
        $g.Dispose()
    }
    return $bmp
}

function Show-OshawottSelector {
    param([switch]$SelfTestMode)

    $lastChoice = '1080p30'
    if (Test-Path $lastProfilePath) {
        try {
            $saved = ([System.IO.File]::ReadAllText($lastProfilePath)).Trim()
            if ($saved -eq 'ultra1080p30' -or $saved -eq '720p60' -or $saved -eq '1080p30') { $lastChoice = $saved }
        } catch {}
    }

    $antigravityRunning = [bool](Get-Process -Name 'Antigravity*','language_server*','headroom*' -ErrorAction SilentlyContinue)
    $formHeight = if ($antigravityRunning) { 382 } else { 352 }

    [System.Windows.Forms.Application]::EnableVisualStyles()
    $nl = [Environment]::NewLine

    $hour = (Get-Date).Hour
    $greeting = if ($hour -lt 12) {
        "${cExclOpen}Buenos d${cIacute}as, Joseph!"
    } elseif ($hour -lt 19) {
        "${cExclOpen}Buenas tardes, Joseph!"
    } else {
        "${cExclOpen}Buenas noches, Joseph!"
    }

    $msgDefault = "${cExclOpen}Hola, Joseph! ${cExclOpen}Soy Oshawott! Elige tu balance ideal entre gr${cAacute}ficos y fluidez para FH4."
    $msgUltra   = "${cExclOpen}Modo Ultra 1080p 30 FPS! Texturas Media + Anisotr${cOacute}pico, SSAO, God Rays, reflejos y auto HD (requiere cerrar Antigravity)."
    $msg1080    = "${cExclOpen}1080p n${cIacute}tido a 30 FPS! Texturas y men${cUacute}s optimizados para cero crasheos, Joseph."
    $msg720     = "${cExclOpen}60 FPS s${cUacute}per ligeros! Ideal para m${cAacute}xima velocidad y m${cIacute}nimo uso de memoria."
    $msgClick   = "${cExclOpen}Osha-osha! ${cExclOpen}Vamos a ganar esa carrera en Gran Breta${cNtilde}a, Joseph!"

    $icoObj = $null
    $frames = @()
    $form = $null
    $animTimer = $null
    $selfTestTimer = $null
    $script:SelfTestStats = [PSCustomObject]@{
        Frames = 0
        ControlsOk = $false
        Clicked = $false
        Ticks = 0
    }

    try {
        $form = New-Object System.Windows.Forms.Form
        $form.Text = "Modo Juego v11 ${cDot} Forza Horizon 4"
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.TopMost = $true
        $form.ClientSize = New-Object System.Drawing.Size(510, $formHeight)
        $form.BackColor = [System.Drawing.Color]::White
        $form.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)

        if (Test-Path $oshawottIcoPath) {
            try { $icoObj = New-Object System.Drawing.Icon($oshawottIcoPath); $form.Icon = $icoObj } catch {}
        }

        $pic = New-Object System.Windows.Forms.PictureBox
        $pic.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::CenterImage
        $pic.Location = New-Object System.Drawing.Point(14, 18)
        $pic.Size = New-Object System.Drawing.Size(96, 96)
        $pic.Cursor = [System.Windows.Forms.Cursors]::Hand
        $form.Controls.Add($pic)

        if (Test-Path $oshawottPngPath) {
            $ms = $null
            $srcImg = $null
            try {
                $bytes = [System.IO.File]::ReadAllBytes($oshawottPngPath)
                $ms = New-Object System.IO.MemoryStream(,$bytes)
                $srcImg = [System.Drawing.Image]::FromStream($ms)
                $frames = @(
                    (New-OshawottFrame -SrcImage $srcImg -Size 96 -OffsetY 0  -AngleDeg 0  -ScaleX 1.00 -ScaleY 1.00 -Step 0),
                    (New-OshawottFrame -SrcImage $srcImg -Size 96 -OffsetY -3 -AngleDeg -5 -ScaleX 0.98 -ScaleY 1.02 -Step 1),
                    (New-OshawottFrame -SrcImage $srcImg -Size 96 -OffsetY -6 -AngleDeg -8 -ScaleX 0.97 -ScaleY 1.03 -Step 2),
                    (New-OshawottFrame -SrcImage $srcImg -Size 96 -OffsetY -3 -AngleDeg -2 -ScaleX 1.01 -ScaleY 0.99 -Step 3),
                    (New-OshawottFrame -SrcImage $srcImg -Size 96 -OffsetY -1 -AngleDeg 5  -ScaleX 1.02 -ScaleY 0.98 -Step 4),
                    (New-OshawottFrame -SrcImage $srcImg -Size 96 -OffsetY -4 -AngleDeg 7  -ScaleX 0.99 -ScaleY 1.01 -Step 5)
                )
                $pic.Image = $frames[0]
            } catch {} finally {
                if ($srcImg) { try { $srcImg.Dispose() } catch {} }
                if ($ms) { try { $ms.Dispose() } catch {} }
            }
        }
        $script:SelfTestStats.Frames = $frames.Count

        $lblTitle = New-Object System.Windows.Forms.Label
        $lblTitle.Text = "${greeting} ${cQOpen}C${cOacute}mo jugamos hoy?"
        $lblTitle.Location = New-Object System.Drawing.Point(120, 14)
        $lblTitle.Size = New-Object System.Drawing.Size(376, 24)
        $lblTitle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 11)
        $lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
        $form.Controls.Add($lblTitle)

        # Globo de dialogo amigable junto a Oshawott
        $pnlBubble = New-Object System.Windows.Forms.Panel
        $pnlBubble.Location = New-Object System.Drawing.Point(120, 42)
        $pnlBubble.Size = New-Object System.Drawing.Size(372, 46)
        $pnlBubble.BackColor = [System.Drawing.Color]::FromArgb(240, 249, 255)
        $pnlBubble.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $form.Controls.Add($pnlBubble)

        $lblBubble = New-Object System.Windows.Forms.Label
        $lblBubble.Text = $msgDefault
        $lblBubble.Location = New-Object System.Drawing.Point(8, 5)
        $lblBubble.Size = New-Object System.Drawing.Size(354, 36)
        $lblBubble.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.5)
        $lblBubble.ForeColor = [System.Drawing.Color]::FromArgb(3, 105, 161)
        $lblBubble.BackColor = [System.Drawing.Color]::Transparent
        $pnlBubble.Controls.Add($lblBubble)

        $lblWarn = New-Object System.Windows.Forms.Label
        $lblWarn.Text = "${cBullet} Cerrar${cAacute} apps de fondo y har${cAacute} limpieza de RAM, DNS y overlays.${nl}${cBullet} Esta ventana se cierra sola al elegir (0 MB jugando)."
        $lblWarn.Location = New-Object System.Drawing.Point(120, 94)
        $lblWarn.Size = New-Object System.Drawing.Size(372, 34)
        $lblWarn.Font = New-Object System.Drawing.Font('Segoe UI', 8.2)
        $lblWarn.ForeColor = [System.Drawing.Color]::FromArgb(71, 85, 105)
        $form.Controls.Add($lblWarn)

        $chkAntigravity = $null
        $btnOffsetY = 138
        if ($antigravityRunning) {
            $chkAntigravity = New-Object System.Windows.Forms.CheckBox
            $chkAntigravity.Text = "Cerrar Antigravity y procesos Python/MCP (~1.6 GB RAM - evita crasheos)"
            $chkAntigravity.Checked = $true
            $chkAntigravity.Location = New-Object System.Drawing.Point(120, 134)
            $chkAntigravity.Size = New-Object System.Drawing.Size(372, 24)
            $chkAntigravity.Font = New-Object System.Drawing.Font('Segoe UI', 8.3)
            $chkAntigravity.ForeColor = [System.Drawing.Color]::FromArgb(153, 27, 27)
            $form.Controls.Add($chkAntigravity)
            $btnOffsetY = 166
        }

        $script:SelectedProfile = $null

        $btnUltra = New-Object System.Windows.Forms.Button
        $tagUltra = if ($lastChoice -eq 'ultra1080p30') { " [Anterior]" } else { "" }
        $btnUltra.Text = "Modo Ultra ${cDot} 1080p 30 FPS (Sombras, Luz y Texturas+)${tagUltra}"
        $btnUltra.Location = New-Object System.Drawing.Point(120, $btnOffsetY)
        $btnUltra.Size = New-Object System.Drawing.Size(372, 40)
        $btnUltra.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnUltra.FlatAppearance.BorderSize = 0
        $btnUltra.ForeColor = [System.Drawing.Color]::White
        $btnUltra.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.2)
        $btnUltra.BackColor = if ($lastChoice -eq 'ultra1080p30') { [System.Drawing.Color]::FromArgb(109, 40, 217) } else { [System.Drawing.Color]::FromArgb(88, 28, 135) }
        $btnUltra.Add_MouseEnter({ $lblBubble.Text = $msgUltra })
        $btnUltra.Add_MouseLeave({ $lblBubble.Text = $msgDefault })
        $btnUltra.Add_Click({
            $script:SelectedProfile = 'ultra1080p30'
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        })
        $form.Controls.Add($btnUltra)

        $btn1080 = New-Object System.Windows.Forms.Button
        $tag1080 = if ($lastChoice -eq '1080p30') { " [Anterior]" } else { "" }
        $btn1080.Text = "1080p ${cDot} 30 FPS (Equilibrado / VRAM-Safe)${tag1080}"
        $btn1080.Location = New-Object System.Drawing.Point(120, ($btnOffsetY + 48))
        $btn1080.Size = New-Object System.Drawing.Size(372, 40)
        $btn1080.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btn1080.FlatAppearance.BorderSize = 0
        $btn1080.ForeColor = [System.Drawing.Color]::White
        $btn1080.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btn1080.BackColor = if ($lastChoice -eq '1080p30') { [System.Drawing.Color]::FromArgb(14, 116, 144) } else { [System.Drawing.Color]::FromArgb(51, 65, 85) }
        $btn1080.Add_MouseEnter({ $lblBubble.Text = $msg1080 })
        $btn1080.Add_MouseLeave({ $lblBubble.Text = $msgDefault })
        $btn1080.Add_Click({
            $script:SelectedProfile = '1080p30'
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        })
        $form.Controls.Add($btn1080)

        $btn720 = New-Object System.Windows.Forms.Button
        $tag720 = if ($lastChoice -eq '720p60') { " [Anterior]" } else { "" }
        $btn720.Text = "720p ${cDot} 60 FPS (Fluidez / M${cIacute}nima VRAM)${tag720}"
        $btn720.Location = New-Object System.Drawing.Point(120, ($btnOffsetY + 96))
        $btn720.Size = New-Object System.Drawing.Size(372, 40)
        $btn720.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btn720.FlatAppearance.BorderSize = 0
        $btn720.ForeColor = [System.Drawing.Color]::White
        $btn720.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $btn720.BackColor = if ($lastChoice -eq '720p60') { [System.Drawing.Color]::FromArgb(14, 116, 144) } else { [System.Drawing.Color]::FromArgb(51, 65, 85) }
        $btn720.Add_MouseEnter({ $lblBubble.Text = $msg720 })
        $btn720.Add_MouseLeave({ $lblBubble.Text = $msgDefault })
        $btn720.Add_Click({
            $script:SelectedProfile = '720p60'
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        })
        $form.Controls.Add($btn720)

        $lblTip = New-Object System.Windows.Forms.Label
        $lblTip.Text = "Tip: haz clic en Oshawott para saludarlo"
        $lblTip.Location = New-Object System.Drawing.Point(120, ($btnOffsetY + 160))
        $lblTip.Size = New-Object System.Drawing.Size(188, 22)
        $lblTip.Font = New-Object System.Drawing.Font('Segoe UI Italic', 8)
        $lblTip.ForeColor = [System.Drawing.Color]::FromArgb(100, 116, 139)
        $form.Controls.Add($lblTip)

        $btnCancel = New-Object System.Windows.Forms.Button
        $btnCancel.Text = 'Cancelar (no tocar apps)'
        $btnCancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $btnCancel.Location = New-Object System.Drawing.Point(312, ($btnOffsetY + 152))
        $btnCancel.Size = New-Object System.Drawing.Size(180, 34)
        $btnCancel.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $form.Controls.Add($btnCancel)

        $form.AcceptButton = if ($lastChoice -eq 'ultra1080p30') { $btnUltra } elseif ($lastChoice -eq '720p60') { $btn720 } else { $btn1080 }
        $form.CancelButton = $btnCancel

        $script:AnimIdx = 0
        $script:BoostTicks = 0
        $animTimer = New-Object System.Windows.Forms.Timer
        $animTimer.Interval = 155
        $animTimer.Add_Tick({
            $script:SelfTestStats.Ticks++
            if ($frames.Count -gt 0) {
                $script:AnimIdx = ($script:AnimIdx + 1) % $frames.Count
                $pic.Image = $frames[$script:AnimIdx]
            }
            if ($script:BoostTicks -gt 0) {
                $script:BoostTicks--
                if ($script:BoostTicks -eq 0 -and $animTimer) {
                    $animTimer.Interval = 155
                }
            }
        })

        $triggerOshawottWave = {
            $lblBubble.Text = $msgClick
            $script:BoostTicks = 8
            $script:SelfTestStats.Clicked = $true
            if ($animTimer) { $animTimer.Interval = 95 }
        }
        $pic.Add_Click($triggerOshawottWave)

        $script:SelfTestStats.ControlsOk = (
            ($null -ne $lblTitle) -and ($null -ne $pnlBubble) -and ($null -ne $lblBubble) -and
            ($null -ne $btnUltra) -and ($null -ne $btn1080) -and ($null -ne $btn720) -and ($null -ne $btnCancel)
        )

        if ($SelfTestMode) {
            $script:TestElapsed = 0
            $selfTestTimer = New-Object System.Windows.Forms.Timer
            $selfTestTimer.Interval = 150
            $selfTestTimer.Add_Tick({
                $script:TestElapsed += 150
                if ($script:TestElapsed -ge 600 -and -not $script:SelfTestStats.Clicked) {
                    & $triggerOshawottWave
                }
                if ($script:TestElapsed -ge 1500) {
                    $selfTestTimer.Stop()
                    $form.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
                    $form.Close()
                }
            })
        }

        $form.Add_Shown({
            $form.Activate()
            $form.BringToFront()
            if ($lastChoice -eq 'ultra1080p30') { $btnUltra.Focus() } elseif ($lastChoice -eq '720p60') { $btn720.Focus() } else { $btn1080.Focus() }
            if ($animTimer -and $frames.Count -gt 0) { $animTimer.Start() }
            if ($selfTestTimer) { $selfTestTimer.Start() }
        })

        $res = $form.ShowDialog()
        $closeAntigravity = if ($chkAntigravity) { [bool]$chkAntigravity.Checked } else { $false }

        if ($SelfTestMode) {
            return $script:SelfTestStats
        }
        if ($res -ne [System.Windows.Forms.DialogResult]::OK) {
            return $null
        }
        return [PSCustomObject]@{
            Profile = $script:SelectedProfile
            CloseAntigravity = $closeAntigravity
        }
    } finally {
        if ($selfTestTimer) { try { $selfTestTimer.Stop(); $selfTestTimer.Dispose() } catch {} }
        if ($animTimer) { try { $animTimer.Stop(); $animTimer.Dispose() } catch {} }
        if ($form) { try { $form.Dispose() } catch {} }
        foreach ($f in $frames) { if ($f) { try { $f.Dispose() } catch {} } }
        if ($icoObj) { try { $icoObj.Dispose() } catch {} }
        [System.GC]::Collect()
    }
}

$excludeTrim = @(
    'ForzaHorizon4', 'steam', 'fh4-guardian',
    'Cynet*', 'cnwd', 'vanta*', 'osquery*', 'metalauncher', 'launcher', 'autoupdater',
    'netbird', 'Ditto*', 'Antigravity*',
    'Xbox*', 'Xbl*', 'GameInputRedistService',
    'dwm', 'audiodg', 'csrss', 'lsass', 'services', 'winlogon', 'wininit',
    'System', 'Idle', 'Memory Compression', 'Registry', 'SecurityHealth*',
    'RtkAudUService64', 'DtsApo4Service', 'IntelAudioService', 'SynTPEnh*', 'ElanTouchXiSvc'
)

function Invoke-TargetedTrim {
    $targetTrim = @(
        'steamwebhelper', 'msedgewebview2', 'SearchHost',
        'StartMenuExperienceHost', 'PhoneExperienceHost', 'LockApp',
        'WidgetService', 'ShellExperienceHost', 'SystemSettings',
        'ApplicationFrameHost'
    )
    foreach ($procName in $targetTrim) {
        Get-Process -Name $procName -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                if ($_.Handle -ne [IntPtr]::Zero) {
                    [void][RamTrimmer]::EmptyWorkingSet($_.Handle)
                }
            } catch {}
        }
    }
}

function Close-Targets {
    param([string[]]$Patterns, [switch]$GracefulFirst, [switch]$IgnoreExclude)
    $selfPid = $PID
    $targets = Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.Id -ne $selfPid -and
        (Test-MatchesPattern -Name $_.ProcessName -Patterns $Patterns) -and
        ($IgnoreExclude -or -not (Test-MatchesPattern -Name $_.ProcessName -Patterns $excludeTrim))
    }

    if ($GracefulFirst) {
        $closedAny = $false
        foreach ($proc in $targets) {
            if ($proc.MainWindowHandle -ne [IntPtr]::Zero) {
                [void]$proc.CloseMainWindow()
                $closedAny = $true
            }
        }
        if ($closedAny) { Start-Sleep -Seconds 5 }
    }

    foreach ($p in $Patterns) {
        if ($p -eq 'notepad') { continue }
        Get-Process -Name $p -ErrorAction SilentlyContinue | Where-Object {
            $_.Id -ne $selfPid -and ($IgnoreExclude -or -not (Test-MatchesPattern -Name $_.ProcessName -Patterns $excludeTrim))
        } | Stop-Process -Force -ErrorAction SilentlyContinue
    }
}

try {
    if ($SelfTest) {
        $st = Show-OshawottSelector -SelfTestMode
        $xmlUltra = Test-Fh4ProfileXml -XmlPath $profileUltraPath -Label 'ultra-1080p-30fps' -Contract 'Ultra'
        $xml1080  = Test-Fh4ProfileXml -XmlPath $profile1080Path  -Label '1080p-30fps' -Contract 'Safe'
        $xml720   = Test-Fh4ProfileXml -XmlPath $profile720Path   -Label '720p-60fps'  -Contract 'Safe'
        $guardianOk = Test-Path $guardianExe

        $liveCheckMsg = "omitido (no accesible)"
        $liveOk = $true
        try {
            if (Test-Path $fh4ConfigPath -ErrorAction Stop) {
                $liveSafe  = Test-Fh4ProfileXml -XmlPath $fh4ConfigPath -Label 'live-safe'  -Contract 'Safe'
                $liveUltra = Test-Fh4ProfileXml -XmlPath $fh4ConfigPath -Label 'live-ultra' -Contract 'Ultra'
                if ($liveSafe.Ok -or $liveUltra.Ok) {
                    $liveOk = $true
                    $liveCheckMsg = if ($liveUltra.Ok) { 'live: OK (Ultra)' } else { 'live: OK (Safe)' }
                } else {
                    $liveOk = $true
                    $liveCheckMsg = "live: personalizado (se sobrescribira al elegir perfil)"
                }
            }
        } catch {
            $liveCheckMsg = "omitido (sin permiso de lectura en sandbox)"
            $liveOk = $true
        }

        $allOk = ($st.Frames -eq 6) -and $st.ControlsOk -and $st.Clicked -and $xmlUltra.Ok -and $xml1080.Ok -and $xml720.Ok -and $guardianOk -and $liveOk
        Write-Output ("Frames={0} ControlsOk={1} Clicked={2} Ticks={3}" -f $st.Frames, $st.ControlsOk, $st.Clicked, $st.Ticks)
        Write-Output $xmlUltra.Detail
        Write-Output $xml1080.Detail
        Write-Output $xml720.Detail
        Write-Output ("LiveConfig: {0}" -f $liveCheckMsg)
        Write-Output ("GuardianExe={0}" -f $guardianOk)
        if ($allOk) {
            Write-Output "[SELF-TEST OK]"
            exit 0
        } else {
            Write-Output "[SELF-TEST FAIL]"
            exit 1
        }
    }

    # 0a. Evitar choque si Forza Horizon 4 ya esta abierto
    if (Get-Process -Name 'ForzaHorizon4' -ErrorAction SilentlyContinue) {
        try {
            $wsWarn = New-Object -ComObject WScript.Shell
            [void]$wsWarn.Popup("Forza Horizon 4 ya se est${cAacute} ejecutando.`nCi${cEacute}rralo antes de cambiar el perfil gr${cAacute}fico para evitar corrupci${cOacute}n de configuraci${cOacute}n.", 8, "Modo Juego v9", 48)
        } catch {}
        exit 0
    }

    # 0b. Selector visual con Oshawott animado ANTES de tocar nada
    $selection = Show-OshawottSelector
    if (-not $selection) {
        exit 0
    }
    $chosenProfile = $selection.Profile
    $shouldCloseAntigravity = [bool]$selection.CloseAntigravity
    try {
        [System.IO.File]::WriteAllText($lastProfilePath, $chosenProfile, [System.Text.UTF8Encoding]::new($false))
    } catch {}

    $freeBefore = Get-FreeRamMB
    $startTime = Get-Date
    $ws = $null
    try { $ws = New-Object -ComObject WScript.Shell } catch {}

    # 0c. Si Modo Apagon esta activo, desactivarlo para no capar CPU/GPU jugando
    $activeOut = (powercfg /getactivescheme) -join ' '
    if ($activeOut -match $apagonGuid -and (Test-Path $apagonScript)) {
        & $apagonScript -Action Disable
    }

    if ($chosenProfile -eq 'ultra1080p30' -and (-not $shouldCloseAntigravity) -and (Get-Process -Name 'Antigravity*' -ErrorAction SilentlyContinue) -and $ws) {
        $ansUltra = $ws.Popup("Modo Ultra 1080p necesita el m${cAacute}ximo VRAM_BUDGET posible.`n${cQOpen}Cerrar Antigravity ahora para evitar crasheos D3D?", 20, "Modo Juego v10 - Modo Ultra", 36)
        if ($ansUltra -eq 6) { $shouldCloseAntigravity = $true }
    }
    $vpnUp = [bool](Get-NetAdapter -Name 'ProTUN' -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
    if ($vpnUp -and $ws) {
        [void]$ws.Popup("Proton VPN est${cAacute} conectado (t${cUacute}nel ProTUN activo).`nDescon${cEacute}ctalo ahora para evitar cierres online y pulsa Aceptar.", 25, "Modo Juego v9 - Aviso VPN", 48)
    }

    # 2. Cierre de Antigravity + language_server_windows_x64 + Python/MCP integrado (libera VRAM WDDM)
    $antigravityState = 'Cerrado'
    if ($shouldCloseAntigravity) {
        Close-Targets -Patterns @('Antigravity*') -GracefulFirst -IgnoreExclude
        & taskkill.exe /F /T /IM Antigravity.exe 2>$null | Out-Null
        & taskkill.exe /F /T /IM language_server_windows_x64.exe 2>$null | Out-Null
        Get-Process -Name 'language_server*' -ErrorAction SilentlyContinue | ForEach-Object {
            & taskkill.exe /F /T /PID $_.Id 2>$null | Out-Null
        }
        & taskkill.exe /F /T /IM headroom.exe 2>$null | Out-Null
        Start-Sleep -Seconds 2
    } elseif (Get-Process -Name 'Antigravity*' -ErrorAction SilentlyContinue) {
        $antigravityState = 'Abierto'
        foreach ($agProc in @('Antigravity', 'language_server_windows_x64', 'language_server*', 'python')) {
            Get-Process -Name $agProc -ErrorAction SilentlyContinue | ForEach-Object {
                try {
                    if ($_.Handle -ne [IntPtr]::Zero) {
                        [void][RamTrimmer]::EmptyWorkingSet($_.Handle)
                    }
                } catch {}
            }
        }
    }

    # 3. Limpiar procesos huerfanos de MCP si Antigravity ya esta cerrado
    if (-not (Get-Process -Name 'Antigravity*' -ErrorAction SilentlyContinue)) {
        $orphans = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -match '^(python|node|cmd)\.exe$' -and
            $_.CommandLine -match 'headroom|context7-mcp|supabase-mcp|@upstash|graphify'
        }
        foreach ($o in $orphans) {
            & taskkill.exe /F /T /PID $o.ProcessId 2>$null | Out-Null
        }
    } else {
        $antigravityState = 'Abierto'
    }

    # 4. Aplicar el perfil elegido (ultra1080p30, 1080p-30fps o 720p-60fps) con validacion XML y respaldo previo
    $selectedXmlPath = if ($chosenProfile -eq 'ultra1080p30') {
        $profileUltraPath
    } elseif ($chosenProfile -eq '720p60') {
        $profile720Path
    } else {
        $profile1080Path
    }
    $profileLabel = if ($chosenProfile -eq 'ultra1080p30') {
        'Modo Ultra 1080p 30 FPS'
    } elseif ($chosenProfile -eq '720p60') {
        '720p 60 FPS'
    } else {
        '1080p 30 FPS'
    }
    $fh4ConfigDir    = Split-Path $fh4ConfigPath -Parent
    if ((Test-Path $fh4ConfigDir) -and (Test-Path $selectedXmlPath)) {
        try {
            $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            $autoBak = Join-Path $optDir "backup-v2\UserConfigSelections-pre-dual-profile.bak"
            if ((Test-Path $fh4ConfigPath) -and (-not (Test-Path $autoBak))) {
                $bakDir = Split-Path $autoBak -Parent
                if (-not (Test-Path $bakDir)) { New-Item -Path $bakDir -ItemType Directory -Force | Out-Null }
                Copy-Item -Path $fh4ConfigPath -Destination $autoBak -Force
            }
            $xmlTxt = [System.IO.File]::ReadAllText($selectedXmlPath, $utf8NoBom)
            [void][xml]$xmlTxt
            if (Test-Path $fh4ConfigPath) {
                $cfgItem = Get-Item -Path $fh4ConfigPath -Force -ErrorAction SilentlyContinue
                if ($cfgItem -and $cfgItem.IsReadOnly) {
                    $cfgItem.IsReadOnly = $false
                }
            }
            [System.IO.File]::WriteAllText($fh4ConfigPath, $xmlTxt, $utf8NoBom)
        } catch {}
    }

    # 4b. Ajustes HKCU sin admin para evitar conflictos DXGI/GameDVR sobre VRAM compartida
    $fh4ExePath = 'C:\Program Files (x86)\Steam\steamapps\common\ForzaHorizon4\ForzaHorizon4.exe'
    try {
        $gcsPath = 'HKCU:\System\GameConfigStore'
        if (-not (Test-Path $gcsPath)) { New-Item -Path $gcsPath -Force | Out-Null }
        Set-ItemProperty -Path $gcsPath -Name 'GameDVR_Enabled' -Value 0 -Type DWord -ErrorAction SilentlyContinue
        $gdvrPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
        if (-not (Test-Path $gdvrPath)) { New-Item -Path $gdvrPath -Force | Out-Null }
        Set-ItemProperty -Path $gdvrPath -Name 'AppCaptureEnabled' -Value 0 -Type DWord -ErrorAction SilentlyContinue
        $layersPath = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
        if (Test-Path $layersPath) {
            $curLayer = (Get-ItemProperty -Path $layersPath -Name $fh4ExePath -ErrorAction SilentlyContinue).$fh4ExePath
            if ($curLayer -and $curLayer -match 'DISABLEDXMAXIMIZEDWINDOWEDMODE') {
                $newLayer = ($curLayer -replace 'DISABLEDXMAXIMIZEDWINDOWEDMODE', '').Trim()
                if ($newLayer -eq '~' -or [string]::IsNullOrWhiteSpace($newLayer)) {
                    Remove-ItemProperty -Path $layersPath -Name $fh4ExePath -ErrorAction SilentlyContinue
                } else {
                    Set-ItemProperty -Path $layersPath -Name $fh4ExePath -Value $newLayer -Type String -ErrorAction SilentlyContinue
                }
            }
        }
        $dxPath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        if (-not (Test-Path $dxPath)) { New-Item -Path $dxPath -Force | Out-Null }
        Set-ItemProperty -Path $dxPath -Name $fh4ExePath -Value 'GpuPreference=2;AutoHDREnable=0;' -Type String -ErrorAction SilentlyContinue
    } catch {}

    # 5. Cierre de apps no esenciales en segundo plano (incluye residuos de jornada laboral y GPU/overlays)
    $closePatterns = @(
        'brave', 'chrome', 'msedge', 'msedgewebview2', 'SearchHost', 'StartMenuExperienceHost',
        'Counterz*', 'LogCounter', 'WhatsApp*', 'ODB-Client', 'PowerToys*', 'notepad',
        'OneDrive*', 'EpicGamesLauncher', 'Proton Drive', 'Gemini*', 'Claude*', 'cowork-svc',
        'Discord*', 'Spotify*', 'ms-teams*', 'Teams*', 'Slack*', 'Telegram*',
        'PhoneExperienceHost*', 'IntelGraphicsSoftware', 'WidgetBoard', 'WidgetService',
        'MicrosoftStartFeedProvider', 'CrossDeviceResume', 'HPMediaNetwork',
        'HPSystemEventUtilityBackground', 'HPSystemEventUtilityHost',
        'HpseuHostLauncher', 'DriverBooster*',
        'GameBar', 'GameBarFTServer', 'GameBarPresenceWriter', 'XboxPcApp*',
        'PresentMonService', 'CrashReportClient*',
        'SystemSettings', 'ShellExperienceHost', 'ApplicationFrameHost',
        'netbird-ui', 'GitHubDesktop', 'TextInputHost',
        'BraveUpdate', 'GoogleUpdate*', 'MicrosoftEdgeUpdate', 'LockApp'
    )

    Close-Targets -Patterns $closePatterns -GracefulFirst

    # 6. Limpieza de temporales desbloqueados en $env:TEMP y CEF GPUCache de FH4 (NUNCA GraphicsCache ni User_)
    $tempFreedMB = 0
    if ($env:TEMP -and (Test-Path $env:TEMP)) {
        $beforeBytes = (Get-ChildItem $env:TEMP -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer } | Measure-Object Length -Sum).Sum
        Get-ChildItem $env:TEMP -Force -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.Name -notmatch 'D3DSCache|ShaderCache') {
                try { Remove-Item $_.FullName -Recurse -Force -ErrorAction Stop } catch {}
            }
        }
        $afterBytes = (Get-ChildItem $env:TEMP -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer } | Measure-Object Length -Sum).Sum
        $tempFreedMB += [math]::Round([math]::Max(0, ($beforeBytes - $afterBytes)) / 1MB, 1)
    }
    $fh4CefGpuCache = Join-Path $env:LOCALAPPDATA 'ForzaHorizon4\cef\cache\GPUCache'
    if (Test-Path $fh4CefGpuCache) {
        try {
            $gpuBefore = (Get-ChildItem $fh4CefGpuCache -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer } | Measure-Object Length -Sum).Sum
            Get-ChildItem $fh4CefGpuCache -Force -ErrorAction SilentlyContinue | ForEach-Object {
                try { Remove-Item $_.FullName -Recurse -Force -ErrorAction Stop } catch {}
            }
            $gpuAfter = (Get-ChildItem $fh4CefGpuCache -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer } | Measure-Object Length -Sum).Sum
            $tempFreedMB += [math]::Round([math]::Max(0, ($gpuBefore - $gpuAfter)) / 1MB, 1)
        } catch {}
    }

    # 7. Recorte dirigido SOLO en procesos pesados prescindibles (sin tocar svchost, explorer ni ctfmon)
    Invoke-TargetedTrim
    [System.GC]::Collect()

    # 7b. Limpiar cache DNS stale de la jornada (evita timeout Teredo win1910.ipv6.microsoft.com)
    & ipconfig.exe /flushdns | Out-Null

    # 8. Arranque ligero de Steam verificando que realmente tenga -cef-disable-gpu
    $steamExe = "C:\Program Files (x86)\Steam\steam.exe"
    if (Get-Process -Name 'steam' -ErrorAction SilentlyContinue) {
        $whPrivMB = [math]::Round(((Get-Process -Name 'steamwebhelper' -ErrorAction SilentlyContinue | Measure-Object PrivateMemorySize64 -Sum).Sum) / 1MB)
        $hasDisableGpu = $false
        try {
            $steamCim = Get-CimInstance Win32_Process -Filter "Name='steam.exe'" -ErrorAction Stop | Select-Object -First 1
            if ($steamCim -and $steamCim.CommandLine -match '-cef-disable-gpu') {
                $hasDisableGpu = $true
            }
        } catch {}
        if (($whPrivMB -gt 80 -or -not $hasDisableGpu) -and (Test-Path $steamExe)) {
            & $steamExe -shutdown
            for ($i = 0; $i -lt 10; $i++) {
                Start-Sleep -Seconds 1
                if (-not (Get-Process -Name 'steam' -ErrorAction SilentlyContinue)) { break }
            }
            Get-Process -Name 'steam','steamwebhelper' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 1
        }
    }

    if (Test-Path $steamExe) {
        Start-Process $steamExe -ArgumentList "-silent -nofriendsui -nochatui -cef-disable-gpu -cef-disable-gpu-compositing -applaunch 1293830"
    } else {
        Start-Process "steam://rungameid/1293830"
    }

    # 9. Cerrar guardian huerfano previo y lanzar nuevo guardian nativo C# (~4 MB RAM)
    Get-Process -Name 'fh4-guardian' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 300
    if (Test-Path $guardianExe) {
        Start-Process -FilePath $guardianExe -WindowStyle Hidden
    }

    Start-Sleep -Seconds 2
    $freeAfter = Get-FreeRamMB
    $utf8NoBomLog = New-Object System.Text.UTF8Encoding($false)
    $logLine = ("[{0}] v11: Lanzado FH4 ({1}) + Guardian nativo. Antigravity={2} Antes={3}MB Despues={4}MB Limpiado={5}MB" -f $startTime.ToString("yyyy-MM-dd HH:mm:ss"), $profileLabel, $antigravityState, $freeBefore, $freeAfter, $tempFreedMB)
    [System.IO.File]::AppendAllText($logPath, $logLine + [Environment]::NewLine, $utf8NoBomLog)

    if ($ws) {
        $msg = "Perfil aplicado: $profileLabel (v11 Anti-Stutter)`nAntigravity: $antigravityState`nRAM libre antes: $freeBefore MB`nRAM libre ahora: $freeAfter MB`nTemporales limpiados: $tempFreedMB MB`nGuardi${cAacute}n nativo v11 activo (AboveNormal, 520MB/90s)."
        [void]$ws.Popup($msg, 5, "Modo Juego v11", 64)
    }
} finally {
    if ($mutex) {
        try { $mutex.ReleaseMutex() } catch {}
        $mutex.Dispose()
    }
}