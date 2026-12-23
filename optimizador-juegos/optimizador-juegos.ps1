param(
    [switch]$SelfTest
)

$ErrorActionPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$appDir = if ($PSScriptRoot) { $PSScriptRoot } else { 'C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\optimizador-juegos' }
$analyzerPath = Join-Path $appDir 'GameAnalyzer.ps1'
$guardianExe  = Join-Path $appDir 'universal-game-guardian.exe'
$pngPath      = Join-Path $appDir 'togekiss-preview.png'
$icoPath      = Join-Path $appDir 'togekiss-optimizador.ico'
$fh4Launcher  = Join-Path (Split-Path $appDir -Parent) 'modo-juego.ps1'
$logPath      = Join-Path $appDir 'optimizador-juegos.log'

# Unicode escapes (100% ASCII-safe in PowerShell 5.1)
$cQOpen    = [char]0x00BF
$cExclOpen = [char]0x00A1
$cAacute   = [char]0x00E1
$cEacute   = [char]0x00E9
$cIacute   = [char]0x00ED
$cOacute   = [char]0x00F3
$cUacute   = [char]0x00FA
$cNtilde   = [char]0x00F1
$cDot      = [char]0x00B7

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\OptimizadorUniversalJuegosV1', [ref]$createdNew)
if (-not $createdNew) {
    if (-not $SelfTest) {
        try {
            $ws = New-Object -ComObject WScript.Shell
            [void]$ws.Popup("El Optimizador de Juegos ya est${cAacute} abierto.", 3, 'Togekiss Game Optimizer', 64)
        } catch {}
    }
    exit 0
}

if (Test-Path $analyzerPath) {
    . $analyzerPath
}

function New-TogekissFrame {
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

        $sf = [math]::Max(0.68, 1.0 + ($OffsetY * 0.035))
        $sw = [float](48.0 * $sf)
        $sh = [float](8.0 * $sf)
        $shBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(30, 56, 189, 248))
        try {
            $g.FillEllipse($shBrush, [float](($Size - $sw) / 2.0), [float]($Size - 11.0), $sw, $sh)
        } finally {
            $shBrush.Dispose()
        }

        $drawSz = [float]($Size - 14)
        $st = $g.Save()
        $g.TranslateTransform([float]($Size / 2.0), [float]($Size / 2.0 + $OffsetY))
        $g.RotateTransform($AngleDeg)
        $g.ScaleTransform($ScaleX, $ScaleY)
        $g.DrawImage($SrcImage, [float](-$drawSz / 2.0), [float](-$drawSz / 2.0), $drawSz, $drawSz)
        $g.Restore($st)

        $goldBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(225, 250, 204, 21))
        $cyanBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(225, 56, 189, 248))
        try {
            $y1 = [float](22 - (($Step * 3) % 14))
            $g.FillRectangle($goldBrush, 8, $y1, 4, 4)
            $y2 = [float](36 - ((($Step + 3) * 3) % 16))
            $g.FillRectangle($cyanBrush, [float]($Size - 13), $y2, 4, 4)
        } finally {
            $goldBrush.Dispose()
            $cyanBrush.Dispose()
        }
    } finally {
        $g.Dispose()
    }
    return $bmp
}

