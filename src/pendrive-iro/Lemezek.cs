// Gépmentő pendrive-író – USB-lemezek felsorolása (Windows Storage WMI), nyers olvasás.
// Csak USB-buszon lévő, nem rendszer- és nem rendszerindító lemezt kínál fel.
using System;
using System.Collections.Generic;
using System.IO;
using System.Management;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace Gepmento
{
    public class UsbLemez
    {
        public int Szam;              // \\.\PhysicalDriveN
        public string Nev = "";
        public long Meret;
        public List<char> Betuk = new List<char>();
        public bool VanVentoy;        // van VTOYEFI partíció (akár hibás is)
        public VtoyEfiEredmeny Efi;
        public char VentoyBetu;       // a "Ventoy" címkéjű adatpartíció betűjele, ha van
        public string Felirat()
        {
            string b = Betuk.Count > 0 ? " (" + string.Join(", ", Betuk.ConvertAll(c => c + ":")) + ")" : "";
            string v = VanVentoy ? (Efi != null && Efi.Rendben ? " – Ventoy-pendrive" : " – Ventoy-pendrive, HIBÁS indítópartícióval") : "";
            return string.Format("{0}  ·  {1:0.0} GB{2}{3}", Nev.Trim(), Meret / 1e9, b, v);
        }
    }

    public static class Lemezek
    {
        const ushort BusUsb = 7;

        public static List<UsbLemez> Usb()
        {
            var lista = new List<UsbLemez>();
            var scope = new ManagementScope(@"\\.\root\Microsoft\Windows\Storage");
            scope.Connect();
            using (var q = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT Number, FriendlyName, Size, BusType, IsBoot, IsSystem, IsOffline FROM MSFT_Disk")))
            foreach (ManagementObject d in q.Get())
            {
                ushort bus = Convert.ToUInt16(d["BusType"] ?? 0);
                bool boot = Convert.ToBoolean(d["IsBoot"] ?? true), sys = Convert.ToBoolean(d["IsSystem"] ?? true);
                if (bus != BusUsb || boot || sys) continue;
                var l = new UsbLemez
                {
                    Szam = Convert.ToInt32(d["Number"]),
                    Nev = (d["FriendlyName"] ?? "USB-lemez").ToString(),
                    Meret = Convert.ToInt64(d["Size"] ?? 0)
                };
                if (l.Meret <= 0) continue; // kártyaolvasó üres foglalattal
                using (var pq = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT DriveLetter FROM MSFT_Partition WHERE DiskNumber = " + l.Szam)))
                foreach (ManagementObject p in pq.Get())
                {
                    object dl = p["DriveLetter"];
                    char c = dl == null ? '\0' : Convert.ToChar(dl);
                    if (char.IsLetter(c)) l.Betuk.Add(char.ToUpperInvariant(c));
                }
                // a rendszermeghajtót tartalmazó lemez soha
                string sysDrive = Environment.GetEnvironmentVariable("SystemDrive") ?? "C:";
                if (l.Betuk.Contains(char.ToUpperInvariant(sysDrive[0]))) continue;
                foreach (char c in l.Betuk)
                {
                    try { if (string.Equals(new DriveInfo(c + ":\\").VolumeLabel, "Ventoy", StringComparison.OrdinalIgnoreCase)) l.VentoyBetu = c; } catch { }
                }
                try
                {
                    using (var s = NyersMegnyit(l.Szam)) l.Efi = Particio.Ellenoriz(s);
                    l.VanVentoy = l.Efi.Cimke.StartsWith("VTOYEFI");
                }
                catch { l.Efi = null; }
                lista.Add(l);
            }
            return lista;
        }

        // A Ventoy telepítése után megkeresi az adatpartíció betűjelét (a Windows néhány másodperc alatt csatolja).
        public static char VentoyBetu(int lemezSzam, int maxMp)
        {
            var scope = new ManagementScope(@"\\.\root\Microsoft\Windows\Storage");
            scope.Connect();
            for (int i = 0; i < maxMp; i++)
            {
                using (var pq = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT DriveLetter, PartitionNumber FROM MSFT_Partition WHERE DiskNumber = " + lemezSzam)))
                foreach (ManagementObject p in pq.Get())
                {
                    object dl = p["DriveLetter"];
                    char c = dl == null ? '\0' : Convert.ToChar(dl);
                    if (!char.IsLetter(c)) continue;
                    try
                    {
                        var di = new DriveInfo(c + ":\\");
                        if (di.IsReady && string.Equals(di.VolumeLabel, "Ventoy", StringComparison.OrdinalIgnoreCase)) return char.ToUpperInvariant(c);
                    }
                    catch { }
                }
                System.Threading.Thread.Sleep(1000);
            }
            return '\0';
        }

        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr sec, uint disp, uint flags, IntPtr tmpl);

        public static Stream NyersMegnyit(int szam)
        {
            const uint GENERIC_READ = 0x80000000, SHARE_RW = 3, OPEN_EXISTING = 3;
            var h = CreateFile(@"\\.\PhysicalDrive" + szam, GENERIC_READ, SHARE_RW, IntPtr.Zero, OPEN_EXISTING, 0, IntPtr.Zero);
            if (h.IsInvalid) throw new IOException("A lemez nem nyitható meg olvasásra (hiba " + Marshal.GetLastWin32Error() + ").");
            return new FileStream(h, FileAccess.Read, 1); // pufferelés nélkül: a 512 bájtos olvasások igazítva maradnak
        }
    }
}
