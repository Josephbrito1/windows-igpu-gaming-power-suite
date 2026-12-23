using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace FH4Guardian
{
    internal static class Program
    {
        private static readonly string LogPath = ResolveLogPath();
        private const long MaxLogBytes = 512L * 1024L;
        private const int MaxLogLinesKeep = 400;
        private const int RamReliefThresholdMB = 520;
        private const int RamEmergencyThresholdMB = 320;
        private const int RamReliefCooldownSec = 90;

        private static string ResolveLogPath()
        {
            try
            {
                string baseDir = AppDomain.CurrentDomain.BaseDirectory;
                if (!string.IsNullOrEmpty(baseDir))
                {
                    return Path.Combine(baseDir, "modo-juego.log");
                }
            }
            catch { }
            return @"C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\modo-juego.log";
        }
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
        private static extern bool SetProcessInformation(
            IntPtr hProcess,
            int ProcessInformationClass,
            ref MEMORY_PRIORITY_INFORMATION ProcessInformation,
            uint ProcessInformationSize);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetProcessInformation(
            IntPtr hProcess,
            int ProcessInformationClass,
            ref PROCESS_POWER_THROTTLING_STATE ProcessInformation,
            uint ProcessInformationSize);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CloseHandle(IntPtr hObject);

        private static readonly string[] InitialKillNames = new string[]
        {
            "WidgetBoard", "Widgets", "WidgetService", "WhatsApp", "WhatsApp.Root", "Counterz",
            "CrossDeviceResume", "HPMediaNetwork", "HPSystemEventUtilityHost",
            "HPSystemEventUtilityBackground", "HpseuHostLauncher", "DriverBooster",
            "PhoneExperienceHost", "GameBar", "GameBarFTServer", "GameBarPresenceWriter",
            "XboxPcApp", "BraveUpdate", "GoogleUpdate", "MicrosoftEdgeUpdate"
        };

        private static readonly string[] LoopKillNames = new string[]
        {
            "WidgetBoard", "Widgets", "WidgetService", "WhatsApp", "WhatsApp.Root", "Counterz",
            "CrossDeviceResume", "HPMediaNetwork", "DriverBooster",
            "PhoneExperienceHost", "GameBar", "GameBarFTServer", "GameBarPresenceWriter",
            "XboxPcApp", "BraveUpdate", "GoogleUpdate", "MicrosoftEdgeUpdate"
        };

        private static readonly string[] InitialDemoteNames = new string[]
        {
            "steamwebhelper", "SearchHost", "StartMenuExperienceHost",
            "TextInputHost", "LockApp", "msedgewebview2", "RuntimeBroker"
        };

        private static readonly string[] LoopDemoteNames = new string[]
        {
            "steamwebhelper", "SearchHost", "msedgewebview2"
        };

        private static readonly string[] TrimNames = new string[]
        {
            "steamwebhelper", "SearchHost", "StartMenuExperienceHost",
            "TextInputHost", "msedgewebview2", "ShellExperienceHost",
            "SystemSettings", "ApplicationFrameHost"
        };

        private static bool IsFH4Unresponsive()
        {
            Process[] procs = null;
            try
            {
                procs = Process.GetProcessesByName("ForzaHorizon4");
                if (procs == null) return false;
                for (int i = 0; i < procs.Length; i++)
                {
                    try
                    {
                        if (procs[i].MainWindowHandle != IntPtr.Zero && !procs[i].Responding)
                        {
                            return true;
                        }
                    }
                    catch { }
                }
                return false;
            }
            catch
            {
                return false;
            }
            finally
            {
                if (procs != null)
                {
                    for (int i = 0; i < procs.Length; i++)
                    {
                        try { procs[i].Dispose(); } catch { }
                    }
                }
            }
        }
        private static long GetAvailPhysMB()
        {
            MEMORYSTATUSEX mem = new MEMORYSTATUSEX();
            mem.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
            if (GlobalMemoryStatusEx(ref mem))
            {
                return (long)(mem.ullAvailPhys / (1024UL * 1024UL));
            }
            return 0;
        }

        private static void BoostGameProcess()
        {
            Process[] procs = null;
            try
            {
                procs = Process.GetProcessesByName("ForzaHorizon4");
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
                    IntPtr hProc = IntPtr.Zero;
                    try
                    {
                        hProc = OpenProcess(PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION, false, procs[i].Id);
                        if (hProc != IntPtr.Zero)
                        {
                            PROCESS_POWER_THROTTLING_STATE ecoOff = new PROCESS_POWER_THROTTLING_STATE();
                            ecoOff.Version = 1;
                            ecoOff.ControlMask = 1;
                            ecoOff.StateMask = 0;
                            SetProcessInformation(hProc, ProcessPowerThrottling, ref ecoOff, (uint)Marshal.SizeOf(typeof(PROCESS_POWER_THROTTLING_STATE)));
                        }
                    }
                    catch { }
                    finally
                    {
                        if (hProc != IntPtr.Zero) CloseHandle(hProc);
                    }
                }
            }
            catch { }
            finally
            {
                if (procs != null)
                {
                    for (int i = 0; i < procs.Length; i++)
                    {
                        try { procs[i].Dispose(); } catch { }
                    }
                }
            }
        }

        private static bool IsFH4Running()
        {
            Process[] procs = null;
            try
            {
                procs = Process.GetProcessesByName("ForzaHorizon4");
                return procs != null && procs.Length > 0;
            }
            catch
            {
                return false;
            }
            finally
            {
                if (procs != null)
                {
                    for (int i = 0; i < procs.Length; i++)
                    {
                        try { procs[i].Dispose(); } catch { }
                    }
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
                    for (int j = 0; j < procs.Length; j++)
                    {
                        try
                        {
                            procs[j].Kill();
                        }
                        catch { }
                    }
                }
                catch { }
                finally
                {
                    if (procs != null)
                    {
                        for (int j = 0; j < procs.Length; j++)
                        {
                            try { procs[j].Dispose(); } catch { }
                        }
                    }
                }
            }
        }

        private static void DemoteMemoryPriority(string[] names, bool setSteamWebHelperIdle)
        {
            MEMORY_PRIORITY_INFORMATION memPrio = new MEMORY_PRIORITY_INFORMATION();
            memPrio.MemoryPriority = MEMORY_PRIORITY_VERY_LOW;
            uint structSize = (uint)Marshal.SizeOf(typeof(MEMORY_PRIORITY_INFORMATION));

            for (int i = 0; i < names.Length; i++)
            {
                string name = names[i];
                Process[] procs = null;
                try
                {
                    procs = Process.GetProcessesByName(name);
                    for (int j = 0; j < procs.Length; j++)
                    {
                        Process p = procs[j];
                        if (setSteamWebHelperIdle && string.Equals(name, "steamwebhelper", StringComparison.OrdinalIgnoreCase))
                        {
                            try
                            {
                                if (p.PriorityClass != ProcessPriorityClass.Idle)
                                {
                                    p.PriorityClass = ProcessPriorityClass.Idle;
                                }
                            }
                            catch { }
                        }

                        IntPtr hProc = IntPtr.Zero;
                        try
                        {
                            hProc = OpenProcess(PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION, false, p.Id);
                            if (hProc != IntPtr.Zero)
                            {
                                SetProcessInformation(hProc, ProcessMemoryPriority, ref memPrio, structSize);
                                if (setSteamWebHelperIdle && string.Equals(name, "steamwebhelper", StringComparison.OrdinalIgnoreCase))
                                {
                                    PROCESS_POWER_THROTTLING_STATE eco = new PROCESS_POWER_THROTTLING_STATE();
                                    eco.Version = 1;
                                    eco.ControlMask = 1;
                                    eco.StateMask = 1;
                                    SetProcessInformation(hProc, ProcessPowerThrottling, ref eco, (uint)Marshal.SizeOf(typeof(PROCESS_POWER_THROTTLING_STATE)));
                                }
                            }
                        }
                        catch { }
                        finally
                        {
                            if (hProc != IntPtr.Zero)
                            {
                                CloseHandle(hProc);
                            }
                        }
                    }
                }
                catch { }
                finally
                {
                    if (procs != null)
                    {
                        for (int j = 0; j < procs.Length; j++)
                        {
                            try { procs[j].Dispose(); } catch { }
                        }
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
                        IntPtr hProc = IntPtr.Zero;
                        try
                        {
                            hProc = OpenProcess(PROCESS_SET_QUOTA | PROCESS_QUERY_LIMITED_INFORMATION, false, procs[j].Id);
                            if (hProc != IntPtr.Zero)
                            {
                                EmptyWorkingSet(hProc);
                            }
                        }
                        catch { }
                        finally
                        {
                            if (hProc != IntPtr.Zero)
                            {
                                CloseHandle(hProc);
                            }
                        }
                    }
                }
                catch { }
                finally
                {
                    if (procs != null)
                    {
                        for (int j = 0; j < procs.Length; j++)
                        {
                            try { procs[j].Dispose(); } catch { }
                        }
                    }
                }
            }
        }

        private static void TrimSelf()
        {
            try
            {
                using (Process self = Process.GetCurrentProcess())
                {
                    EmptyWorkingSet(self.Handle);
                }
            }
            catch { }
        }

        private static string ExtractCrashAttr(string xml, string name)
        {
            Match m = Regex.Match(xml, "<" + Regex.Escape(name) + "\\s+Value=\"([^\"]*)\"");
            return m.Success ? m.Groups[1].Value : "";
        }

        private static string BuildCrashDiagnostic(DateTime sessionLaunchUtc)
        {
            try
            {
                string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
                if (string.IsNullOrEmpty(localAppData)) return "";
                string crashPath = Path.Combine(localAppData, @"ForzaHorizon4\scratch\CrashReport.xml");
                if (!File.Exists(crashPath)) return "";
                if (File.GetLastWriteTimeUtc(crashPath) < sessionLaunchUtc) return "";

                string xml = File.ReadAllText(crashPath);
                string d3d = ExtractCrashAttr(xml, "D3D_HR_ERROR");
                string usedStr = ExtractCrashAttr(xml, "VRAM_USED");
                string budgetStr = ExtractCrashAttr(xml, "VRAM_BUDGET");
                string uiScene = ExtractCrashAttr(xml, "UI_SCENE");
                string texQuality = ExtractCrashAttr(xml, "UserConfig_EnvironmentTextureQualityId");
                long usedBytes = 0;
                long budgetBytes = 0;
                long.TryParse(usedStr, out usedBytes);
                long.TryParse(budgetStr, out budgetBytes);
                long usedMB = usedBytes / (1024L * 1024L);
                long budgetMB = budgetBytes / (1024L * 1024L);
                if (string.IsNullOrEmpty(d3d)) d3d = "N/A";
                if (string.IsNullOrEmpty(uiScene)) uiScene = "N/A";
                if (string.IsNullOrEmpty(texQuality)) texQuality = "N/A";
                return string.Format(" [CRASH D3D={0} VRAM={1}/{2}MB UI={3} TEX={4}]", d3d, usedMB, budgetMB, uiScene, texQuality);
            }
            catch
            {
                return "";
            }
        }

        private static void AppendLog(string line)
        {
            try
            {
                string dir = Path.GetDirectoryName(LogPath);
                if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir))
                {
                    Directory.CreateDirectory(dir);
                }
                UTF8Encoding utf8NoBom = new UTF8Encoding(false);
                if (File.Exists(LogPath))
                {
                    FileInfo fi = new FileInfo(LogPath);
                    if (fi.Length > MaxLogBytes)
                    {
                        string[] existing = File.ReadAllLines(LogPath, utf8NoBom);
                        int start = Math.Max(0, existing.Length - MaxLogLinesKeep);
                        string[] kept = new string[existing.Length - start];
                        Array.Copy(existing, start, kept, 0, kept.Length);
                        File.WriteAllLines(LogPath, kept, utf8NoBom);
                    }
                }
                File.AppendAllText(LogPath, line + Environment.NewLine, utf8NoBom);
            }
            catch { }
        }

        [STAThread]
        private static int Main()
        {
            bool createdNew = false;
            Mutex mutex = null;
            try
            {
                mutex = new Mutex(true, @"Local\FH4NativeGuardianV5", out createdNew);
                if (!createdNew)
                {
                    return 0;
                }

                try
                {
                    using (Process self = Process.GetCurrentProcess())
                    {
                        self.PriorityClass = ProcessPriorityClass.BelowNormal;
                        MEMORY_PRIORITY_INFORMATION lowPrio = new MEMORY_PRIORITY_INFORMATION();
                        lowPrio.MemoryPriority = MEMORY_PRIORITY_LOW;
                        SetProcessInformation(
                            self.Handle,
                            ProcessMemoryPriority,
                            ref lowPrio,
                            (uint)Marshal.SizeOf(typeof(MEMORY_PRIORITY_INFORMATION)));
                        EmptyWorkingSet(self.Handle);
                    }
                }
                catch { }

                // 1. Esperar hasta 180s a que arranque ForzaHorizon4
                DateTime sessionLaunchUtc = DateTime.UtcNow;
                bool fh4Started = false;
                for (int w = 0; w < 36; w++)
                {
                    Thread.Sleep(5000);
                    if (IsFH4Running())
                    {
                        fh4Started = true;
                        break;
                    }
                }

                if (!fh4Started)
                {
                    long availTimeout = GetAvailPhysMB();
                    AppendLog(string.Format("[{0}] v11-guardian: FH4 no inicio en 180s. Libre={1}MB",
                        DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss"), availTimeout));
                    return 0;
                }

                // 2. Primer pase temprano (12s) y segundo pase (25s total) antes de cargar el mundo/carros
                Thread.Sleep(12000);
                BoostGameProcess();
                KillByNames(InitialKillNames);
                DemoteMemoryPriority(InitialDemoteNames, true);
                TrimWorkingSets(TrimNames);
                TrimSelf();

                Thread.Sleep(13000);
                if (IsFH4Running())
                {
                    BoostGameProcess();
                    DemoteMemoryPriority(LoopDemoteNames, true);
                    TrimWorkingSets(TrimNames);
                    TrimSelf();
                }

                long readyMB = GetAvailPhysMB();
                AppendLog(string.Format("[{0}] v11-guardian: FH4 activo (AboveNormal, EcoQoS OFF, 520MB/90s anti-stutter). Listo={1}MB",
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss"), readyMB));

                DateTime sessionStart = DateTime.Now;
                DateTime lastReliefUtc = DateTime.MinValue;
                long minAvailMB = readyMB;
                int reliefCount = 0;
                int tickCount = 0;
                int unresponsiveSec = 0;
                bool forcedHangClose = false;

                // 4. Bucle cada 5s (alivio RAM cada 30s si Libre < 650MB + deteccion segura de cuelgue >= 30s)
                while (IsFH4Running())
                {
                    Thread.Sleep(5000);
                    if (!IsFH4Running())
                    {
                        break;
                    }

                    if (IsFH4Unresponsive())
                    {
                        unresponsiveSec += 5;
                        if (unresponsiveSec >= 30)
                        {
                            DialogResult ans = MessageBox.Show(
                                "Forza Horizon 4 lleva m\u00e1s de 30 segundos sin responder (t\u00edpico al salir del juego).\n\n\u00bfQuieres forzar su cierre ahora sin abrir el Administrador de tareas?",
                                "FH4 Guardi\u00e1n - Juego sin responder",
                                MessageBoxButtons.YesNo,
                                MessageBoxIcon.Warning,
                                MessageBoxDefaultButton.Button1,
                                MessageBoxOptions.DefaultDesktopOnly);

                            if (ans == DialogResult.Yes)
                            {
                                KillByNames(new string[] { "ForzaHorizon4" });
                                forcedHangClose = true;
                                break;
                            }
                            else
                            {
                                unresponsiveSec = -30;
                            }
                        }
                    }
                    else if (unresponsiveSec > 0)
                    {
                        unresponsiveSec = 0;
                    }

                    tickCount++;
                    if (tickCount % 6 == 0)
                    {
                        KillByNames(LoopKillNames);
                        DemoteMemoryPriority(LoopDemoteNames, true);

                        long availMB = GetAvailPhysMB();
                        if (availMB > 0 && availMB < minAvailMB)
                        {
                            minAvailMB = availMB;
                        }

                        bool isEmergency = (availMB > 0 && availMB < RamEmergencyThresholdMB);
                        bool cooldownReady = ((DateTime.UtcNow - lastReliefUtc).TotalSeconds >= RamReliefCooldownSec);
                        if (isEmergency || (availMB > 0 && availMB < RamReliefThresholdMB && cooldownReady))
                        {
                            TrimWorkingSets(TrimNames);
                            lastReliefUtc = DateTime.UtcNow;
                            reliefCount++;
                        }

                        TrimSelf();
                    }
                }

                double minutes = (DateTime.Now - sessionStart).TotalMinutes;
                long finalMB = GetAvailPhysMB();
                string hangNote = forcedHangClose ? " [Cierre forzado tras cuelgue 30s]" : "";
                string crashNote = BuildCrashDiagnostic(sessionLaunchUtc);
                AppendLog(string.Format("[{0}] v11-guardian: Sesion finalizada ({1:F1} min). MinLibre={2}MB AliviosRAM={3} LibreFinal={4}MB{5}{6}",
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss"), minutes, minAvailMB, reliefCount, finalMB, hangNote, crashNote));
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