function Load-TogekissFrames {
    $arr = @()
    if (-not (Test-Path $pngPath)) { return $arr }
    $ms = $null
    $src = $null
    try {
        $bytes = [System.IO.File]::ReadAllBytes($pngPath)
        $ms = New-Object System.IO.MemoryStream(,$bytes)
        $src = [System.Drawing.Image]::FromStream($ms)
        $arr = @(
            (New-TogekissFrame -SrcImage $src -Size 96 -OffsetY 0  -AngleDeg 0  -ScaleX 1.00 -ScaleY 1.00 -Step 0),
            (New-TogekissFrame -SrcImage $src -Size 96 -OffsetY -3 -AngleDeg -3 -ScaleX 1.02 -ScaleY 0.98 -Step 1),
            (New-TogekissFrame -SrcImage $src -Size 96 -OffsetY -7 -AngleDeg -2 -ScaleX 1.03 -ScaleY 0.97 -Step 2),
            (New-TogekissFrame -SrcImage $src -Size 96 -OffsetY -5 -AngleDeg 2  -ScaleX 1.00 -ScaleY 1.01 -Step 3),
            (New-TogekissFrame -SrcImage $src -Size 96 -OffsetY -2 -AngleDeg 3  -ScaleX 0.99 -ScaleY 1.02 -Step 4),
            (New-TogekissFrame -SrcImage $src -Size 96 -OffsetY -4 -AngleDeg 0  -ScaleX 1.01 -ScaleY 0.99 -Step 5)
        )
    } catch {} finally {
        if ($src) { try { $src.Dispose() } catch {} }
        if ($ms)  { try { $ms.Dispose() } catch {} }
    }
    return $arr
}

function Close-BackgroundAppsForGame {
    param([bool]$CloseAntigravity = $false, [bool]$LightMode = $false)
    if ($LightMode) {
        $names = @('WidgetBoard', 'WidgetService', 'BraveUpdate', 'GoogleUpdate', 'MicrosoftEdgeUpdate', 'GameBar', 'GameBarFTServer')
    } else {
        $names = @(
            'brave', 'chrome', 'msedge', 'msedgewebview2', 'SearchHost', 'StartMenuExperienceHost',
            'WhatsApp*', 'OneDrive*', 'Discord*', 'Spotify*', 'Teams*', 'ms-teams*',
            'WidgetBoard', 'WidgetService', 'PhoneExperienceHost*', 'CrossDeviceResume',
            'GameBar', 'GameBarFTServer', 'GameBarPresenceWriter', 'XboxPcApp*',
            'BraveUpdate', 'GoogleUpdate*', 'MicrosoftEdgeUpdate', 'PresentMonService'
        )
    }
    foreach ($n in $names) {
        Get-Process -Name $n -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }
    if ($CloseAntigravity) {
        Get-Process -Name 'Antigravity*' -ErrorAction SilentlyContinue | ForEach-Object { try { [void]$_.CloseMainWindow() } catch {} }
        Start-Sleep -Seconds 2
        & taskkill.exe /F /T /IM Antigravity.exe 2>$null | Out-Null
        & taskkill.exe /F /T /IM language_server_windows_x64.exe 2>$null | Out-Null
        Get-Process -Name 'language_server*' -ErrorAction SilentlyContinue | ForEach-Object { & taskkill.exe /F /T /PID $_.Id 2>$null | Out-Null }
        & taskkill.exe /F /T /IM headroom.exe 2>$null | Out-Null
    }
    & ipconfig.exe /flushdns | Out-Null
}

