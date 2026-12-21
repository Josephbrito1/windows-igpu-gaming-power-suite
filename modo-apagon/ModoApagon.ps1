param(
    [ValidateSet('InstallScheme', 'Enable', 'Disable', 'Prompt', 'OnPowerChange', 'Status', 'Watch', 'DesktopUI')]
    [string]$Action = 'Status',
    [switch]$ForcePrompt,
    [switch]$AllowOnAC
)

$ErrorActionPreference = 'SilentlyContinue'

$BaseDir = if ($PSScriptRoot) { $PSScriptRoot } else { 'C:\Users\Josep\.gemini\antigravity\scratch\modo-apagon' }
$ScriptFilePath = Join-Path $BaseDir 'ModoApagon.ps1'
$StatePath = Join-Path $BaseDir 'state.json'
$LogPath = Join-Path $BaseDir 'modo-apagon.log'
$SnorlaxIcoPath = Join-Path $BaseDir 'snorlax-apagon.ico'
$SnorlaxPngPath = Join-Path $BaseDir 'snorlax-preview.png'
$NativeWatcherPath = Join-Path $BaseDir 'ModoApagonWatcher.exe'

$BalancedGuid = '381b4222-f694-41f0-9685-ff5bb260df2e'
$ModoApagonGuid = 'd4e5f6a7-b8c9-4d0e-9f1a-2b3c4d5e6f70'

# Target sweet-spot settings from Core Ultra 5 225U & Workload analysis
$TargetBrightnessPct = 30
$TargetMaxRefreshHz = 60
$EcoThrottleTargets = @(
    'WhatsApp.Root',
    'WhatsApp',
    'Claude',
    'cowork-svc',
    'SearchHost',
    'msedgewebview2',
    'StartMenuExperienceHost',
    'LockApp',
    'TextInputHost',
    'AppActions',
    'WidgetService',
    'CrossDeviceResume',
    'CompatTelRunner'
)

$HeadlessKillTargets = @(
    'WidgetBoard',
    'Widgets',
    'WidgetService',
    'MicrosoftEdgeUpdate',
    'GoogleUpdate',
    'BraveUpdate',
    'CrossDeviceResume',
    'PhoneExperienceHost',
    'GameBar',
    'GameBarFTServer',
    'GameBarPresenceWriter',
    'HPMediaNetwork'
)

$WindowSafeKillGroups = @(
    @('WhatsApp', 'WhatsApp.Root'),
    @('Claude'),
    @('msedge'),
    @('OneDrive')
)

# Unicode helper strings (safe under PowerShell 5.1 regardless of BOM)
$cQOpen  = [char]0x00BF # ¿
$cAacute = [char]0x00E1 # á
$cEacute = [char]0x00E9 # é
$cIacute = [char]0x00ED # í
$cOacute = [char]0x00F3 # ó
$cUacute = [char]0x00FA # ú
$cNtilde = [char]0x00F1 # ñ
$cBullet = [char]0x2022 # •

$StrApagonTitle = "Modo Apag${cOacute}n - Ahorro Inteligente"
$StrModoApagon  = "Modo Apag${cOacute}n"

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ('ModoApagonWin32' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class ModoApagonWin32 {
    [StructLayout(LayoutKind.Sequential)]
    public struct PROCESS_POWER_THROTTLING_STATE {
        public uint Version;
        public uint ControlMask;
        public uint StateMask;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool CloseHandle(IntPtr hObject);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool SetProcessInformation(
        IntPtr hProcess,
        int ProcessInformationClass,
        ref PROCESS_POWER_THROTTLING_STATE ProcessInformation,
        int ProcessInformationSize
    );

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    public const uint PROCESS_SET_INFORMATION = 0x0200;
    public const uint PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
    public const int ProcessPowerThrottling = 4;

    public static int GetForegroundPid() {
        IntPtr hwnd = GetForegroundWindow();
        if (hwnd == IntPtr.Zero) return -1;
        uint pid = 0;
        GetWindowThreadProcessId(hwnd, out pid);
        return (int)pid;
    }

    public static bool SetEcoQoS(int pid, bool enable) {
        IntPtr hProc = OpenProcess(PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION, false, pid);
        if (hProc == IntPtr.Zero) return false;
        try {
            var state = new PROCESS_POWER_THROTTLING_STATE();
            state.Version = 1;
            if (enable) {
                state.ControlMask = 1;
                state.StateMask = 1;
            } else {
                state.ControlMask = 0;
                state.StateMask = 0;
            }
            return SetProcessInformation(hProc, ProcessPowerThrottling, ref state, Marshal.SizeOf(typeof(PROCESS_POWER_THROTTLING_STATE)));
        } finally {
            CloseHandle(hProc);
        }
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmDeviceName;
        public short dmSpecVersion;
        public short dmDriverVersion;
        public short dmSize;
        public short dmDriverExtra;
        public int dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public int dmDisplayOrientation;
        public int dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel;
        public int dmPelsWidth;
        public int dmPelsHeight;
        public int dmDisplayFlags;
        public int dmDisplayFrequency;
        public int dmICMMethod;
        public int dmICMIntent;
        public int dmMediaType;
        public int dmDitherType;
        public int dmReserved1;
        public int dmReserved2;
        public int dmPanningWidth;
        public int dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern bool EnumDisplaySettings(string lpszDeviceName, int iModeNum, ref DEVMODE lpDevMode);

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int ChangeDisplaySettingsEx(string lpszDeviceName, ref DEVMODE lpDevMode, IntPtr hwnd, uint dwflags, IntPtr lParam);

    public static int GetCurrentRefreshRate() {
        DEVMODE dm = new DEVMODE();
        dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (EnumDisplaySettings(null, -1, ref dm)) {
            return dm.dmDisplayFrequency;
        }
        return 0;
    }

    public static bool IsRefreshRateSupported(int targetRate) {
        DEVMODE cur = new DEVMODE();
        cur.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettings(null, -1, ref cur)) return false;

        DEVMODE dm = new DEVMODE();
        dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        int i = 0;
        while (EnumDisplaySettings(null, i, ref dm)) {
            if (dm.dmPelsWidth == cur.dmPelsWidth &&
                dm.dmPelsHeight == cur.dmPelsHeight &&
                dm.dmBitsPerPel == cur.dmBitsPerPel &&
                dm.dmDisplayFrequency == targetRate) {
                return true;
            }
            i++;
        }
        return false;
    }

    public static bool SetRefreshRate(int targetRate) {
        if (!IsRefreshRateSupported(targetRate)) return false;
        DEVMODE dm = new DEVMODE();
        dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettings(null, -1, ref dm)) return false;
        if (dm.dmDisplayFrequency == targetRate) return true;
        dm.dmDisplayFrequency = targetRate;
        dm.dmFields = 0x400000; // DM_DISPLAYFREQUENCY
        int res = ChangeDisplaySettingsEx(null, ref dm, IntPtr.Zero, 0, IntPtr.Zero);
        return res == 0;
    }
}
"@
}

