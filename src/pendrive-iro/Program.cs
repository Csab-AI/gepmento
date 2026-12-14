// Gépmentő pendrive-író – belépési pont.
using System;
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
                MessageBox.Show("A pendrive-író rendszergazdai jogot igényel (a Ventoy telepítéséhez). Indítsd újra jobb gombbal: „Futtatás rendszergazdaként”.",
                    "Gépmentő", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            Manifest beepitett = Manifest.Olvas(BeepitettLista());
            Manifest lista = beepitett; string forras = "a programba épített lista (v" + beepitett.Verzio + ")";
            try
            {
                var friss = Manifest.Olvas(Letolto.Szoveg(ListaUrl, 15000));
                if (friss.Verzio >= beepitett.Verzio) { lista = friss; forras = "a legfrissebb kiadás listája (v" + friss.Verzio + ")"; }
            }
            catch (Exception) { /* nincs internet vagy nincs friss lista: a beépített marad */ }
            Application.Run(new Ablak(lista, forras));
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
