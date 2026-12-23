param([switch]$SelfTest)

$ErrorActionPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
try { Add-Type -AssemblyName UIAutomationClient -ErrorAction Stop } catch {}
try { Add-Type -AssemblyName UIAutomationTypes -ErrorAction Stop } catch {}

$optDir = if ($PSScriptRoot) { $PSScriptRoot } else { "C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram" }
$piplupIcoPath = Join-Path $optDir "piplup-trabajo.ico"
$piplupPngPath = Join-Path $optDir "piplup-preview.png"
$workUrlsLocalPath = Join-Path $optDir "work-urls.local.json"
$workUrlsExamplePath = Join-Path $optDir "work-urls.example.json"
$backupDir = Join-Path $optDir "backup-v2"
$bravePrefsPath = Join-Path $env:LOCALAPPDATA "BraveSoftware\Brave-Browser\User Data\Profile 4\Preferences"
$bravePrefsBackup = Join-Path $backupDir "brave-profile4-preferences.bak"
$aotExePath = Join-Path $env:LOCALAPPDATA "PowerToys\PowerToys.AlwaysOnTop.exe"
$notepadExePath = "C:\Windows\System32\notepad.exe"

# Unicode escapes (PowerShell 5.1 safe, file stays 100% pure ASCII)
$cExclOpen = [char]0x00A1 # inverted !
$cAacute   = [char]0x00E1 # a acute
$cEacute   = [char]0x00E9 # e acute
$cIacute   = [char]0x00ED # i acute
$cOacute   = [char]0x00F3 # o acute
$cUacute   = [char]0x00FA # u acute
$cNtilde   = [char]0x00F1 # n tilde
$cDot      = [char]0x00B7 # middle dot
$cArrow    = [char]0x2192 # right arrow

$mutex = $null
if (-not $SelfTest) {
    $createdNew = $false
    $mutex = New-Object System.Threading.Mutex($true, "Local\ModoTrabajoLauncherV3", [ref]$createdNew)
    if (-not $createdNew) {
        exit 0
    }
}

try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Threading;

public static class WorkWin32 {
    public const int GWL_EXSTYLE = -20;
    public const int WS_EX_TOPMOST = 0x0008;
    public const int SW_RESTORE = 9;
    public const uint SWP_NOSIZE = 0x0001;
    public const uint SWP_NOMOVE = 0x0002;
    public static readonly IntPtr HWND_TOPMOST = new IntPtr(-1);
    private const byte VK_LWIN = 0x5B;
    private const byte VK_LCONTROL = 0xA2;
    private const byte VK_T = 0x54;
    private const uint KEYEVENTF_KEYUP = 0x0002;