function Write-Log {
    param([string]$Message)
    try {
        if (-not (Test-Path $BaseDir)) { New-Item -ItemType Directory -Path $BaseDir -Force | Out-Null }
        $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $Message"
        [System.IO.File]::AppendAllText($LogPath, $line + [Environment]::NewLine, [System.Text.UTF8Encoding]::new($false))
    } catch {}
}

function Get-ModoState {
    $default = [PSCustomObject]@{
        Active = $false
        DeclinedCurrentUnplug = $false
        LastLineStatus = ''
        OriginalSchemeGuid = $BalancedGuid
        OriginalBrightness = $null
        OriginalRefreshRate = $null
        ThrottledPids = @()
        UpdatedAt = ''
    }
    if (-not (Test-Path $StatePath)) { return $default }
    $stMutex = $null
    $acquired = $false
    try {
        $stMutex = New-Object System.Threading.Mutex($false, 'Local\ModoApagonStateMutex')
        try { $acquired = $stMutex.WaitOne(2500) } catch [System.Threading.AbandonedMutexException] { $acquired = $true }
        for ($try = 0; $try -lt 3; $try++) {
            try {
                $raw = [System.IO.File]::ReadAllText($StatePath, [System.Text.Encoding]::UTF8)
                if (-not $raw.Trim()) { return $default }
                $parsed = $raw | ConvertFrom-Json
                if ($null -eq $parsed) { return $default }
                if ($null -eq $parsed.ThrottledPids) {
                    $parsed | Add-Member -NotePropertyName ThrottledPids -NotePropertyValue @() -Force
                } else {
                    $parsed.ThrottledPids = @($parsed.ThrottledPids)
                }
                return $parsed
            } catch {
                if ($try -lt 2) { Start-Sleep -Milliseconds 120 }
            }
        }
        return $default
    } finally {
        if ($acquired -and $stMutex) { try { $stMutex.ReleaseMutex() } catch {} }
        if ($stMutex) { try { $stMutex.Dispose() } catch {} }
    }
}

function Save-ModoState {
    param([PSCustomObject]$State)
    $stMutex = $null
    $acquired = $false
    try {
        if (-not (Test-Path $BaseDir)) { New-Item -ItemType Directory -Path $BaseDir -Force | Out-Null }
        $stMutex = New-Object System.Threading.Mutex($false, 'Local\ModoApagonStateMutex')
        try { $acquired = $stMutex.WaitOne(2500) } catch [System.Threading.AbandonedMutexException] { $acquired = $true }
        $State.UpdatedAt = (Get-Date).ToString('o')
        $json = $State | ConvertTo-Json -Depth 5
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        for ($try = 0; $try -lt 3; $try++) {
            try {
                [System.IO.File]::WriteAllText($StatePath, $json, $utf8NoBom)
                return
            } catch {
                if ($try -lt 2) {
                    Start-Sleep -Milliseconds 120
                } else {
                    Write-Log "Error saving state: $($_.Exception.Message)"
                }
            }
        }
    } catch {
        Write-Log "Error saving state: $($_.Exception.Message)"
    } finally {
        if ($acquired -and $stMutex) { try { $stMutex.ReleaseMutex() } catch {} }
        if ($stMutex) { try { $stMutex.Dispose() } catch {} }
    }
}