function Show-TogekissWindow {
    param([switch]$SelfTestMode)

    [System.Windows.Forms.Application]::EnableVisualStyles()
    $games = @(Get-InstalledGames)
    $agRunning = [bool](Get-Process -Name 'Antigravity*', 'language_server*' -ErrorAction SilentlyContinue)

    $frames = @()
    $icoObj = $null
    $form = $null
    $animTimer = $null
    $testTimer = $null

    $script:GameList = $games
    $script:SelfTestStats = [PSCustomObject]@{
        Frames = 0
        ControlsOk = $false
        Clicked = $false
        Ticks = 0
        GamesFound = $games.Count
        MK11Detected = $false
    }
    foreach ($g in $games) {
        if ($g.Name -match 'Mortal Kombat 11') { $script:SelfTestStats.MK11Detected = $true }
    }

    try {
        $frames = Load-TogekissFrames
        $script:SelfTestStats.Frames = $frames.Count

        $form = New-Object System.Windows.Forms.Form
        $form.Text = "Optimizador Universal de Juegos ${cDot} Togekiss"
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.TopMost = $true
        $form.ClientSize = New-Object System.Drawing.Size(590, 444)
        $form.BackColor = [System.Drawing.Color]::White
        $form.Font = New-Object System.Drawing.Font('Segoe UI', 9.2)

        if (Test-Path $icoPath) {
            try { $icoObj = New-Object System.Drawing.Icon($icoPath); $form.Icon = $icoObj } catch {}
        }

        $pic = New-Object System.Windows.Forms.PictureBox
        $pic.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::CenterImage
        $pic.Location = New-Object System.Drawing.Point(16, 14)
        $pic.Size = New-Object System.Drawing.Size(96, 96)
        $pic.Cursor = [System.Windows.Forms.Cursors]::Hand
        if ($frames.Count -gt 0) { $pic.Image = $frames[0] }
        $form.Controls.Add($pic)

        $lblTitle = New-Object System.Windows.Forms.Label
        $lblTitle.Text = "${cExclOpen}Hola, Joseph! Optimizador Universal de Juegos"
        $lblTitle.Location = New-Object System.Drawing.Point(122, 14)
        $lblTitle.Size = New-Object System.Drawing.Size(448, 26)
        $lblTitle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 11.2)
        $lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
        $form.Controls.Add($lblTitle)

        $pnlBubble = New-Object System.Windows.Forms.Panel
        $pnlBubble.Location = New-Object System.Drawing.Point(122, 44)
        $pnlBubble.Size = New-Object System.Drawing.Size(448, 58)
        $pnlBubble.BackColor = [System.Drawing.Color]::FromArgb(240, 249, 255)
        $pnlBubble.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $form.Controls.Add($pnlBubble)

        $lblBubble = New-Object System.Windows.Forms.Label
        $lblBubble.Text = "Togekiss analiza el motor gr${cAacute}fico, la API y los archivos de cada juego para elegir el mejor guardi${cAacute}n y los ajustes m${cAacute}s fluidos en tu iGPU."
        $lblBubble.Location = New-Object System.Drawing.Point(8, 6)
        $lblBubble.Size = New-Object System.Drawing.Size(430, 44)
        $lblBubble.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.4)
        $lblBubble.ForeColor = [System.Drawing.Color]::FromArgb(3, 105, 161)
        $pnlBubble.Controls.Add($lblBubble)

        $lblGame = New-Object System.Windows.Forms.Label
        $lblGame.Text = "Juego detectado:"
        $lblGame.Location = New-Object System.Drawing.Point(20, 122)
        $lblGame.Size = New-Object System.Drawing.Size(115, 22)
        $lblGame.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.0)
        $form.Controls.Add($lblGame)

        $cmbGames = New-Object System.Windows.Forms.ComboBox
        $cmbGames.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
        $cmbGames.Location = New-Object System.Drawing.Point(138, 118)
        $cmbGames.Size = New-Object System.Drawing.Size(296, 28)
        foreach ($g in $script:GameList) {
            [void]$cmbGames.Items.Add("$($g.Name) [$($g.Source)]")
        }
        $form.Controls.Add($cmbGames)

        $btnBrowse = New-Object System.Windows.Forms.Button
        $btnBrowse.Text = "Elegir .exe..."
        $btnBrowse.Location = New-Object System.Drawing.Point(442, 117)
        $btnBrowse.Size = New-Object System.Drawing.Size(128, 28)
        $form.Controls.Add($btnBrowse)

        $pnlInfo = New-Object System.Windows.Forms.Panel
        $pnlInfo.Location = New-Object System.Drawing.Point(20, 156)
        $pnlInfo.Size = New-Object System.Drawing.Size(550, 120)
        $pnlInfo.BackColor = [System.Drawing.Color]::FromArgb(248, 250, 252)
        $pnlInfo.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $form.Controls.Add($pnlInfo)

        $lblInfo = New-Object System.Windows.Forms.Label
        $lblInfo.Location = New-Object System.Drawing.Point(12, 10)
        $lblInfo.Size = New-Object System.Drawing.Size(526, 100)
        $lblInfo.Font = New-Object System.Drawing.Font('Consolas', 8.5)
        $lblInfo.ForeColor = [System.Drawing.Color]::FromArgb(30, 41, 59)
        $pnlInfo.Controls.Add($lblInfo)

        $radBalanced = New-Object System.Windows.Forms.RadioButton
        $radBalanced.Text = "Calidad Estable (Visual + Fluidez)"
        $radBalanced.Checked = $true
        $radBalanced.Location = New-Object System.Drawing.Point(22, 286)
        $radBalanced.Size = New-Object System.Drawing.Size(250, 24)
        $form.Controls.Add($radBalanced)

        $radComp = New-Object System.Windows.Forms.RadioButton
        $radComp.Text = "Competitivo / M${cAacute}ximo FPS"
        $radComp.Location = New-Object System.Drawing.Point(290, 286)
        $radComp.Size = New-Object System.Drawing.Size(250, 24)
        $form.Controls.Add($radComp)

        $chkDumps = New-Object System.Windows.Forms.CheckBox
        $chkDumps.Text = "Limpiar archivos crash dump (.dmp viejos, nunca partidas)"
        $chkDumps.Checked = $true
        $chkDumps.Location = New-Object System.Drawing.Point(22, 314)
        $chkDumps.Size = New-Object System.Drawing.Size(370, 22)
        $chkDumps.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
        $form.Controls.Add($chkDumps)

        $chkCloseAg = New-Object System.Windows.Forms.CheckBox
        $chkCloseAg.Text = "Cerrar Antigravity/MCP antes de jugar (+1.6 GB RAM)"
        $chkCloseAg.Checked = $agRunning
        $chkCloseAg.Enabled = $agRunning
        $chkCloseAg.Location = New-Object System.Drawing.Point(22, 338)
        $chkCloseAg.Size = New-Object System.Drawing.Size(390, 22)
        $chkCloseAg.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
        $chkCloseAg.ForeColor = [System.Drawing.Color]::FromArgb(153, 27, 27)
        $form.Controls.Add($chkCloseAg)

        $btnLaunch = New-Object System.Windows.Forms.Button
        $btnLaunch.Text = "Optimizar Config + Lanzar con Guardi${cAacute}n"
        $btnLaunch.Location = New-Object System.Drawing.Point(20, 372)
        $btnLaunch.Size = New-Object System.Drawing.Size(276, 46)
        $btnLaunch.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnLaunch.FlatAppearance.BorderSize = 0
        $btnLaunch.BackColor = [System.Drawing.Color]::FromArgb(2, 132, 199)
        $btnLaunch.ForeColor = [System.Drawing.Color]::White
        $btnLaunch.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.4)
        $form.Controls.Add($btnLaunch)

        $btnOnlyOpt = New-Object System.Windows.Forms.Button
        $btnOnlyOpt.Text = "Solo Optimizar"
        $btnOnlyOpt.Location = New-Object System.Drawing.Point(306, 372)
        $btnOnlyOpt.Size = New-Object System.Drawing.Size(128, 46)
        $btnOnlyOpt.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnOnlyOpt.FlatAppearance.BorderSize = 0
        $btnOnlyOpt.BackColor = [System.Drawing.Color]::FromArgb(16, 185, 129)
        $btnOnlyOpt.ForeColor = [System.Drawing.Color]::White
        $btnOnlyOpt.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.0)
        $form.Controls.Add($btnOnlyOpt)

        $btnRestore = New-Object System.Windows.Forms.Button
        $btnRestore.Text = "Restaurar .bak"
        $btnRestore.Location = New-Object System.Drawing.Point(444, 372)
        $btnRestore.Size = New-Object System.Drawing.Size(126, 46)
        $btnRestore.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $form.Controls.Add($btnRestore)

        $updateInfo = {
            if ($cmbGames.SelectedIndex -lt 0 -or $cmbGames.SelectedIndex -ge $script:GameList.Count) {
                $lblInfo.Text = "No hay juegos seleccionados. Pulsa 'Elegir .exe...' para analizar cualquiera."
                return
            }
            $g = $script:GameList[$cmbGames.SelectedIndex]
            $nl = [Environment]::NewLine
            $bakTxt = if ($g.HasBackup) { 'Si (listo para restaurar)' } else { 'Se creara al optimizar' }
            $lblInfo.Text = "Motor   : $($g.Engine)${nl}API     : $($g.ApiHint)${nl}Guardian: $($g.GuardianDesc)${nl}Backup  : $bakTxt${nl}Plan    : $($g.Notes)"
            $btnRestore.Enabled = [bool]$g.HasBackup
            if ($g.DumpMB -gt 0) {
                $chkDumps.Text = "Limpiar crash dumps (.dmp: $($g.DumpMB) MB recuperables)"
            } else {
                $chkDumps.Text = "Limpiar archivos crash dump (.dmp viejos, nunca partidas)"
            }
        }

        $cmbGames.Add_SelectedIndexChanged($updateInfo)

        $btnBrowse.Add_Click({
            $ofd = New-Object System.Windows.Forms.OpenFileDialog
            $ofd.Filter = "Ejecutables (*.exe)|*.exe"
            $ofd.Title = "Selecciona el ejecutable principal del juego"
            if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $selExe = $ofd.FileName
                $selDir = Split-Path $selExe -Parent
                $selName = [System.IO.Path]::GetFileNameWithoutExtension($selExe)
                $analyzed = Get-GameProfileAnalysis -Name $selName -InstallDir $selDir -ExePath $selExe -Source 'Manual'
                $script:GameList += $analyzed
                [void]$cmbGames.Items.Add("$($analyzed.Name) [Manual]")
                $cmbGames.SelectedIndex = $cmbGames.Items.Count - 1
            }
        })

        $btnOnlyOpt.Add_Click({
            if ($cmbGames.SelectedIndex -lt 0) { return }
            $g = $script:GameList[$cmbGames.SelectedIndex]
            if ($g.ConfigKind -eq 'ForzaTech' -and (Test-Path $fh4Launcher)) {
                $lblBubble.Text = "Forza Horizon 4 ya usa su lanzador dedicado Modo Juego v11 (Oshawott)."
                return
            }
            $preset = if ($radComp.Checked) { 'Competitive' } else { 'Balanced' }
            $summary = Apply-GameOptimization -Game $g -Preset $preset -CleanDumps:([bool]$chkDumps.Checked)
            $g.HasBackup = $true
            & $updateInfo
            $lblBubble.Text = "${cExclOpen}Optimizado! $summary"
        })

        $btnRestore.Add_Click({
            if ($cmbGames.SelectedIndex -lt 0) { return }
            $g = $script:GameList[$cmbGames.SelectedIndex]
            $cnt = Restore-GameOptimization -Game $g
            $lblBubble.Text = "Se restauraron $cnt archivo(s) de configuraci${cOacute}n original (.bak)."
        })

        $btnLaunch.Add_Click({
            if ($cmbGames.SelectedIndex -lt 0) { return }
            $g = $script:GameList[$cmbGames.SelectedIndex]
            if ($g.ConfigKind -eq 'ForzaTech' -and (Test-Path $fh4Launcher)) {
                Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $fh4Launcher)
                $form.Close()
                return
            }
            $preset = if ($radComp.Checked) { 'Competitive' } else { 'Balanced' }
            $null = Apply-GameOptimization -Game $g -Preset $preset -CleanDumps:([bool]$chkDumps.Checked)
            $light = ($g.GuardianMode -eq 'IndieLight')
            Close-BackgroundAppsForGame -CloseAntigravity:([bool]$chkCloseAg.Checked) -LightMode:$light

            if ($g.Source -eq 'Steam' -and $g.AppId) {
                $steamExe = 'C:\Program Files (x86)\Steam\steam.exe'
                if (Test-Path $steamExe) {
                    Start-Process $steamExe -ArgumentList "-silent -nofriendsui -nochatui -cef-disable-gpu -cef-disable-gpu-compositing -applaunch $($g.AppId)"
                } else {
                    Start-Process "steam://rungameid/$($g.AppId)"
                }
            } elseif ($g.ExePath -and (Test-Path $g.ExePath)) {
                Start-Process -FilePath $g.ExePath -WorkingDirectory (Split-Path $g.ExePath -Parent)
            }

            if (Test-Path $guardianExe) {
                Start-Process -FilePath $guardianExe -WindowStyle Hidden -ArgumentList @('--exe', $g.ExeName, '--label', $g.Name, '--mode', $g.GuardianMode)
            }

            $form.Close()
        })

        if ($cmbGames.Items.Count -gt 0) {
            # Prefer non-FH4 game by default (e.g., MK11) so this tool shines on other games
            $pick = 0
            for ($i = 0; $i -lt $script:GameList.Count; $i++) {
                if ($script:GameList[$i].ConfigKind -ne 'ForzaTech') { $pick = $i; break }
            }
            $cmbGames.SelectedIndex = $pick
        } else {
            & $updateInfo
        }

        $script:AnimIdx = 0
        $animTimer = New-Object System.Windows.Forms.Timer
        $animTimer.Interval = 155
        $animTimer.Add_Tick({
            $script:SelfTestStats.Ticks++
            if ($frames.Count -gt 0) {
                $script:AnimIdx = ($script:AnimIdx + 1) % $frames.Count
                $pic.Image = $frames[$script:AnimIdx]
            }
        })

        $clickTogekiss = {
            $lblBubble.Text = "${cExclOpen}Togekiss! Tu PC va a volar con cada juego bien afinado, Joseph."
            $script:SelfTestStats.Clicked = $true
        }
        $pic.Add_Click($clickTogekiss)

        $script:SelfTestStats.ControlsOk = (
            ($null -ne $cmbGames) -and ($null -ne $btnLaunch) -and ($null -ne $btnOnlyOpt) -and
            ($null -ne $btnRestore) -and ($null -ne $lblInfo) -and ($null -ne $lblBubble)
        )

        if ($SelfTestMode) {
            $script:TestMs = 0
            $testTimer = New-Object System.Windows.Forms.Timer
            $testTimer.Interval = 150
            $testTimer.Add_Tick({
                $script:TestMs += 150
                if ($script:TestMs -ge 450 -and -not $script:SelfTestStats.Clicked) { & $clickTogekiss }
                if ($script:TestMs -ge 1350) {
                    $testTimer.Stop()
                    $form.Close()
                }
            })
        }

        $form.Add_Shown({
            $form.Activate()
            $form.BringToFront()
            if ($frames.Count -gt 0) { $animTimer.Start() }
            if ($testTimer) { $testTimer.Start() }
        })

        $null = $form.ShowDialog()
        if ($SelfTestMode) { return $script:SelfTestStats }
    } finally {
        if ($testTimer) { try { $testTimer.Stop(); $testTimer.Dispose() } catch {} }
        if ($animTimer) { try { $animTimer.Stop(); $animTimer.Dispose() } catch {} }
        if ($form) { try { $form.Dispose() } catch {} }
        foreach ($f in $frames) { if ($f) { try { $f.Dispose() } catch {} } }
        if ($icoObj) { try { $icoObj.Dispose() } catch {} }
        [System.GC]::Collect()
    }
}

try {
    if ($SelfTest) {
        $st = Show-TogekissWindow -SelfTestMode
        $gOk = Test-Path $guardianExe
        Write-Output ("Frames={0} ControlsOk={1} Clicked={2} Ticks={3} GamesFound={4} MK11Detected={5} GuardianExe={6}" -f $st.Frames, $st.ControlsOk, $st.Clicked, $st.Ticks, $st.GamesFound, $st.MK11Detected, $gOk)
        if ($st.Frames -eq 6 -and $st.ControlsOk -and $st.Clicked -and $gOk -and $st.GamesFound -ge 1) {
            Write-Output '[SELF-TEST OK]'
            exit 0
        }
        Write-Output '[SELF-TEST FAIL]'
        exit 1
    }

    Show-TogekissWindow
} finally {
    if ($mutex) {
        try { $mutex.ReleaseMutex() } catch {}
        $mutex.Dispose()
    }
}
