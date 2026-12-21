using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace ModoApagon {
    internal class WatcherForm : Form {
        private const int WM_POWERBROADCAST = 0x0218;
        private const int PBT_APMRESUMESUSPEND = 0x0007;
        private const int PBT_APMRESUMEAUTOMATIC = 0x0012;
        private const int PBT_POWERSETTINGCHANGE = 0x8013;
        private const int ProcessMemoryPriority = 0;
        private const int ProcessPowerThrottling = 4;
        private const uint MEMORY_PRIORITY_VERY_LOW = 1;
        private const uint MEMORY_PRIORITY_LOW = 2;
        private const uint PROCESS_SET_INFORMATION = 0x0200;
        private const uint PROCESS_SET_QUOTA = 0x0100;
        private const uint PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
        private const long MaxLogBytes = 512L * 1024L;
        private const int MaxLogLinesKeep = 400;
        private const long RamTrimThresholdMB = 650L;
        private const long WebViewTrimThresholdBytes = 50L * 1024L * 1024L;
        private const int EcoIntervalMs = 120000;
        private const string ModoApagonGuid = "d4e5f6a7-b8c9-4d0e-9f1a-2b3c4d5e6f70";

        private static readonly string BaseDir = ResolveBaseDir();
        private static readonly string ScriptPath = Path.Combine(BaseDir, "ModoApagon.ps1");
        private static readonly string StatePath = Path.Combine(BaseDir, "state.json");
        private static readonly string LogPath = Path.Combine(BaseDir, "modo-apagon.log");

        private static Guid GUID_ACDC_POWER_SOURCE = new Guid("5d3e9a59-e9d5-4b00-a6bd-ff34ff516548");
        private static Guid GUID_CONSOLE_DISPLAY_STATE = new Guid("6fe69556-704a-47a0-8f24-c28d936fda47");

        private static readonly string[] HeadlessKillNames = new string[] {
            "WidgetBoard", "Widgets", "WidgetService", "MicrosoftEdgeUpdate",
            "GoogleUpdate", "BraveUpdate", "CrossDeviceResume", "PhoneExperienceHost",
            "GameBar", "GameBarFTServer", "GameBarPresenceWriter", "HPMediaNetwork"
        };

        private static readonly string[][] WindowSafeKillGroups = new string[][] {
            new string[] { "WhatsApp", "WhatsApp.Root" },
            new string[] { "Claude" },
            new string[] { "msedge" },
            new string[] { "OneDrive" }
        };

        private static readonly string[] EcoDemoteNames = new string[] {
            "SearchHost", "msedgewebview2", "StartMenuExperienceHost",
            "LockApp", "TextInputHost", "CompatTelRunner", "cowork-svc", "AppActions"
        };

        private static readonly string[] EcoTrimNames = new string[] {
            "SearchHost", "msedgewebview2", "StartMenuExperienceHost",
            "LockApp", "TextInputHost"
        };

        private IntPtr _hAcdcNotify = IntPtr.Zero;
        private IntPtr _hDisplayNotify = IntPtr.Zero;
        private string _lastLine = "";
        private readonly System.Windows.Forms.Timer _burstTimer;
        private readonly System.Windows.Forms.Timer _ecoGuardianTimer;
        private readonly System.Windows.Forms.Timer _startupEcoTimer;
        private int _burstStage = 0;
        private bool _initialPassLogged = false;
        private Process _activePowerJob = null;
        private DateTime _lastTriggerUtc = DateTime.MinValue;
        private static readonly int[] BurstIntervals = new int[] { 400, 800, 1300 };

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
        private struct MEMORYSTATUSEX {
            public uint dwLength;
            public uint dwMemoryLoad;
            public ulong ullTotalPhys;
            public ulong ullAvailPhys;
            public ulong ullTotalPageFile;
            public ulong ullAvailPageFile;
            public ulong ullTotalVirtual;
            public ulong ullAvailVirtual;
            public ulong ullAvailExtendedVirtual;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct MEMORY_PRIORITY_INFORMATION {
            public uint MemoryPriority;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct PROCESS_POWER_THROTTLING_STATE {
            public uint Version;
            public uint ControlMask;
            public uint StateMask;
        }

        [DllImport("user32.dll", SetLastError = true)]
        private static extern IntPtr RegisterPowerSettingNotification(IntPtr hRecipient, ref Guid PowerSettingGuid, int Flags);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool UnregisterPowerSettingNotification(IntPtr Handle);

        [DllImport("user32.dll")]
        private static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX lpBuffer);

        [DllImport("psapi.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool EmptyWorkingSet(IntPtr hProcess);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetProcessInformation(IntPtr hProcess, int ProcessInformationClass, ref MEMORY_PRIORITY_INFORMATION ProcessInformation, uint ProcessInformationSize);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetProcessInformation(IntPtr hProcess, int ProcessInformationClass, ref PROCESS_POWER_THROTTLING_STATE ProcessInformation, uint ProcessInformationSize);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CloseHandle(IntPtr hObject);

        private static string ResolveBaseDir() {
            try {
                string dir = AppDomain.CurrentDomain.BaseDirectory;
                if (!string.IsNullOrEmpty(dir)) {
                    dir = dir.TrimEnd('\\', '/');
                    if (File.Exists(Path.Combine(dir, "ModoApagon.ps1"))) {
                        return dir;
                    }
                }
            } catch { }
            return @"C:\Users\Josep\.gemini\antigravity\scratch\modo-apagon";
        }

        public WatcherForm() {
            this.ShowInTaskbar = false;
            this.FormBorderStyle = FormBorderStyle.None;
            this.WindowState = FormWindowState.Minimized;
            this.Opacity = 0;
            this.Size = new Size(1, 1);
            this.StartPosition = FormStartPosition.Manual;
            this.Location = new Point(-32000, -32000);

            _burstTimer = new System.Windows.Forms.Timer();
            _burstTimer.Tick += BurstTimer_Tick;

            _ecoGuardianTimer = new System.Windows.Forms.Timer();
            _ecoGuardianTimer.Interval = EcoIntervalMs;
            _ecoGuardianTimer.Tick += EcoGuardianTimer_Tick;

            _startupEcoTimer = new System.Windows.Forms.Timer();
            _startupEcoTimer.Interval = 3000;
            _startupEcoTimer.Tick += StartupEcoTimer_Tick;

            if (!this.IsHandleCreated) {
                this.CreateHandle();
            }

            _hAcdcNotify = RegisterPowerSettingNotification(this.Handle, ref GUID_ACDC_POWER_SOURCE, 0);
            _hDisplayNotify = RegisterPowerSettingNotification(this.Handle, ref GUID_CONSOLE_DISPLAY_STATE, 0);
            SystemEvents.PowerModeChanged += OnSystemPowerModeChanged;

            _lastLine = ReadPowerLine();
            WriteLog("Native watcher v2 started (Eco-Guardian 120s DC-only). Initial PowerLineStatus=" + _lastLine);

            TriggerOnPowerChange();
            SyncEcoGuardianTimer(_lastLine);
            if (_lastLine == "Offline") {
                _startupEcoTimer.Start();
            }
            TrimSelf();
        }

        protected override void SetVisibleCore(bool value) {
            if (!this.IsHandleCreated) {
                this.CreateHandle();
            }
            base.SetVisibleCore(false);
        }

        protected override CreateParams CreateParams {
            get {
                CreateParams cp = base.CreateParams;
                cp.ExStyle |= 0x80; // WS_EX_TOOLWINDOW
                return cp;
            }
        }

        protected override void WndProc(ref Message m) {
            if (m.Msg == WM_POWERBROADCAST) {
                ScheduleBurstCheck();
                int wp = m.WParam.ToInt32();
                if (_lastLine == "Offline" && (wp == PBT_APMRESUMEAUTOMATIC || wp == PBT_APMRESUMESUSPEND)) {
                    _startupEcoTimer.Stop();
                    _startupEcoTimer.Start();
                }
            }
            base.WndProc(ref m);
        }

        private void OnSystemPowerModeChanged(object sender, PowerModeChangedEventArgs e) {
            ScheduleBurstCheck();
        }

        private void ScheduleBurstCheck() {
            CheckPowerState();
            _burstTimer.Stop();
            _burstStage = 0;
            _burstTimer.Interval = BurstIntervals[0];
            _burstTimer.Start();
        }

        private void BurstTimer_Tick(object sender, EventArgs e) {
            _burstTimer.Stop();
            CheckPowerState();
            _burstStage++;
            if (_burstStage < BurstIntervals.Length) {
                _burstTimer.Interval = BurstIntervals[_burstStage];
                _burstTimer.Start();
            }
        }

        private void CheckPowerState() {
            string curLine = ReadPowerLine();
            if (curLine == "Unknown") return;
            SyncEcoGuardianTimer(curLine);
            if (curLine != _lastLine) {
                _lastLine = curLine;
                WriteLog("Power transition detected (native) -> " + curLine);
                TriggerOnPowerChange();
                if (curLine == "Offline") {
                    _startupEcoTimer.Stop();
                    _startupEcoTimer.Start();
                }
            }
        }

        private void SyncEcoGuardianTimer(string lineStatus) {
            if (lineStatus == "Offline") {
                if (!_ecoGuardianTimer.Enabled) {
                    _ecoGuardianTimer.Start();
                }
            } else {
                if (_ecoGuardianTimer.Enabled) {
                    _ecoGuardianTimer.Stop();
                }
                _startupEcoTimer.Stop();
            }
        }

        private void StartupEcoTimer_Tick(object sender, EventArgs e) {
            _startupEcoTimer.Stop();
            RunEcoGuardianCycle();
        }

        private void EcoGuardianTimer_Tick(object sender, EventArgs e) {
            RunEcoGuardianCycle();
        }

        private void RunEcoGuardianCycle() {
            try {
                if (ReadPowerLine() != "Offline") {
                    SyncEcoGuardianTimer("Online");
                    TrimSelf();
                    return;
                }
                if (!IsModoApagonActive()) {
                    TrimSelf();
                    return;
                }

                int killed = KillByNames(HeadlessKillNames);
                killed += KillWindowlessGroups(WindowSafeKillGroups);
                int demoted = DemoteEcoProcesses(EcoDemoteNames);
                bool trimmed = false;

                long availMB = GetAvailPhysMB();
                if (availMB > 0 && availMB < RamTrimThresholdMB) {
                    TrimWorkingSets(EcoTrimNames);
                    trimmed = true;
                } else {
                    int fgPid = GetForegroundPid();
                    long wvAndSearchBytes = GetCombinedWorkingSetBytes(new string[] { "msedgewebview2", "SearchHost" }, fgPid);
                    if (wvAndSearchBytes > WebViewTrimThresholdBytes) {
                        TrimWorkingSets(new string[] { "msedgewebview2", "SearchHost" });
                        trimmed = true;
                    }
                }

                if (!_initialPassLogged || killed > 0 || trimmed) {
                    WriteLog(string.Format("Eco-Guardian pass: closed={0} demoted={1} ramTrim={2} availMB={3}", killed, demoted, trimmed, availMB));
                    _initialPassLogged = true;
                }
            } catch { }
            finally {
                TrimSelf();
            }
        }

        private static bool IsModoApagonActive() {
            try {
                if (File.Exists(StatePath)) {
                    string raw = File.ReadAllText(StatePath, Encoding.UTF8);
                    if (Regex.IsMatch(raw, "\"Active\"\\s*:\\s*true", RegexOptions.IgnoreCase)) {
                        return true;
                    }
                }
            } catch { }
            try {
                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = "powercfg.exe";
                psi.Arguments = "/getactivescheme";
                psi.UseShellExecute = false;
                psi.RedirectStandardOutput = true;
                psi.CreateNoWindow = true;
                using (Process p = Process.Start(psi)) {
                    if (p != null) {
                        string outTxt = p.StandardOutput.ReadToEnd();
                        p.WaitForExit(2000);
                        if (!string.IsNullOrEmpty(outTxt) && outTxt.IndexOf(ModoApagonGuid, StringComparison.OrdinalIgnoreCase) >= 0) {
                            return true;
                        }
                    }
                }
            } catch { }
            return false;
        }

        private static int GetForegroundPid() {
            try {
                IntPtr hwnd = GetForegroundWindow();
                if (hwnd == IntPtr.Zero) return -1;
                uint pid = 0;
                GetWindowThreadProcessId(hwnd, out pid);
                return (int)pid;
            } catch {
                return -1;
            }
        }

        private static int KillByNames(string[] names) {
            int killed = 0;
            for (int i = 0; i < names.Length; i++) {
                Process[] procs = null;
                try {
                    procs = Process.GetProcessesByName(names[i]);
                    for (int j = 0; j < procs.Length; j++) {
                        try {
                            procs[j].Kill();
                            killed++;
                        } catch { }
                    }
                } catch { }
                finally {
                    DisposeProcs(procs);
                }
            }
            return killed;
        }

        private static int KillWindowlessGroups(string[][] groups) {
            int killed = 0;
            int fgPid = GetForegroundPid();
            for (int g = 0; g < groups.Length; g++) {
                List<Process> groupProcs = new List<Process>();
                try {
                    for (int n = 0; n < groups[g].Length; n++) {
                        Process[] found = null;
                        try {
                            found = Process.GetProcessesByName(groups[g][n]);
                            if (found != null) {
                                groupProcs.AddRange(found);
                            }
                        } catch { }
                    }
                    if (groupProcs.Count == 0) continue;

                    bool hasVisible = false;
                    for (int i = 0; i < groupProcs.Count; i++) {
                        try {
                            IntPtr hwnd = groupProcs[i].MainWindowHandle;
                            if (hwnd != IntPtr.Zero && IsWindowVisible(hwnd)) {
                                hasVisible = true;
                                break;
                            }
                        } catch { }
                    }

                    if (!hasVisible) {
                        for (int i = 0; i < groupProcs.Count; i++) {
                            try {
                                groupProcs[i].Kill();
                                killed++;
                            } catch { }
                        }
                    } else {
                        for (int i = 0; i < groupProcs.Count; i++) {
                            try {
                                if (groupProcs[i].Id != fgPid) {
                                    ApplyEcoAndPriority(groupProcs[i], true);
                                }
                            } catch { }
                        }
                    }
                } finally {
                    for (int i = 0; i < groupProcs.Count; i++) {
                        try { groupProcs[i].Dispose(); } catch { }
                    }
                }
            }
            return killed;
        }

        private static int DemoteEcoProcesses(string[] names) {
            int count = 0;
            int fgPid = GetForegroundPid();
            for (int i = 0; i < names.Length; i++) {
                Process[] procs = null;
                try {
                    procs = Process.GetProcessesByName(names[i]);
                    for (int j = 0; j < procs.Length; j++) {
                        if (procs[j].Id == fgPid) continue;
                        if (ApplyEcoAndPriority(procs[j], true)) {
                            count++;
                        }
                    }
                } catch { }
                finally {
                    DisposeProcs(procs);
                }
            }
            return count;
        }

        private static bool ApplyEcoAndPriority(Process p, bool veryLowMemory) {
            bool ok = false;
            try {
                if (p.PriorityClass != ProcessPriorityClass.BelowNormal && p.PriorityClass != ProcessPriorityClass.Idle) {
                    p.PriorityClass = ProcessPriorityClass.BelowNormal;
                }
            } catch { }

            IntPtr hProc = IntPtr.Zero;
            try {
                hProc = OpenProcess(PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION, false, p.Id);
                if (hProc != IntPtr.Zero) {
                    PROCESS_POWER_THROTTLING_STATE eco = new PROCESS_POWER_THROTTLING_STATE();
                    eco.Version = 1;
                    eco.ControlMask = 1;
                    eco.StateMask = 1;
                    SetProcessInformation(hProc, ProcessPowerThrottling, ref eco, (uint)Marshal.SizeOf(typeof(PROCESS_POWER_THROTTLING_STATE)));

                    MEMORY_PRIORITY_INFORMATION mem = new MEMORY_PRIORITY_INFORMATION();
                    mem.MemoryPriority = veryLowMemory ? MEMORY_PRIORITY_VERY_LOW : MEMORY_PRIORITY_LOW;
                    SetProcessInformation(hProc, ProcessMemoryPriority, ref mem, (uint)Marshal.SizeOf(typeof(MEMORY_PRIORITY_INFORMATION)));
                    ok = true;
                }
            } catch { }
            finally {
                if (hProc != IntPtr.Zero) {
                    CloseHandle(hProc);
                }
            }
            return ok;
        }

        private static long GetCombinedWorkingSetBytes(string[] names, int excludePid) {
            long total = 0;
            for (int i = 0; i < names.Length; i++) {
                Process[] procs = null;
                try {
                    procs = Process.GetProcessesByName(names[i]);
                    for (int j = 0; j < procs.Length; j++) {
                        try {
                            if (procs[j].Id == excludePid) return 0;
                            total += procs[j].WorkingSet64;
                        } catch { }
                    }
                } catch { }
                finally {
                    DisposeProcs(procs);
                }
            }
            return total;
        }

        private static void TrimWorkingSets(string[] names) {
            for (int i = 0; i < names.Length; i++) {
                Process[] procs = null;
                try {
                    procs = Process.GetProcessesByName(names[i]);
                    for (int j = 0; j < procs.Length; j++) {
                        IntPtr hProc = IntPtr.Zero;
                        try {
                            hProc = OpenProcess(PROCESS_SET_QUOTA | PROCESS_QUERY_LIMITED_INFORMATION, false, procs[j].Id);
                            if (hProc != IntPtr.Zero) {
                                EmptyWorkingSet(hProc);
                            }
                        } catch { }
                        finally {
                            if (hProc != IntPtr.Zero) CloseHandle(hProc);
                        }
                    }
                } catch { }
                finally {
                    DisposeProcs(procs);
                }
            }
        }

        private static void DisposeProcs(Process[] procs) {
            if (procs == null) return;
            for (int i = 0; i < procs.Length; i++) {
                try { procs[i].Dispose(); } catch { }
            }
        }

        private static long GetAvailPhysMB() {
            try {
                MEMORYSTATUSEX mem = new MEMORYSTATUSEX();
                mem.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
                if (GlobalMemoryStatusEx(ref mem)) {
                    return (long)(mem.ullAvailPhys / (1024UL * 1024UL));
                }
            } catch { }
            return 0;
        }

        private static void TrimSelf() {
            try {
                using (Process self = Process.GetCurrentProcess()) {
                    try {
                        if (self.PriorityClass != ProcessPriorityClass.BelowNormal) {
                            self.PriorityClass = ProcessPriorityClass.BelowNormal;
                        }
                    } catch { }
                    MEMORY_PRIORITY_INFORMATION low = new MEMORY_PRIORITY_INFORMATION();
                    low.MemoryPriority = MEMORY_PRIORITY_LOW;
                    SetProcessInformation(self.Handle, ProcessMemoryPriority, ref low, (uint)Marshal.SizeOf(typeof(MEMORY_PRIORITY_INFORMATION)));
                    EmptyWorkingSet(self.Handle);
                }
            } catch { }
        }

        private static string ReadPowerLine() {
            try {
                PowerLineStatus pls = SystemInformation.PowerStatus.PowerLineStatus;
                if (pls == PowerLineStatus.Online) return "Online";
                if (pls == PowerLineStatus.Offline) return "Offline";
            } catch { }
            return "Unknown";
        }

        private void TriggerOnPowerChange() {
            try {
                DateTime now = DateTime.UtcNow;
                if ((now - _lastTriggerUtc).TotalMilliseconds < 1200) {
                    return;
                }
                if (_activePowerJob != null) {
                    try {
                        if (!_activePowerJob.HasExited) {
                            return;
                        }
                        _activePowerJob.Dispose();
                    } catch { }
                    _activePowerJob = null;
                }
                _lastTriggerUtc = now;

                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = "powershell.exe";
                psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + ScriptPath + "\" -Action OnPowerChange";
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.WindowStyle = ProcessWindowStyle.Hidden;
                _activePowerJob = Process.Start(psi);
            } catch (Exception ex) {
                WriteLog("Error launching OnPowerChange: " + ex.Message);
            }
        }

        private static void WriteLog(string msg) {
            try {
                if (!Directory.Exists(BaseDir)) Directory.CreateDirectory(BaseDir);
                UTF8Encoding utf8NoBom = new UTF8Encoding(false);
                if (File.Exists(LogPath)) {
                    FileInfo fi = new FileInfo(LogPath);
                    if (fi.Length > MaxLogBytes) {
                        string[] existing = File.ReadAllLines(LogPath, utf8NoBom);
                        int start = Math.Max(0, existing.Length - MaxLogLinesKeep);
                        string[] kept = new string[existing.Length - start];
                        Array.Copy(existing, start, kept, 0, kept.Length);
                        File.WriteAllLines(LogPath, kept, utf8NoBom);
                    }
                }
                string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + msg + Environment.NewLine;
                File.AppendAllText(LogPath, line, utf8NoBom);
            } catch { }
        }

        protected override void Dispose(bool disposing) {
            if (disposing) {
                try { SystemEvents.PowerModeChanged -= OnSystemPowerModeChanged; } catch { }
                try { _burstTimer.Stop(); _burstTimer.Dispose(); } catch { }
                try { _ecoGuardianTimer.Stop(); _ecoGuardianTimer.Dispose(); } catch { }
                try { _startupEcoTimer.Stop(); _startupEcoTimer.Dispose(); } catch { }
                if (_activePowerJob != null) {
                    try { _activePowerJob.Dispose(); } catch { }
                    _activePowerJob = null;
                }
                if (_hAcdcNotify != IntPtr.Zero) {
                    try { UnregisterPowerSettingNotification(_hAcdcNotify); } catch { }
                    _hAcdcNotify = IntPtr.Zero;
                }
                if (_hDisplayNotify != IntPtr.Zero) {
                    try { UnregisterPowerSettingNotification(_hDisplayNotify); } catch { }
                    _hDisplayNotify = IntPtr.Zero;
                }
            }
            base.Dispose(disposing);
        }

        [STAThread]
        public static void Main() {
            bool createdNew = false;
            using (Mutex mutex = new Mutex(true, @"Local\ModoApagonNativeWatcher", out createdNew)) {
                if (!createdNew) return;
                TrimSelf();
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                using (WatcherForm form = new WatcherForm()) {
                    Application.Run(form);
                }
            }
        }
    }
}