function Get-ActivePowerSchemeGuid {
    $out = (powercfg /getactivescheme) -join ' '
    if ($out -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
        return $Matches[1].ToLower()
    }
    return $BalancedGuid
}

function Get-CurrentBrightness {
    try {
        $b = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightness -ErrorAction Stop | Select-Object -First 1
        if ($b) { return [int]$b.CurrentBrightness }
    } catch {}
    return $null
}

function Set-BrightnessLevel {
    param([int]$Level)
    try {
        $m = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightnessMethods -ErrorAction Stop | Select-Object -First 1
        if ($m) {
            $null = Invoke-CimMethod -InputObject $m -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]1; Brightness = [byte]$Level }
            return $true
        }
    } catch {}
    return $false
}

function Install-ModoApagonScheme {
    $listText = (powercfg /list) -join "`n"
    if ($listText -notmatch $ModoApagonGuid) {
        $null = powercfg /duplicatescheme $BalancedGuid $ModoApagonGuid
        if ($LASTEXITCODE -ne 0) {
            Write-Log "ERROR: Failed to duplicate Balanced scheme to $ModoApagonGuid"
            throw "Failed to duplicate Balanced power scheme."
        }
    }

    $null = powercfg /changename $ModoApagonGuid "Modo Apagon (Balance Inteligente)" "Perfil DC optimizado para Intel Core Ultra 5 225U: mantiene velocidad de trabajo (2.8 GHz P-cores) recortando picos de voltaje."

    # Subgroup GUIDs
    $SUB_PROC   = '54533251-82be-4824-96c1-47b60b740d00'
    $SUB_GFX    = '44f3beca-a7c0-460e-9df2-bb8b99e0cba6'
    $SUB_WIFI   = '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'
    $SUB_PCIE   = '501a4d13-42af-4429-9fd1-a8218c268e20'
    $SUB_ESAVER = 'de830923-a562-41af-a086-e3a2c6bad2da'
    $SUB_VIDEO  = '7516b95f-f776-4464-8c53-06167f40cc99'

    # Apply DC-only settings (AC remains completely untouched)
    $dcSettings = @(
        @($SUB_PROC,   'be337238-0d82-4146-a960-4f3749d470c7', 3),     # PERFBOOSTMODE = Efficient Enabled
        @($SUB_PROC,   '75b0ae3f-bce0-45a7-8c89-c9611c25e100', 1800),  # PROCFREQMAX (Class 0 LP-E) = 1800 MHz
        @($SUB_PROC,   '75b0ae3f-bce0-45a7-8c89-c9611c25e101', 2200),  # PROCFREQMAX1 (Class 1 E-cores) = 2200 MHz
        @($SUB_PROC,   '75b0ae3f-bce0-45a7-8c89-c9611c25e102', 2800),  # PROCFREQMAX2 (Class 2 P-cores) = 2800 MHz
        @($SUB_PROC,   '36687f9e-e3a5-4dbf-b1dc-15eb381c6863', 75),    # PERFEPP = 75%
        @($SUB_PROC,   '36687f9e-e3a5-4dbf-b1dc-15eb381c6864', 80),    # PERFEPP1 = 80%
        @($SUB_PROC,   '36687f9e-e3a5-4dbf-b1dc-15eb381c6865', 80),    # PERFEPP2 = 80%
        @($SUB_PROC,   '60fbe21b-efd9-49f2-b066-8674d8e9f423', 1),     # HETEROCONTAINMENTPOLICY = Enabled on DC
        @($SUB_PROC,   '0cc5b647-c1df-4637-891a-dec35c318583', 11),    # CPMINCORES (LP-E) = 11%
        @($SUB_PROC,   '0cc5b647-c1df-4637-891a-dec35c318584', 0),     # CPMINCORES1 (E-cores) = 0%
        @($SUB_PROC,   'bc5038f7-23e0-4960-96da-33abaf5935ec', 100),   # PROCTHROTTLEMAX = 100%
        @($SUB_GFX,    '3619c3f2-afb2-4afc-b0e9-e7fef372de36', 0),     # Intel Graphics = Maximum Battery Life
        @($SUB_WIFI,   '12bbebe6-58d6-4636-95bb-3217ef867c1a', 3),     # Wireless = Maximum Power Saving
        @($SUB_PCIE,   'ee12f906-d277-404b-b6da-e5fa1a576df5', 2),     # PCIe ASPM = Maximum power savings
        @($SUB_ESAVER, 'e69653ca-cf7f-4f05-aa73-cb833fa90ad4', 100),   # ESBATTTHRESHOLD = 100%
        @($SUB_ESAVER, '5c5bb349-ad29-4ee2-9d0b-2b25270f7a81', 1),     # ESPOLICY = Aggressive
        @($SUB_VIDEO,  '17aaa29b-8b43-4b94-aafe-35f64daaf1ee', 90),    # VIDEODIM = 90s
        @($SUB_VIDEO,  '3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e', 180),   # VIDEOIDLE = 180s (3 min)
        @($SUB_VIDEO,  'aded5e82-b909-4619-9949-f5d71dac0bcb', $TargetBrightnessPct)
    )

    foreach ($row in $dcSettings) {
        $null = powercfg /setdcvalueindex $ModoApagonGuid $row[0] $row[1] $row[2]
    }
    Write-Log "Installed/updated scheme $ModoApagonGuid (DC-only values configured, AC untouched)."
}