    [DllImport("psapi.dll", SetLastError = true)]
    public static extern bool EmptyWorkingSet(IntPtr hProcess);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern int GetWindowLong(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

    [DllImport("user32.dll")]
    private static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    public static bool IsWindowTopMost(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return false;
        int exStyle = GetWindowLong(hWnd, GWL_EXSTYLE);
        return (exStyle & WS_EX_TOPMOST) != 0;
    }

    public static bool ForceTopMost(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return false;
        return SetWindowPos(hWnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE);
    }

    public static void SendWinCtrlT() {
        try {
            keybd_event(VK_LWIN, 0, 0, UIntPtr.Zero);
            keybd_event(VK_LCONTROL, 0, 0, UIntPtr.Zero);
            Thread.Sleep(40);
            keybd_event(VK_T, 0, 0, UIntPtr.Zero);
            Thread.Sleep(60);
        } finally {
            keybd_event(VK_T, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
            keybd_event(VK_LCONTROL, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
            keybd_event(VK_LWIN, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
        }
    }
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

function Get-WorkUrls {
    $defaultUrls = @("https://mail.google.com/mail/u/0/#inbox")
    $cfgFile = if (Test-Path $workUrlsLocalPath) { $workUrlsLocalPath } elseif (Test-Path $workUrlsExamplePath) { $workUrlsExamplePath } else { $null }
    if ($cfgFile) {
        try {
            $parsedUrls = (Get-Content -Path $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json).urls
            if ($parsedUrls -and $parsedUrls.Count -gt 0) {
                return @($parsedUrls)
            }
        } catch {}
    }
    return $defaultUrls
}

function Get-BraveProfile4Processes {
    $procs = Get-CimInstance Win32_Process -Filter "Name='brave.exe'" -ErrorAction SilentlyContinue
    if (-not $procs) { return @() }
    return @($procs | Where-Object {
        $_.CommandLine -and ($_.CommandLine -match '--profile-directory=(?:"Profile 4"|''Profile 4''|Profile 4)(?:\s|$)')
    })
}

function Enable-BraveProfile4AutoSignIn {
    if (-not (Test-Path $bravePrefsPath)) { return $false }
    try {
        if (-not (Test-Path $backupDir)) {
            $null = New-Item -ItemType Directory -Path $backupDir -Force
        }
        if (-not (Test-Path $bravePrefsBackup)) {
            Copy-Item -Path $bravePrefsPath -Destination $bravePrefsBackup -Force
        }
        $raw = Get-Content -Path $bravePrefsPath -Raw -Encoding UTF8
        $json = $raw | ConvertFrom-Json
        $changed = $false
        if ($json.credentials_enable_service -ne $true) {
            if ($json.PSObject.Properties['credentials_enable_service']) {
                $json.credentials_enable_service = $true
            } else {
                $json | Add-Member -NotePropertyName 'credentials_enable_service' -NotePropertyValue $true
            }
            $changed = $true
        }
        if ($json.credentials_enable_autosignin -ne $true) {
            if ($json.PSObject.Properties['credentials_enable_autosignin']) {
                $json.credentials_enable_autosignin = $true
            } else {
                $json | Add-Member -NotePropertyName 'credentials_enable_autosignin' -NotePropertyValue $true
            }
            $changed = $true
        }
        if ($changed) {
            $outJson = $json | ConvertTo-Json -Depth 100 -Compress
            $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($bravePrefsPath, $outJson, $utf8NoBom)
        }
        return $true
    } catch {
        return $false
    }
}

function Invoke-SafeTeramindAutoLogin {
    # Only interacts when an actual password Edit control is present on the page (never sends blind Enter on #/clock).
    try {
        $autoRoot = [System.Windows.Automation.AutomationElement]::RootElement
        if (-not $autoRoot) { return "skip" }

        $bravePids = @(Get-BraveProfile4Processes | ForEach-Object { [int]$_.ProcessId })
        if ($bravePids.Count -eq 0) {
            $bravePids = @(Get-Process -Name 'brave' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | ForEach-Object { $_.Id })
        }

        $deadline = (Get-Date).AddMilliseconds(5200)
        Start-Sleep -Milliseconds 1200

        while ((Get-Date) -lt $deadline) {
            [System.Windows.Forms.Application]::DoEvents()
            $braveWindows = Get-Process -Name 'brave' -ErrorAction SilentlyContinue | Where-Object {
                $_.MainWindowHandle -ne [IntPtr]::Zero -and ($bravePids.Count -eq 0 -or $bravePids -contains $_.Id -or $_.MainWindowTitle -match 'Teramind|Login|Sign in|Brave')
            }
            foreach ($bw in $braveWindows) {
                $winEl = $null
                try { $winEl = [System.Windows.Automation.AutomationElement]::FromHandle($bw.MainWindowHandle) } catch {}
                if (-not $winEl) { continue }

                $pwCond = New-Object System.Windows.Automation.AndCondition(
                    (New-Object System.Windows.Automation.PropertyCondition(
                        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                        [System.Windows.Automation.ControlType]::Edit
                    )),
                    (New-Object System.Windows.Automation.PropertyCondition(
                        [System.Windows.Automation.AutomationElement]::IsPasswordProperty,
                        $true
                    ))
                )
                $pwEl = $winEl.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $pwCond)
                if ($pwEl) {
                    Start-Sleep -Milliseconds 450
                    [System.Windows.Forms.Application]::DoEvents()

                    $btnCond = New-Object System.Windows.Automation.PropertyCondition(
                        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                        [System.Windows.Automation.ControlType]::Button
                    )
                    $buttons = $winEl.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)
                    foreach ($btn in $buttons) {
                        $bName = $btn.Current.Name
                        if ($bName -and ($bName -match '^(Log ?in|Sign ?in|Iniciar sesi.n|Submit|Entrar)$')) {
                            $invObj = $null
                            if ($btn.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$invObj)) {
                                $invObj.Invoke()
                                return "invoked-button"
                            }
                        }
                    }

                    try {
                        $pwEl.SetFocus()
                        Start-Sleep -Milliseconds 120
                        [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
                        return "sent-enter"
                    } catch {
                        return "pw-found-no-submit"
                    }
                }
            }
            Start-Sleep -Milliseconds 250
        }
        return "already-logged-or-no-pw"
    } catch {
        return "error"
    }
}

function Start-PinnedNotepad {
    if (-not (Test-Path $notepadExePath)) { return "missing" }

    $npProc = Get-Process -Name 'notepad' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
    if (-not $npProc) {
        Start-Process -FilePath $notepadExePath | Out-Null
        $waitEnd = (Get-Date).AddMilliseconds(2500)
        while ((Get-Date) -lt $waitEnd) {
            Start-Sleep -Milliseconds 150
            [System.Windows.Forms.Application]::DoEvents()
            $npProc = Get-Process -Name 'notepad' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
            if ($npProc) { break }
        }
    }

    if (-not $npProc -or $npProc.MainWindowHandle -eq [IntPtr]::Zero) { return "no-hwnd" }
    $hWnd = $npProc.MainWindowHandle

    if ([WorkWin32]::IsWindowTopMost($hWnd)) {
        return "already-pinned"
    }

    [void][WorkWin32]::ShowWindow($hWnd, [WorkWin32]::SW_RESTORE)
    [void][WorkWin32]::SetForegroundWindow($hWnd)
    Start-Sleep -Milliseconds 150
    [WorkWin32]::SendWinCtrlT()
    Start-Sleep -Milliseconds 350

    if ([WorkWin32]::IsWindowTopMost($hWnd)) {
        return "pinned-powertoys"
    }

    # Retry PowerToys hotkey once
    [void][WorkWin32]::SetForegroundWindow($hWnd)
    Start-Sleep -Milliseconds 450
    [WorkWin32]::SendWinCtrlT()
    Start-Sleep -Milliseconds 350

    if ([WorkWin32]::IsWindowTopMost($hWnd)) {
        return "pinned-powertoys"
    }

    # Safe Win32 fallback if PowerToys hook was not ready yet
    [void][WorkWin32]::ForceTopMost($hWnd)
    Start-Sleep -Milliseconds 100
    if ([WorkWin32]::IsWindowTopMost($hWnd)) {
        return "pinned-win32"
    }
    return "opened-not-pinned"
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
        } catch {}
    }

    if ($SelfTest) {
        $urls = Get-WorkUrls
        $hasAot = Test-Path $aotExePath
        $hasNotepad = Test-Path $notepadExePath
        $win32Ok = $false
        try {
            $null = [WorkWin32]::IsWindowTopMost([IntPtr]::Zero)
            $win32Ok = $true
        } catch {}
        $uiaOk = $false
        try {
            $null = [System.Windows.Automation.AutomationElement]::RootElement
            $uiaOk = $true
        } catch {}
        $ok = ($frames.Count -eq 3) -and ($urls.Count -eq 5) -and $hasAot -and $hasNotepad -and $win32Ok -and $uiaOk
        Write-Output "Frames=$($frames.Count) Urls=$($urls.Count) PowerToysAOT=$hasAot Notepad=$hasNotepad WorkWin32=$win32Ok UIAutomation=$uiaOk"
        if ($ok) {
            Write-Output "[SELF-TEST OK]"
            exit 0
        } else {
            Write-Output "[SELF-TEST FAIL]"
            exit 1
        }
    }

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
    $form.Text = "Modo Trabajo v3 ${cDot} Piplup"
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $form.MaximizeBox = $false
    $form.MinimizeBox = $true
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.TopMost = $true
    $form.ClientSize = New-Object System.Drawing.Size(486, 232)
    $form.BackColor = [System.Drawing.Color]::White
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)

