// Gépmentő pendrive-író – a Ventoy telepítése/frissítése a hivatalos Ventoy2Disk.exe parancssoros módjával.
// Dokumentált hívás: Ventoy2Disk.exe VTOYCLI /I /PhyDrive:N  (telepítés, mindent töröl)
//                    Ventoy2Disk.exe VTOYCLI /U /PhyDrive:N  (frissítés, az adatok megmaradnak)
// A Ventoy maga is ellenőrzi, hogy USB-lemezről van-e szó (a /NOUSBCheck kapcsolót szándékosan nem használjuk).
using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Threading;

namespace Gepmento
{
    public static class VentoyTelepito
    {
        public static string Kicsomagol(string zip, string mappaNev, string celGyoker)
        {
            string cel = Path.Combine(celGyoker, mappaNev);
            if (Directory.Exists(cel)) Directory.Delete(cel, true);
            Directory.CreateDirectory(celGyoker);
            string teljesCel = Path.GetFullPath(celGyoker) + Path.DirectorySeparatorChar;
            using (var z = ZipFile.OpenRead(zip))
            {
                foreach (var e in z.Entries)
                {
                    string ut = Path.GetFullPath(Path.Combine(celGyoker, e.FullName));
                    if (!ut.StartsWith(teljesCel, StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException("Gyanús útvonal a Ventoy-csomagban: " + e.FullName);
                    if (e.FullName.EndsWith("/")) { Directory.CreateDirectory(ut); continue; }
                    Directory.CreateDirectory(Path.GetDirectoryName(ut));
                    e.ExtractToFile(ut, true);
                }
            }
            string exe = Path.Combine(cel, "Ventoy2Disk.exe");
            if (!File.Exists(exe)) throw new FileNotFoundException("A Ventoy-csomagban nincs Ventoy2Disk.exe.", exe);
            return cel;
        }

        // Lefuttatja a telepítést/frissítést. Siker esetén igazat ad; a Ventoy naplóját a naplo-ba írja.
        public static bool Futtat(string ventoyMappa, int lemez, bool frissites, Action<int> szazalek, Action<string> naplo, CancellationToken stop)
        {
            foreach (var f in new[] { "cli_percent.txt", "cli_done.txt", "cli_log.txt" })
            {
                string p = Path.Combine(ventoyMappa, f);
                if (File.Exists(p)) File.Delete(p);
            }
            string args = "VTOYCLI " + (frissites ? "/U" : "/I") + " /PhyDrive:" + lemez;
            naplo("Ventoy2Disk.exe " + args);
            var psi = new ProcessStartInfo(Path.Combine(ventoyMappa, "Ventoy2Disk.exe"), args)
            {
                WorkingDirectory = ventoyMappa,
                UseShellExecute = false,
                CreateNoWindow = true
            };
            using (var p = Process.Start(psi))
            {
                var ora = Stopwatch.StartNew();
                string done = Path.Combine(ventoyMappa, "cli_done.txt");
                while (!p.HasExited && !File.Exists(done))
                {
                    if (ora.Elapsed.TotalMinutes > 20) { try { p.Kill(); } catch { } naplo("A Ventoy 20 perc alatt sem végzett."); return false; }
                    // a telepítést nem szakítjuk meg félúton: egy félig megírt pendrive rosszabb, mint a várakozás
                    try
                    {
                        string pc = File.ReadAllText(Path.Combine(ventoyMappa, "cli_percent.txt")).Trim();
                        int v; if (int.TryParse(pc, out v)) szazalek(v);
                    }
                    catch { }
                    Thread.Sleep(500);
                }
                if (!p.WaitForExit(60000)) naplo("A Ventoy2Disk.exe a jelzés után sem lépett ki.");
            }
            string log = "";
            try { log = File.ReadAllText(Path.Combine(ventoyMappa, "cli_log.txt")); } catch { }
            foreach (var sor in log.Split('\n'))
                if (sor.Contains("CLI") || sor.Contains("ERROR") || sor.Contains("Ventoy")) naplo("  " + sor.Trim());
            bool hiba = log.Contains("CLI FAILED");
            return !hiba;
        }
    }
}