function Enable-ModoApagon {
    param([switch]$AllowOnAC)

    $line = [string][System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus
    if ($line -eq 'Online' -and -not $AllowOnAC) {
        Write-Log "Enable requested while Online; skipping so AC mode is never throttled."
        return
    }

    Install-ModoApagonScheme
    $state = Get-ModoState

    if (-not $state.Active) {
        $curScheme = Get-ActivePowerSchemeGuid
        if ($curScheme -and $curScheme -ne $ModoApagonGuid) {
            $state.OriginalSchemeGuid = $curScheme
        } else {
            $state.OriginalSchemeGuid = $BalancedGuid
        }
        $state.OriginalBrightness = Get-CurrentBrightness
        $state.OriginalRefreshRate = [ModoApagonWin32]::GetCurrentRefreshRate()
    }

    # 1. Activate custom balanced DC scheme
    $null = powercfg /setactive $ModoApagonGuid

    # 2. Lower brightness only if above target (30%)
    $curBright = Get-CurrentBrightness
    if ($null -ne $curBright -and $curBright -gt $TargetBrightnessPct) {
        $null = Set-BrightnessLevel -Level $TargetBrightnessPct
    }

    # 3. Cap refresh rate at 60 Hz only if currently higher (e.g. 120/144 Hz); never drops below 60 Hz
    $curHz = [ModoApagonWin32]::GetCurrentRefreshRate()
    if ($curHz -gt $TargetMaxRefreshHz -and [ModoApagonWin32]::IsRefreshRateSupported($TargetMaxRefreshHz)) {
        $null = [ModoApagonWin32]::SetRefreshRate($TargetMaxRefreshHz)
    }

    # 4. Close headless junk and windowless non-work background apps
    $closedCount = 0
    foreach ($hk in $HeadlessKillTargets) {
        Get-Process -Name $hk -ErrorAction SilentlyContinue | ForEach-Object {
            try { Stop-Process -Id $_.Id -Force -ErrorAction Stop; $closedCount++ } catch {}
        }
    }
    foreach ($grp in $WindowSafeKillGroups) {
        $grpProcs = @()
        foreach ($gn in $grp) {
            $found = Get-Process -Name $gn -ErrorAction SilentlyContinue
            if ($found) { $grpProcs += $found }
        }
        if ($grpProcs.Count -eq 0) { continue }
        $hasVisible = $false
        foreach ($gp in $grpProcs) {
            try {
                if ($gp.MainWindowHandle -ne [IntPtr]::Zero -and [ModoApagonWin32]::IsWindowVisible($gp.MainWindowHandle)) {
                    $hasVisible = $true
                    break
                }
            } catch {}
        }
        if (-not $hasVisible) {
            foreach ($gp in $grpProcs) {
                try { Stop-Process -Id $gp.Id -Force -ErrorAction Stop; $closedCount++ } catch {}
            }
        }
    }

    # 5. Apply Windows 11 EcoQoS + BelowNormal to non-essential background helpers only
    $fgPid = [ModoApagonWin32]::GetForegroundPid()
    $throttled = @()
    if ($state.ThrottledPids) {
        foreach ($prev in $state.ThrottledPids) { $throttled += $prev }
    }
    $alreadyTracked = @{}
    foreach ($t in $throttled) { $alreadyTracked[[int]$t.Id] = $true }

    foreach ($procName in $EcoThrottleTargets) {
        $procs = Get-Process -Name $procName -ErrorAction SilentlyContinue
        foreach ($p in $procs) {
            if ($p.Id -eq $fgPid) { continue }
            if ($p.MainWindowTitle -and $p.MainWindowTitle.Trim().Length -gt 0) { continue }
            $origPrio = 'Normal'
            try { $origPrio = [string]$p.PriorityClass } catch {}
            $ecoOk = [ModoApagonWin32]::SetEcoQoS($p.Id, $true)
            try { $p.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch {}
            if (-not $alreadyTracked.ContainsKey($p.Id)) {
                $throttled += [PSCustomObject]@{
                    Id = $p.Id
                    Name = $p.ProcessName
                    OriginalPriority = $origPrio
                    EcoQoS = $ecoOk
                }
                $alreadyTracked[$p.Id] = $true
            }
        }
    }

    $state.ThrottledPids = @($throttled)
    $state.Active = $true
    $state.DeclinedCurrentUnplug = $false
    $state.LastLineStatus = $line
    Save-ModoState -State $state
    Write-Log "Enabled Modo Apagon v2. Brightness: $curBright -> $TargetBrightnessPct, Closed: $closedCount, Throttled PIDs: $($throttled.Count)"
}

function Disable-ModoApagon {
    $state = Get-ModoState
    $restoreScheme = if ($state.OriginalSchemeGuid -and $state.OriginalSchemeGuid -ne $ModoApagonGuid) {
        $state.OriginalSchemeGuid
    } else {
        $BalancedGuid
    }

    # Ensure target restore scheme exists, fallback to Balanced
    $listText = (powercfg /list) -join "`n"
    if ($listText -notmatch $restoreScheme) { $restoreScheme = $BalancedGuid }
    $null = powercfg /setactive $restoreScheme

    # Restore original brightness if we captured one and it is higher than current
    if ($null -ne $state.OriginalBrightness) {
        $null = Set-BrightnessLevel -Level ([int]$state.OriginalBrightness)
    }

    # Restore refresh rate if it was changed
    if ($null -ne $state.OriginalRefreshRate -and [int]$state.OriginalRefreshRate -gt 0) {
        $curHz = [ModoApagonWin32]::GetCurrentRefreshRate()
        if ($curHz -ne [int]$state.OriginalRefreshRate -and [ModoApagonWin32]::IsRefreshRateSupported([int]$state.OriginalRefreshRate)) {
            $null = [ModoApagonWin32]::SetRefreshRate([int]$state.OriginalRefreshRate)
        }
    }

    # Restore throttled background processes
    foreach ($entry in @($state.ThrottledPids)) {
        try {
            $p = Get-Process -Id ([int]$entry.Id) -ErrorAction SilentlyContinue
            if ($p -and $p.ProcessName -eq $entry.Name) {
                $null = [ModoApagonWin32]::SetEcoQoS($p.Id, $false)
                $targetPrio = if ($entry.OriginalPriority) { $entry.OriginalPriority } else { 'Normal' }
                $p.PriorityClass = [System.Enum]::Parse([System.Diagnostics.ProcessPriorityClass], $targetPrio)
            }
        } catch {}
    }

    $state.Active = $false
    $state.DeclinedCurrentUnplug = $false
    $state.ThrottledPids = @()
    Save-ModoState -State $state
    Write-Log "Disabled Modo Apagon and restored scheme $restoreScheme."
}

function New-SnorlaxImageFromFile {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return $null }
    $ms = $null
    $srcImg = $null
    try {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $ms = New-Object System.IO.MemoryStream(,$bytes)
        $srcImg = [System.Drawing.Image]::FromStream($ms)
        return (New-Object System.Drawing.Bitmap($srcImg))
    } catch {
        return $null
    } finally {
        if ($srcImg) { try { $srcImg.Dispose() } catch {} }
        if ($ms) { try { $ms.Dispose() } catch {} }
    }
}

function Test-IsModoApagonReallyActive {
    return ((Get-ActivePowerSchemeGuid) -eq $ModoApagonGuid)
}

function Invoke-PromptUser {
    param([switch]$Force)

    $ps = [System.Windows.Forms.SystemInformation]::PowerStatus
    $line = [string]$ps.PowerLineStatus
    $pct = [math]::Round($ps.BatteryLifePercent * 100, 0)
    $reallyActive = Test-IsModoApagonReallyActive

    if ($line -eq 'Online') {
        $state = Get-ModoState
        $state.DeclinedCurrentUnplug = $false
        $state.LastLineStatus = 'Online'
        Save-ModoState -State $state
        if ($state.Active -or $reallyActive) {
            Disable-ModoApagon
        }
        return
    }

    $state = Get-ModoState
    if ($state.Active -and -not $reallyActive) {
        $state.Active = $false
        Save-ModoState -State $state
    }
    if (-not $Force) {
        if ($reallyActive -or $state.DeclinedCurrentUnplug) {
            return
        }
    }

    $dlgMutex = New-Object System.Threading.Mutex($false, 'Local\ModoApagonDialogMutex')
    $acquired = $false
    try {
        $acquired = $dlgMutex.WaitOne(0)
        if (-not $acquired) { return }

        [System.Windows.Forms.Application]::EnableVisualStyles()
        $nl = [Environment]::NewLine
        $msg = "Se desconect${cOacute} el cargador (bater${cIacute}a al ${pct}%).${nl}${nl}" +
               "${cQOpen}Quieres activar el ${StrModoApagon} (Balance Inteligente)?${nl}${nl}" +
               "${cBullet} Mantiene tu trabajo r${cAacute}pido (P-cores hasta 2.8 GHz, 60 Hz, apps protegidas)${nl}" +
               "${cBullet} Pone 5 procesos secundarios en modo eficiencia (EcoQoS)${nl}" +
               "${cBullet} Se desactiva autom${cAacute}ticamente al volver a conectar el cargador"

        $form = New-Object System.Windows.Forms.Form
        $form.Text = $StrApagonTitle
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $true
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.TopMost = $true
        $form.ClientSize = New-Object System.Drawing.Size(486, 224)
        $form.BackColor = [System.Drawing.Color]::White
        $form.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)

        $icoObj = $null
        if (Test-Path $SnorlaxIcoPath) {
            try { $icoObj = New-Object System.Drawing.Icon($SnorlaxIcoPath); $form.Icon = $icoObj } catch {}
        }

        $imgObj = New-SnorlaxImageFromFile -Path $SnorlaxPngPath
        if ($imgObj) {
            $pic = New-Object System.Windows.Forms.PictureBox
            $pic.Image = $imgObj
            $pic.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
            $pic.Location = New-Object System.Drawing.Point(16, 20)
            $pic.Size = New-Object System.Drawing.Size(68, 68)
            $form.Controls.Add($pic)
        }

        $lbl = New-Object System.Windows.Forms.Label
        $lbl.Text = $msg
        $lbl.Location = New-Object System.Drawing.Point(98, 16)
        $lbl.Size = New-Object System.Drawing.Size(372, 138)
        $lbl.ForeColor = [System.Drawing.Color]::FromArgb(30, 41, 59)
        $form.Controls.Add($lbl)

        $btnYes = New-Object System.Windows.Forms.Button
        $btnYes.Text = "S${cIacute}, activar ${StrModoApagon}"
        $btnYes.DialogResult = [System.Windows.Forms.DialogResult]::Yes
        $btnYes.Location = New-Object System.Drawing.Point(148, 170)
        $btnYes.Size = New-Object System.Drawing.Size(196, 36)
        $btnYes.BackColor = [System.Drawing.Color]::FromArgb(22, 128, 92)
        $btnYes.ForeColor = [System.Drawing.Color]::White
        $btnYes.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnYes.FlatAppearance.BorderSize = 0
        $btnYes.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $form.Controls.Add($btnYes)

        $btnNo = New-Object System.Windows.Forms.Button
        $btnNo.Text = 'No por ahora'
        $btnNo.DialogResult = [System.Windows.Forms.DialogResult]::No
        $btnNo.Location = New-Object System.Drawing.Point(354, 170)
        $btnNo.Size = New-Object System.Drawing.Size(116, 36)
        $btnNo.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $form.Controls.Add($btnNo)

        $form.AcceptButton = $btnYes
        $form.CancelButton = $btnNo

        $acWatchTimer = New-Object System.Windows.Forms.Timer
        $acWatchTimer.Interval = 1000
        $acWatchTimer.Add_Tick({
            $cur = [string][System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus
            if ($cur -eq 'Online') {
                $form.Tag = 'AutoClosedOnAC'
                $acWatchTimer.Stop()
                $form.Close()
            }
        })
        $form.Add_Shown({
            $form.Activate()
            $form.BringToFront()
            $acWatchTimer.Start()
        })

        $res = $form.ShowDialog()
        $acWatchTimer.Stop()
        $acWatchTimer.Dispose()
        $autoClosed = ($form.Tag -eq 'AutoClosedOnAC')
        $form.Dispose()
        if ($imgObj) { $imgObj.Dispose() }
        if ($icoObj) { $icoObj.Dispose() }

        $curLineAfter = [string][System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus
        if ($autoClosed -or $curLineAfter -eq 'Online') {
            $state = Get-ModoState
            $state.DeclinedCurrentUnplug = $false
            $state.LastLineStatus = 'Online'
            Save-ModoState -State $state
            Write-Log "Prompt auto-closed after AC power returned; kept state Online without setting DeclinedCurrentUnplug."
            return
        }

        if ($res -eq [System.Windows.Forms.DialogResult]::Yes) {
            Enable-ModoApagon
        } else {
            $state = Get-ModoState
            $state.DeclinedCurrentUnplug = $true
            $state.LastLineStatus = 'Offline'
            Save-ModoState -State $state
            Write-Log "User declined Modo Apagon prompt for current unplug session."
        }
    } finally {
        if ($acquired) {
            try { $dlgMutex.ReleaseMutex() } catch {}
        }
        $dlgMutex.Dispose()
    }
}

function Show-DesktopUI {
    $uiMutex = New-Object System.Threading.Mutex($false, 'Local\ModoApagonDesktopUIMutex')
    $acquired = $false
    try {
        $acquired = $uiMutex.WaitOne(0)
        if (-not $acquired) { return }

        [System.Windows.Forms.Application]::EnableVisualStyles()
        $cDot = [char]0x00B7
        $nl = [Environment]::NewLine

        $form = New-Object System.Windows.Forms.Form
        $form.Text = "${StrModoApagon} ${cDot} Snorlax"
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $true
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.TopMost = $true
        $form.ClientSize = New-Object System.Drawing.Size(446, 224)
        $form.BackColor = [System.Drawing.Color]::White
        $form.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)

        $icoObj = $null
        if (Test-Path $SnorlaxIcoPath) {
            try { $icoObj = New-Object System.Drawing.Icon($SnorlaxIcoPath); $form.Icon = $icoObj } catch {}
        }

        $imgObj = New-SnorlaxImageFromFile -Path $SnorlaxPngPath
        if ($imgObj) {
            $pic = New-Object System.Windows.Forms.PictureBox
            $pic.Image = $imgObj
            $pic.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
            $pic.Location = New-Object System.Drawing.Point(18, 22)
            $pic.Size = New-Object System.Drawing.Size(74, 74)
            $form.Controls.Add($pic)
        }

        $lblTitle = New-Object System.Windows.Forms.Label
        $lblTitle.Text = "${StrModoApagon} (Balance Inteligente)"
        $lblTitle.Location = New-Object System.Drawing.Point(108, 18)
        $lblTitle.Size = New-Object System.Drawing.Size(320, 24)
        $lblTitle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 11)
        $lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
        $form.Controls.Add($lblTitle)

        $lblStatus = New-Object System.Windows.Forms.Label
        $lblStatus.Location = New-Object System.Drawing.Point(108, 48)
        $lblStatus.Size = New-Object System.Drawing.Size(320, 24)
        $lblStatus.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
        $form.Controls.Add($lblStatus)

        $lblPower = New-Object System.Windows.Forms.Label
        $lblPower.Location = New-Object System.Drawing.Point(108, 76)
        $lblPower.Size = New-Object System.Drawing.Size(320, 22)
        $lblPower.ForeColor = [System.Drawing.Color]::FromArgb(71, 85, 105)
        $form.Controls.Add($lblPower)

        $lblInfo = New-Object System.Windows.Forms.Label
        $lblInfo.Text = "Core Ultra 2.8 GHz ${cDot} 60 Hz ${cDot} Apps de trabajo protegidas${nl}${cBullet} Al conectar el cargador vuelve solo a Modo Normal"
        $lblInfo.Location = New-Object System.Drawing.Point(108, 106)
        $lblInfo.Size = New-Object System.Drawing.Size(320, 44)
        $lblInfo.ForeColor = [System.Drawing.Color]::FromArgb(100, 116, 139)
        $lblInfo.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
        $form.Controls.Add($lblInfo)

        $btnToggle = New-Object System.Windows.Forms.Button
        $btnToggle.Location = New-Object System.Drawing.Point(108, 168)
        $btnToggle.Size = New-Object System.Drawing.Size(222, 36)
        $btnToggle.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $btnToggle.FlatAppearance.BorderSize = 0
        $btnToggle.ForeColor = [System.Drawing.Color]::White
        $btnToggle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $form.Controls.Add($btnToggle)

        $btnClose = New-Object System.Windows.Forms.Button
        $btnClose.Text = 'Cerrar'
        $btnClose.Location = New-Object System.Drawing.Point(338, 168)
        $btnClose.Size = New-Object System.Drawing.Size(90, 36)
        $btnClose.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $btnClose.Add_Click({ $form.Close() })
        $form.Controls.Add($btnClose)
        $form.CancelButton = $btnClose

        $refreshUI = {
            $st = Get-ModoState
            $ps = [System.Windows.Forms.SystemInformation]::PowerStatus
            $pct = [math]::Round($ps.BatteryLifePercent * 100, 0)
            $line = [string]$ps.PowerLineStatus
            $activeScheme = Get-ActivePowerSchemeGuid
            $isActive = ([bool]$st.Active) -or ($activeScheme -eq $ModoApagonGuid)

            $rateStr = ''
            try {
                $bat = Get-CimInstance -Namespace root\wmi -ClassName BatteryStatus -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($bat -and $bat.DischargeRate -gt 0) {
                    $w = [math]::Round($bat.DischargeRate / 1000.0, 2)
                    $rateStr = " ${cDot} Consumo: ${w} W"
                }
            } catch {}

            if ($line -eq 'Online') {
                $lblPower.Text = "Conectado a corriente (${pct}%)"
            } else {
                $lblPower.Text = "En bater${cIacute}a al ${pct}%${rateStr}"
            }

            if ($isActive) {
                $lblStatus.Text = "Estado: ACTIVO (ahorrando bater${cIacute}a)"
                $lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(22, 128, 92)
                $lblInfo.Text = "Puedes cerrar o minimizar esta ventana: el ahorro sigue activo.${nl}${cBullet} Al conectar el cargador vuelve solo a Modo Normal"
                $lblInfo.ForeColor = [System.Drawing.Color]::FromArgb(22, 101, 52)
                $btnToggle.Text = 'Desactivar y volver a Normal'
                $btnToggle.BackColor = [System.Drawing.Color]::FromArgb(180, 83, 9)
                $btnToggle.Tag = 'Disable'
            } else {
                $lblStatus.Text = 'Estado: INACTIVO (Modo Normal)'
                $lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(71, 85, 105)
                $lblInfo.Text = "Core Ultra 2.8 GHz ${cDot} 60 Hz ${cDot} Apps de trabajo protegidas${nl}${cBullet} Panel de control: puedes cerrarlo tras activar o desactivar"
                $lblInfo.ForeColor = [System.Drawing.Color]::FromArgb(100, 116, 139)
                $btnToggle.Text = "Activar ${StrModoApagon}"
                $btnToggle.BackColor = [System.Drawing.Color]::FromArgb(22, 128, 92)
                $btnToggle.Tag = 'Enable'
            }
        }

        $btnToggle.Add_Click({
            $btnToggle.Enabled = $false
            if ($btnToggle.Tag -eq 'Disable') {
                Disable-ModoApagon
            } else {
                Enable-ModoApagon -AllowOnAC
            }
            & $refreshUI
            $btnToggle.Enabled = $true
        })

        $uiTimer = New-Object System.Windows.Forms.Timer
        $uiTimer.Interval = 2000
        $uiTimer.Add_Tick({ & $refreshUI })

        $form.Add_Shown({
            & $refreshUI
            $form.Activate()
            $form.BringToFront()
            $uiTimer.Start()
        })

        $null = $form.ShowDialog()
        $uiTimer.Stop()
        $uiTimer.Dispose()
        $form.Dispose()
        if ($imgObj) { $imgObj.Dispose() }
        if ($icoObj) { $icoObj.Dispose() }
    } finally {
        if ($acquired) {
            try { $uiMutex.ReleaseMutex() } catch {}
        }
        $uiMutex.Dispose()
    }
}

