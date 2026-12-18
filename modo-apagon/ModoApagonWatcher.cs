using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace ModoApagon {
    internal class WatcherForm : Form {
        private const int WM_POWERBROADCAST = 0x0218;
        private static readonly string BaseDir = @"C:\Users\Josep\.gemini\antigravity\scratch\modo-apagon";
        private static readonly string ScriptPath = Path.Combine(BaseDir, "ModoApagon.ps1");
        private static readonly string LogPath = Path.Combine(BaseDir, "modo-apagon.log");

        private static Guid GUID_ACDC_POWER_SOURCE = new Guid("5d3e9a59-e9d5-4b00-a6bd-ff34ff516548");
        private static Guid GUID_CONSOLE_DISPLAY_STATE = new Guid("6fe69556-704a-47a0-8f24-c28d936fda47");

        private IntPtr _hAcdcNotify = IntPtr.Zero;
        private IntPtr _hDisplayNotify = IntPtr.Zero;
        private string _lastLine = "";
        private readonly System.Windows.Forms.Timer _burstTimer;
        private int _burstStage = 0;
        private static readonly int[] BurstIntervals = new int[] { 400, 800, 1300 }; // ~400ms, ~1200ms, ~2500ms total

        [DllImport("user32.dll", SetLastError = true)]
        private static extern IntPtr RegisterPowerSettingNotification(IntPtr hRecipient, ref Guid PowerSettingGuid, int Flags);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool UnregisterPowerSettingNotification(IntPtr Handle);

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

            // Ensure handle is created immediately while staying completely hidden
            if (!this.IsHandleCreated) {
                this.CreateHandle();
            }

            _hAcdcNotify = RegisterPowerSettingNotification(this.Handle, ref GUID_ACDC_POWER_SOURCE, 0);
            _hDisplayNotify = RegisterPowerSettingNotification(this.Handle, ref GUID_CONSOLE_DISPLAY_STATE, 0);
            SystemEvents.PowerModeChanged += OnSystemPowerModeChanged;

            _lastLine = ReadPowerLine();
            WriteLog("Native watcher started. Initial PowerLineStatus=" + _lastLine);

            TriggerOnPowerChange();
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
            if (curLine != _lastLine) {
                _lastLine = curLine;
                WriteLog("Power transition detected (native) -> " + curLine);
                TriggerOnPowerChange();
            }
        }

        private static string ReadPowerLine() {
            try {
                PowerLineStatus pls = SystemInformation.PowerStatus.PowerLineStatus;
                if (pls == PowerLineStatus.Online) return "Online";
                if (pls == PowerLineStatus.Offline) return "Offline";
            } catch { }
            return "Unknown";
        }

        private static void TriggerOnPowerChange() {
            try {
                var psi = new ProcessStartInfo();
                psi.FileName = "powershell.exe";
                psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + ScriptPath + "\" -Action OnPowerChange";
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.WindowStyle = ProcessWindowStyle.Hidden;
                Process.Start(psi);
            } catch (Exception ex) {
                WriteLog("Error launching OnPowerChange: " + ex.Message);
            }
        }

        private static void WriteLog(string msg) {
            try {
                if (!Directory.Exists(BaseDir)) Directory.CreateDirectory(BaseDir);
                string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + msg + Environment.NewLine;
                File.AppendAllText(LogPath, line, new UTF8Encoding(false));
            } catch { }
        }

        protected override void Dispose(bool disposing) {
            if (disposing) {
                try { SystemEvents.PowerModeChanged -= OnSystemPowerModeChanged; } catch { }
                try { _burstTimer.Stop(); _burstTimer.Dispose(); } catch { }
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
            using (var mutex = new Mutex(true, @"Local\ModoApagonNativeWatcher", out createdNew)) {
                if (!createdNew) return;
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                using (var form = new WatcherForm()) {
                    Application.Run(form);
                }
            }
        }
    }
}
