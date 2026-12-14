// Gépmentő pendrive-író – belépési pont.
using System;
using System.Linq;
using System.IO;
using System.Reflection;
using System.Security.Principal;
using System.Windows.Forms;

namespace Gepmento
{
    static class Program
    {
        public const string ListaUrl = "https://github.com/Csab-AI/gepmento/releases/latest/download/pendrive-manifest.json";

        [STAThread]
        static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            if (!new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))
            {
                // Saját magát indítja újra emelt joggal (UAC-ablak). Ha már így indult, és mégsem kapott jogot,
                // akkor egy biztonsági program (pl. Norton vizsgálat közben) korlátozott módban futtatja.
                bool marProbalta = Environment.GetCommandLineArgs().Contains("--emelt");
                if (!marProbalta)
                {
                    try
                    {
                        System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Application.ExecutablePath, "--emelt") { UseShellExecute = true, Verb = "runas" });
                        return;
                    }
                    catch (System.ComponentModel.Win32Exception) { /* a felhasználó a UAC-ablakban a Nem-et választotta */ }
                }
                MessageBox.Show(marProbalta
                    ? "A program rendszergazdai jogot kért, de nem kapta meg. Ezt általában egy víruskereső okozza, amely vizsgálat közben korlátozott módban futtatja az ismeretlen programokat (pl. Norton). Várd meg, amíg a vizsgálat befejeződik, vagy vedd fel a GepmentoPendrive.exe-t a víruskereső kivételei közé, majd indítsd újra."
                    : "A pendrive-író rendszergazdai jogot igényel (a Ventoy telepítéséhez). A megjelenő Windows-ablakban válaszd az Igen-t.",
                    "Gépmentő", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            Manifest beepitett = Manifest.Olvas(BeepitettLista());
            Manifest lista = beepitett; string forras = "a programba épített lista (v" + beepitett.Verzio + ")";
            // Store-csomagban a Ventoy és a Gépmentő-fájlok a programmal együtt érkeznek; a listát a Store frissíti.
            if (BeepitettMappa() == null) try
            {
                var friss = Manifest.Olvas(Letolto.Szoveg(ListaUrl, 15000));
                if (friss.Verzio >= beepitett.Verzio) { lista = friss; forras = "a legfrissebb kiadás listája (v" + friss.Verzio + ")"; }
            }
            catch (Exception) { /* nincs internet vagy nincs friss lista: a beépített marad */ }
            Application.Run(new Ablak(lista, forras));
        }

        // A programmal együtt telepített zipek mappája (Microsoft Store-csomag), ha van.
        public static string BeepitettMappa()
        {
            string m = Path.Combine(Application.StartupPath, "csomag");
            return Directory.Exists(m) ? m : null;
        }

        static string BeepitettLista()
        {
            var a = Assembly.GetExecutingAssembly();
            foreach (var n in a.GetManifestResourceNames())
                if (n.EndsWith("pendrive-manifest.json", StringComparison.OrdinalIgnoreCase))
                    using (var r = new StreamReader(a.GetManifestResourceStream(n))) return r.ReadToEnd();
            throw new InvalidOperationException("A programból hiányzik a beépített letöltési lista.");
        }
    }
}