function Handle-PowerChange {
    $ps = [System.Windows.Forms.SystemInformation]::PowerStatus
    $line = [string]$ps.PowerLineStatus
    $state = Get-ModoState
    $reallyActive = Test-IsModoApagonReallyActive

    if ($line -eq 'Online') {
        $state.DeclinedCurrentUnplug = $false
        $state.LastLineStatus = 'Online'
        Save-ModoState -State $state
        if ($state.Active -or $reallyActive) {
            Disable-ModoApagon
        }
    } elseif ($line -eq 'Offline') {
        if ($state.Active -and -not $reallyActive) {
            $state.Active = $false
            Save-ModoState -State $state
        }
        if (-not $reallyActive -and -not $state.DeclinedCurrentUnplug) {
            Invoke-PromptUser
        }
    }
}

function Show-ModoStatus {
    $ps = [System.Windows.Forms.SystemInformation]::PowerStatus
    $bat = Get-CimInstance -Namespace root\wmi -ClassName BatteryStatus -ErrorAction SilentlyContinue | Select-Object -First 1
    $state = Get-ModoState
    $activeGuid = Get-ActivePowerSchemeGuid
    $bright = Get-CurrentBrightness
    $hz = [ModoApagonWin32]::GetCurrentRefreshRate()

    $rateW = if ($bat -and $bat.DischargeRate) { [math]::Round($bat.DischargeRate / 1000.0, 2) } else { $null }
    $remWh = if ($bat -and $bat.RemainingCapacity) { [math]::Round($bat.RemainingCapacity / 1000.0, 2) } else { $null }
    $estH = if ($rateW -and $rateW -gt 0 -and $remWh) { [math]::Round($remWh / $rateW, 2) } else { $null }

    [PSCustomObject]@{
        PowerLineStatus     = [string]$ps.PowerLineStatus
        BatteryPercent      = [math]::Round($ps.BatteryLifePercent * 100, 0)
        DischargeRate_W     = $rateW
        Remaining_Wh        = $remWh
        EstRemaining_Hours  = $estH
        ModoApagonActive    = [bool]$state.Active
        ActiveSchemeGuid    = $activeGuid
        Brightness_Pct      = $bright
        RefreshRate_Hz      = $hz
        ThrottledProcesses  = @($state.ThrottledPids).Count
    } | Format-List
}

