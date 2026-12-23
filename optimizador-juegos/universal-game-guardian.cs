using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace UniversalGameGuardian
{
    internal static class Program
    {
        private static readonly string LogPath = ResolveLogPath();
        private const long MaxLogBytes = 512L * 1024L;
        private const int MaxLogLinesKeep = 400;
        private const int ProcessMemoryPriority = 0;
        private const int ProcessPowerThrottling = 4;
        private const uint MEMORY_PRIORITY_VERY_LOW = 1;
        private const uint MEMORY_PRIORITY_LOW = 2;
        private const uint PROCESS_SET_INFORMATION = 0x0200;
        private const uint PROCESS_SET_QUOTA = 0x0100;
        private const uint PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
        private struct MEMORYSTATUSEX
        {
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
        private struct MEMORY_PRIORITY_INFORMATION
        {
            public uint MemoryPriority;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct PROCESS_POWER_THROTTLING_STATE
        {
            public uint Version;
            public uint ControlMask;
            public uint StateMask;
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX lpBuffer);

        [DllImport("psapi.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool EmptyWorkingSet(IntPtr hProcess);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetProcessInformation(IntPtr hProcess, int cls, ref MEMORY_PRIORITY_INFORMATION info, uint size);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetProcessInformation(IntPtr hProcess, int cls, ref PROCESS_POWER_THROTTLING_STATE info, uint size);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CloseHandle(IntPtr hObject);

        private static readonly string[] KillOverlayAndUpdateNames = new string[]
        {
            "WidgetBoard", "Widgets", "WidgetService",
            "CrossDeviceResume", "HPMediaNetwork", "DriverBooster",
            "PhoneExperienceHost", "GameBar", "GameBarFTServer", "GameBarPresenceWriter",
            "XboxPcApp", "BraveUpdate", "GoogleUpdate", "MicrosoftEdgeUpdate"
        };

        private static readonly string[] DemoteNames = new string[]
        {
            "steamwebhelper", "SearchHost", "StartMenuExperienceHost",
            "TextInputHost", "LockApp", "msedgewebview2", "RuntimeBroker"
        };

        private static readonly string[] TrimNames = new string[]
        {
            "steamwebhelper", "SearchHost", "StartMenuExperienceHost",
            "TextInputHost", "msedgewebview2", "ShellExperienceHost",
            "SystemSettings", "ApplicationFrameHost"
        };

        private static string ResolveLogPath()
        {
            try
            {
                string baseDir = AppDomain.CurrentDomain.BaseDirectory;
                if (!string.IsNullOrEmpty(baseDir))
                {
                    return Path.Combine(baseDir, "optimizador-juegos.log");
                }
            }
            catch { }
            return @"C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\optimizador-juegos\optimizador-juegos.log";
        }

        private static void AppendLog(string line)
        {
            try
            {
                string dir = Path.GetDirectoryName(LogPath);
                if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir)) Directory.CreateDirectory(dir);
                UTF8Encoding utf8 = new UTF8Encoding(false);
                if (File.Exists(LogPath))
                {
                    FileInfo fi = new FileInfo(LogPath);
                    if (fi.Length > MaxLogBytes)
                    {
                        string[] lines = File.ReadAllLines(LogPath, utf8);
                        int start = Math.Max(0, lines.Length - MaxLogLinesKeep);
                        string[] keep = new string[lines.Length - start];
                        Array.Copy(lines, start, keep, 0, keep.Length);
                        File.WriteAllLines(LogPath, keep, utf8);
                    }
                }
                File.AppendAllText(LogPath, line + Environment.NewLine, utf8);
            }
            catch { }
        }

        private static long GetAvailPhysMB()
        {
            try
            {
                MEMORYSTATUSEX mem = new MEMORYSTATUSEX();
                mem.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
                if (GlobalMemoryStatusEx(ref mem))
                {
                    return (long)(mem.ullAvailPhys / (1024UL * 1024UL));
                }
            }
            catch { }
            return 0;
        }

        private static bool IsGameRunning(string exeName)
        {
            Process[] procs = null;
            try
            {
                procs = Process.GetProcessesByName(exeName);
                return procs != null && procs.Length > 0;
            }
            catch { return false; }
            finally
            {
                if (procs != null)
                {
                    for (int i = 0; i < procs.Length; i++) { try { procs[i].Dispose(); } catch { } }
                }
            }
        }

        private static bool IsGameUnresponsive(string exeName)
        {
            Process[] procs = null;
            try
            {
                procs = Process.GetProcessesByName(exeName);
                if (procs == null) return false;
                for (int i = 0; i < procs.Length; i++)
                {
                    try
                    {
                        if (procs[i].MainWindowHandle != IntPtr.Zero && !procs[i].Responding) return true;
                    }
                    catch { }
                }
                return false;
            }
            catch { return false; }
            finally
            {
                if (procs != null)
                {
                    for (int i = 0; i < procs.Length; i++) { try { procs[i].Dispose(); } catch { } }
                }
            }
        }

        private static void BoostGame(string exeName)
        {
            Process[] procs = null;
            try
            {
                procs = Process.GetProcessesByName(exeName);
                if (procs == null) return;
                for (int i = 0; i < procs.Length; i++)
                {
                    try
                    {
                        if (procs[i].PriorityClass != ProcessPriorityClass.AboveNormal)
                        {
                            procs[i].PriorityClass = ProcessPriorityClass.AboveNormal;
                        }
                    }
                    catch { }
                    IntPtr h = IntPtr.Zero;
                    try
                    {
                        h = OpenProcess(PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION, false, procs[i].Id);
                        if (h != IntPtr.Zero)
                        {
                            PROCESS_POWER_THROTTLING_STATE ecoOff = new PROCESS_POWER_THROTTLING_STATE();
                            ecoOff.Version = 1;
                            ecoOff.ControlMask = 1;
                            ecoOff.StateMask = 0;
                            SetProcessInformation(h, ProcessPowerThrottling, ref ecoOff, (uint)Marshal.SizeOf(typeof(PROCESS_POWER_THROTTLING_STATE)));
                        }
                    }
                    catch { }
                    finally { if (h != IntPtr.Zero) CloseHandle(h); }
                }
            }
            catch { }
            finally
            {
                if (procs != null)
                {
                    for (int i = 0; i < procs.Length; i++) { try { procs[i].Dispose(); } catch { } }
                }
            }
        }

        private static void KillByNames(string[] names)
        {
            for (int i = 0; i < names.Length; i++)
            {
                Process[] procs = null;
                try
                {
                    procs = Process.GetProcessesByName(names[i]);
                    for (int j = 0; j < procs.Length; j++) { try { procs[j].Kill(); } catch { } }
                }
                catch { }
                finally
                {
                    if (procs != null)
                    {
                        for (int j = 0; j < procs.Length; j++) { try { procs[j].Dispose(); } catch { } }
                    }
                }
            }
        }

        private static void DemoteNamesList(string[] names)
        {
            MEMORY_PRIORITY_INFORMATION mem = new MEMORY_PRIORITY_INFORMATION();
            mem.MemoryPriority = MEMORY_PRIORITY_VERY_LOW;
            uint sz = (uint)Marshal.SizeOf(typeof(MEMORY_PRIORITY_INFORMATION));
            for (int i = 0; i < names.Length; i++)
            {
                Process[] procs = null;
                try
                {
                    procs = Process.GetProcessesByName(names[i]);
                    for (int j = 0; j < procs.Length; j++)
                    {
                        if (string.Equals(names[i], "steamwebhelper", StringComparison.OrdinalIgnoreCase))
                        {
                            try { procs[j].PriorityClass = ProcessPriorityClass.Idle; } catch { }
                        }
                        IntPtr h = IntPtr.Zero;
                        try
                        {
                            h = OpenProcess(PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION, false, procs[j].Id);
                            if (h != IntPtr.Zero)
                            {
                                SetProcessInformation(h, ProcessMemoryPriority, ref mem, sz);
                                if (string.Equals(names[i], "steamwebhelper", StringComparison.OrdinalIgnoreCase))
                                {
                                    PROCESS_POWER_THROTTLING_STATE eco = new PROCESS_POWER_THROTTLING_STATE();
                                    eco.Version = 1; eco.ControlMask = 1; eco.StateMask = 1;
                                    SetProcessInformation(h, ProcessPowerThrottling, ref eco, (uint)Marshal.SizeOf(typeof(PROCESS_POWER_THROTTLING_STATE)));
                                }
                            }
                        }
                        catch { }
                        finally { if (h != IntPtr.Zero) CloseHandle(h); }
                    }
                }
                catch { }
                finally
                {
                    if (procs != null)
                    {
                        for (int j = 0; j < procs.Length; j++) { try { procs[j].Dispose(); } catch { } }
                    }
                }
            }
        }

        private static void TrimWorkingSets(string[] names)
        {
            for (int i = 0; i < names.Length; i++)
            {
                Process[] procs = null;
                try
                {
                    procs = Process.GetProcessesByName(names[i]);
                    for (int j = 0; j < procs.Length; j++)
                    {
                        IntPtr h = IntPtr.Zero;
                        try
                        {
                            h = OpenProcess(PROCESS_SET_QUOTA | PROCESS_QUERY_LIMITED_INFORMATION, false, procs[j].Id);
                            if (h != IntPtr.Zero) EmptyWorkingSet(h);
                        }
                        catch { }
                        finally { if (h != IntPtr.Zero) CloseHandle(h); }
                    }
                }
                catch { }
                finally
                {
                    if (procs != null)
                    {
                        for (int j = 0; j < procs.Length; j++) { try { procs[j].Dispose(); } catch { } }
                    }
                }
            }
        }

        private static void TrimSelf()
        {
            try
            {
                using (Process self = Process.GetCurrentProcess()) { EmptyWorkingSet(self.Handle); }
            }
            catch { }
        }

        [STAThread]
        private static int Main(string[] args)
        {
            string exeName = "";
            string label = "";
            string mode = "OpenWorldVRAM";

            for (int i = 0; i < args.Length; i++)
            {
                if (string.Equals(args[i], "--selftest", StringComparison.OrdinalIgnoreCase))
                {
                    Console.WriteLine("[UNIVERSAL-GUARDIAN OK]");
                    return 0;
                }
                if (string.Equals(args[i], "--exe", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length) exeName = args[++i];
                else if (string.Equals(args[i], "--label", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length) label = args[++i];
                else if (string.Equals(args[i], "--mode", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length) mode = args[++i];
            }

            if (string.IsNullOrEmpty(exeName)) return 1;
            if (exeName.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) exeName = exeName.Substring(0, exeName.Length - 4);
            if (string.IsNullOrEmpty(label)) label = exeName;

            int thresholdMB = 540;
            int emergencyMB = 320;
            int cooldownSec = 75;
            if (string.Equals(mode, "Arena60", StringComparison.OrdinalIgnoreCase))
            {
                thresholdMB = 450; emergencyMB = 280; cooldownSec = 90;
            }
            else if (string.Equals(mode, "IndieLight", StringComparison.OrdinalIgnoreCase))
            {
                thresholdMB = 380; emergencyMB = 240; cooldownSec = 120;
            }

            bool createdNew = false;
            Mutex mutex = null;
            try
            {
                mutex = new Mutex(true, @"Local\UniversalGameGuardian_" + exeName, out createdNew);
                if (!createdNew) return 0;

                try
                {
                    using (Process self = Process.GetCurrentProcess())
                    {
                        self.PriorityClass = ProcessPriorityClass.BelowNormal;
                        MEMORY_PRIORITY_INFORMATION low = new MEMORY_PRIORITY_INFORMATION();
                        low.MemoryPriority = MEMORY_PRIORITY_LOW;
                        SetProcessInformation(self.Handle, ProcessMemoryPriority, ref low, (uint)Marshal.SizeOf(typeof(MEMORY_PRIORITY_INFORMATION)));
                        EmptyWorkingSet(self.Handle);
                    }
                }
                catch { }

                bool started = false;
                for (int w = 0; w < 36; w++)
                {
                    Thread.Sleep(5000);
                    if (IsGameRunning(exeName)) { started = true; break; }
                }

                if (!started)
                {
                    AppendLog(string.Format("[{0}] [{1}] No inicio en 180s ({2}). Libre={3}MB",
                        DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss"), label, mode, GetAvailPhysMB()));
                    return 0;
                }

                Thread.Sleep(10000);
                BoostGame(exeName);
                if (!string.Equals(mode, "IndieLight", StringComparison.OrdinalIgnoreCase))
                {
                    KillByNames(KillOverlayAndUpdateNames);
                }
                DemoteNamesList(DemoteNames);
                TrimWorkingSets(TrimNames);
                TrimSelf();

                long readyMB = GetAvailPhysMB();
                AppendLog(string.Format("[{0}] [{1}] Guardian activo ({2}, {3}MB/{4}s, AboveNormal, EcoQoS OFF). Listo={5}MB",
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss"), label, mode, thresholdMB, cooldownSec, readyMB));

                DateTime sessionStart = DateTime.Now;
                DateTime lastReliefUtc = DateTime.MinValue;
                long minAvailMB = readyMB;
                int reliefs = 0;
                int ticks = 0;
                int hangSec = 0;
                bool forcedClose = false;

                while (IsGameRunning(exeName))
                {
                    Thread.Sleep(5000);
                    if (!IsGameRunning(exeName)) break;

                    if (IsGameUnresponsive(exeName))
                    {
                        hangSec += 5;
                        if (hangSec >= 35)
                        {
                            DialogResult ans = MessageBox.Show(
                                label + " lleva mas de 35 segundos sin responder.\n\nQuieres forzar su cierre ahora?",
                                "Togekiss Guardian - Juego sin responder",
                                MessageBoxButtons.YesNo,
                                MessageBoxIcon.Warning,
                                MessageBoxDefaultButton.Button1,
                                MessageBoxOptions.DefaultDesktopOnly);
                            if (ans == DialogResult.Yes)
                            {
                                KillByNames(new string[] { exeName });
                                forcedClose = true;
                                break;
                            }
                            hangSec = -30;
                        }
                    }
                    else if (hangSec > 0) hangSec = 0;

                    ticks++;
                    if (ticks % 6 == 0)
                    {
                        if (!string.Equals(mode, "IndieLight", StringComparison.OrdinalIgnoreCase))
                        {
                            KillByNames(KillOverlayAndUpdateNames);
                        }
                        DemoteNamesList(DemoteNames);
                        long avail = GetAvailPhysMB();
                        if (avail > 0 && avail < minAvailMB) minAvailMB = avail;

                        bool isEmerg = (avail > 0 && avail < emergencyMB);
                        bool cdReady = ((DateTime.UtcNow - lastReliefUtc).TotalSeconds >= cooldownSec);
                        if (isEmerg || (avail > 0 && avail < thresholdMB && cdReady))
                        {
                            TrimWorkingSets(TrimNames);
                            lastReliefUtc = DateTime.UtcNow;
                            reliefs++;
                        }
                        TrimSelf();
                    }
                }

                double mins = (DateTime.Now - sessionStart).TotalMinutes;
                string hangStr = forcedClose ? " [Cierre forzado tras cuelgue]" : "";
                AppendLog(string.Format("[{0}] [{1}] Sesion finalizada ({2:F1} min, {3}). MinLibre={4}MB Alivios={5} LibreFinal={6}MB{7}",
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss"), label, mins, mode, minAvailMB, reliefs, GetAvailPhysMB(), hangStr));
            }
            catch { }
            finally
            {
                if (mutex != null)
                {
                    try { mutex.ReleaseMutex(); } catch { }
                    try { mutex.Dispose(); } catch { }
                }
            }
            return 0;
        }
    }
}