    if (Test-Path $piplupIcoPath) {
        try { $icoObj = New-Object System.Drawing.Icon($piplupIcoPath); $form.Icon = $icoObj } catch {}
    }

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::CenterImage
    $pic.Location = New-Object System.Drawing.Point(16, 24)
    $pic.Size = New-Object System.Drawing.Size(88, 88)
    if ($frames.Count -eq 3) { $pic.Image = $frames[0] }
    $form.Controls.Add($pic)

    $lblTitle = New-Object System.Windows.Forms.Label
    $lblTitle.Text = "${greeting} Piplup preparando Modo Trabajo"
    $lblTitle.Location = New-Object System.Drawing.Point(116, 18)
    $lblTitle.Size = New-Object System.Drawing.Size(356, 26)
    $lblTitle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10.5)
    $lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
    $form.Controls.Add($lblTitle)

    $lblStep = New-Object System.Windows.Forms.Label
    $lblStep.Text = "Iniciando limpieza y entorno laboral..."
    $lblStep.Location = New-Object System.Drawing.Point(116, 48)
    $lblStep.Size = New-Object System.Drawing.Size(356, 24)
    $lblStep.ForeColor = [System.Drawing.Color]::FromArgb(14, 116, 144)
    $lblStep.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
    $form.Controls.Add($lblStep)

    $progress = New-Object System.Windows.Forms.ProgressBar
    $progress.Location = New-Object System.Drawing.Point(116, 78)
    $progress.Size = New-Object System.Drawing.Size(350, 14)
    $progress.Minimum = 0
    $progress.Maximum = 100
    $progress.Value = 5
    $form.Controls.Add($progress)

    $lblDetail = New-Object System.Windows.Forms.Label
    $lblDetail.Text = "Protegiendo Brave Work, Notepad fijado y herramientas..."
    $lblDetail.Location = New-Object System.Drawing.Point(116, 102)
    $lblDetail.Size = New-Object System.Drawing.Size(354, 54)
    $lblDetail.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
    $lblDetail.ForeColor = [System.Drawing.Color]::FromArgb(71, 85, 105)
    $form.Controls.Add($lblDetail)

    $btnOk = New-Object System.Windows.Forms.Button
    $btnOk.Text = "Preparando..."
    $btnOk.Enabled = $false
    $btnOk.Location = New-Object System.Drawing.Point(250, 174)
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
        & $setStage 18 "1/6 Cerrando residuos de juego y ajustando plan..."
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

        Stop-Process -Name 'fh4-guardian','universal-game-guardian' -Force -ErrorAction SilentlyContinue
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
        & $setStage 34 "2/6 Limpiando archivos temporales..."
        if ($env:TEMP -and (Test-Path $env:TEMP)) {
            Get-ChildItem $env:TEMP -Force -ErrorAction SilentlyContinue | ForEach-Object {
                if ($_.Name -notmatch 'D3DSCache|ShaderCache') {
                    try { Remove-Item $_.FullName -Recurse -Force -ErrorAction Stop } catch {}
                }
            }
        }

        # 3. Recorte dirigido unicamente a procesos pesados no esenciales
        & $setStage 50 "3/6 Liberando RAM en procesos secundarios..."
        $targetTrim = @(
            'steamwebhelper', 'msedgewebview2', 'SearchHost', 'StartMenuExperienceHost',
            'WidgetService', 'WhatsApp.Root', 'CrossDeviceResume', 'PhoneExperienceHost', 'LockApp'
        )
        foreach ($procName in $targetTrim) {
            Get-Process -Name $procName -ErrorAction SilentlyContinue | ForEach-Object {
                try {
                    if ($_.Handle -ne [IntPtr]::Zero) {
                        [void][WorkWin32]::EmptyWorkingSet($_.Handle)
                    }
                } catch {}
            }
        }
        [System.GC]::Collect()

        # 4. Abrir herramientas de trabajo (PowerToys + AlwaysOnTop, NetBird, ODB-Client sin consola y LogCounter)
        & $setStage 66 "4/6 Abriendo herramientas de trabajo..."
        Start-IfNotRunning -ProcessPattern 'PowerToys' -CandidatePaths @(
            "$env:LOCALAPPDATA\PowerToys\PowerToys.exe",
            "C:\Program Files\PowerToys\PowerToys.exe"
        )
        Start-IfNotRunning -ProcessPattern 'PowerToys.AlwaysOnTop' -CandidatePaths @(
            $aotExePath,
            "C:\Program Files\PowerToys\PowerToys.AlwaysOnTop.exe"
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

        # 5. Abrir Brave Work (Profile 4) SOLO si Profile 4 no esta abierto (sin importar Brave Personal)
        & $setStage 82 "5/6 Abriendo Brave Work (Profile 4)..."
        $workProfileOpen = @(Get-BraveProfile4Processes).Count -gt 0
        $loginStatus = "skip"
        $workUrls = Get-WorkUrls
        if (-not $workProfileOpen) {
            $bravePaths = @(
                "C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe",
                "C:\Program Files (x86)\BraveSoftware\Brave-Browser\Application\brave.exe",
                "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe"
            )
            $braveExe = $bravePaths | Where-Object { Test-Path $_ } | Select-Object -First 1
            if ($braveExe) {
                $null = Enable-BraveProfile4AutoSignIn
                $quotedUrls = ($workUrls | ForEach-Object { '"' + $_ + '"' }) -join ' '
                $workArgs = '--profile-directory="Profile 4" ' + $quotedUrls
                Start-Process -FilePath $braveExe -ArgumentList $workArgs
                $loginStatus = Invoke-SafeTeramindAutoLogin
            }
        }

        # 6. Abrir Notepad clasico y fijarlo con PowerToys Always On Top (sin desanclar si ya esta fijado)
        & $setStage 94 "6/6 Abriendo Notepad y fijando Always On Top..."
        $npStatus = Start-PinnedNotepad

        Start-Sleep -Milliseconds 300
        $freeAfter = Get-FreeRamMB
        $braveNote = if ($workProfileOpen) {
            "Brave Work ya abierto (sin duplicar pesta${cNtilde}as)."
        } elseif ($loginStatus -eq 'invoked-button' -or $loginStatus -eq 'sent-enter') {
            "Brave Work abierto ($($workUrls.Count) pesta${cNtilde}as) + inicio de sesi${cOacute}n seguro."
        } else {
            "Brave Work abierto ($($workUrls.Count) pesta${cNtilde}as desde config local)."
        }
        $npNote = switch ($npStatus) {
            "already-pinned"   { "Notepad ya fijado Always On Top." }
            "pinned-powertoys" { "Notepad fijado con PowerToys Always On Top." }
            "pinned-win32"     { "Notepad fijado Always On Top (respaldo Win32)." }
            "missing"          { "Notepad cl${cAacute}sico no encontrado." }
            default            { "Notepad abierto (verifica Win+Ctrl+T)." }
        }

        $progress.Value = 100
        $lblTitle.Text = "${greeting} ${cExclOpen}Modo Trabajo listo!"
        $lblStep.Text = "RAM libre: $freeBefore MB ${cArrow} $freeAfter MB  ${cDot}  LogCounter activo"
        $lblStep.ForeColor = [System.Drawing.Color]::FromArgb(22, 128, 92)
        $lblDetail.Text = "${braveNote}$([Environment]::NewLine)${npNote}$([Environment]::NewLine)Cierre autom${cAacute}tico en 4 s (0 MB trabajando)."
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