function Start-PowerWatcher {
    $createdNew = $false
    $mutex = New-Object System.Threading.Mutex($true, 'Local\ModoApagonPowerWatcher', [ref]$createdNew)
    if (-not $createdNew) {
        return
    }

    try {
        $script:LastObservedLine = [string][System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus
        $script:LastEventUtc = [DateTime]::MinValue

        $state = Get-ModoState
        $state.LastLineStatus = $script:LastObservedLine
        Save-ModoState -State $state
        Write-Log "Watcher started. Initial PowerLineStatus=$($script:LastObservedLine)"

        $handler = [Microsoft.Win32.PowerModeChangedEventHandler]{
            param($sender, $e)
            if ($e.Mode -ne [Microsoft.Win32.PowerModes]::StatusChange) { return }
            $now = [DateTime]::UtcNow
            if (($now - $script:LastEventUtc).TotalMilliseconds -lt 1500) { return }
            $script:LastEventUtc = $now

            $curLine = [string][System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus
            if ($curLine -eq $script:LastObservedLine) { return }
            $script:LastObservedLine = $curLine
            Write-Log "Power transition detected -> $curLine"

            # Launch prompt/restore out-of-proc or handle directly cleanly
            if ($curLine -eq 'Online') {
                Handle-PowerChange
            } elseif ($curLine -eq 'Offline') {
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = 'powershell.exe'
                $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ScriptFilePath`" -Action OnPowerChange"
                $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
                $psi.CreateNoWindow = $true
                $null = [System.Diagnostics.Process]::Start($psi)
            }
        }

        [Microsoft.Win32.SystemEvents]::add_PowerModeChanged($handler)
        [System.Windows.Forms.Application]::Run()
    } finally {
        try { [Microsoft.Win32.SystemEvents]::remove_PowerModeChanged($handler) } catch {}
        try { $mutex.ReleaseMutex() } catch {}
        $mutex.Dispose()
    }
}

switch ($Action) {
    'InstallScheme' { Install-ModoApagonScheme }
    'Enable'        { Enable-ModoApagon -AllowOnAC:$AllowOnAC }
    'Disable'       { Disable-ModoApagon }
    'Prompt'        { Invoke-PromptUser -Force:$ForcePrompt }
    'OnPowerChange' { Handle-PowerChange }
    'Status'        { Show-ModoStatus }
    'DesktopUI'     { Show-DesktopUI }
    'Watch'         {
        if (Test-Path $NativeWatcherPath) {
            Start-Process -FilePath $NativeWatcherPath
        } else {
            Start-PowerWatcher
        }
    }
}
