// Gépmentő pendrive-író – a teljes folyamat, a felülettől függetlenül (tesztelhető).
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Threading;

namespace Gepmento
{
    public class Beallitas
    {
        public Manifest Lista;
        public UsbLemez Lemez;
        public bool Frissites;                 // meglévő Ventoy-pendrive: frissítés, az adatok megmaradnak
        public List<Letoltendo> Valasztott = new List<Letoltendo>();
        public string Gyorsitotar;             // a Ventoy és a Gépmentő zip helye a gépen
        public string BeepitettMappa;          // Store-csomag: a programmal együtt telepített zipek mappája (vagy null)
    }

    public interface IJelzo
    {
        void Lepes(string szoveg);
        void Haladas(double arany, string szoveg);  // arany: 0..1, vagy -1 (ismeretlen)
        void Naplo(string szoveg);
    }

    // A lemezműveletek külön felületen, hogy a folyamat Windows nélkül is tesztelhető legyen.
    public interface ILemezMuvelet
    {
        bool VentoyTelepit(string ventoyMappa, int lemez, bool frissites, Action<int> szazalek, Action<string> naplo, CancellationToken stop);
        char VentoyBetu(int lemez);
        VtoyEfiEredmeny EfiEllenoriz(int lemez);
        long SzabadHely(char betu);
        bool UgyanazALemez(UsbLemez lemez);    // közvetlenül írás előtt: még mindig ugyanaz a pendrive van-e ezen a sorszámon
    }

    public class WindowsLemez : ILemezMuvelet
    {
        public bool VentoyTelepit(string m, int l, bool f, Action<int> sz, Action<string> n, CancellationToken s) { return VentoyTelepito.Futtat(m, l, f, sz, n, s); }
        public char VentoyBetu(int l) { return Lemezek.VentoyBetu(l, 90); }
        public VtoyEfiEredmeny EfiEllenoriz(int l) { using (var s = Lemezek.NyersMegnyit(l)) return Particio.Ellenoriz(s); }
        public long SzabadHely(char b) { return new DriveInfo(b + ":\\").AvailableFreeSpace; }
        public bool UgyanazALemez(UsbLemez l)
        {
            foreach (var m in Lemezek.Usb())
                if (m.Szam == l.Szam) return m.Meret == l.Meret && string.Equals(m.Nev, l.Nev, StringComparison.Ordinal);
            return false;
        }
    }

    public class Folyamat
    {
        readonly Beallitas b; readonly IJelzo j; readonly ILemezMuvelet lm;
        public string GyokerFelulirva; // tesztekhez: a pendrive gyökere betűjel helyett

        public Folyamat(Beallitas beallitas, IJelzo jelzo, ILemezMuvelet lemez) { b = beallitas; j = jelzo; lm = lemez; }

        public const long Tartalek = 512L * 1024 * 1024;

        public static long SzuksegesHely(IEnumerable<Letoltendo> elemek, Manifest m)
        {
            return elemek.Sum(e => e.Meret) + Math.Max(m.Gepmento.Meret * 3, 64L << 20) + Tartalek;
        }

        public void Futtat(CancellationToken stop)
        {
            var naplo = new StringBuilder();
            Action<string> n = s => { naplo.AppendLine(DateTime.Now.ToString("HH:mm:ss") + "  " + s); j.Naplo(s); };
            Directory.CreateDirectory(b.Gyorsitotar);

            // 1. Minden, ami a pendrive-hoz nyúlás előtt letölthető (hálózati hiba így nem hagy félkész pendrive-ot)
            j.Lepes("A Ventoy és a Gépmentő fájljainak letöltése");
            string ventoyZip = Path.Combine(b.Gyorsitotar, "ventoy.zip");
            string gmZip = Path.Combine(b.Gyorsitotar, "gepmento-pendrive.zip");
            ventoyZip = Beszerez(b.Lista.Ventoy, ventoyZip, stop, n);
            gmZip = Beszerez(b.Lista.Gepmento, gmZip, stop, n);
            string ventoyMappa = VentoyTelepito.Kicsomagol(ventoyZip, b.Lista.VentoyMappa, Path.Combine(b.Gyorsitotar, "ventoy"));

            // 2. Ventoy telepítése vagy frissítése
            j.Lepes(b.Frissites ? "A Ventoy frissítése (a pendrive tartalma megmarad)" : "A Ventoy telepítése (a pendrive törlődik)");
            j.Haladas(0, "");
            if (!lm.UgyanazALemez(b.Lemez))
                throw new IOException("A kiválasztott pendrive közben megváltozott vagy kihúzták (" + b.Lemez.Felirat() + "). Biztonsági okból nem írok rá: indítsd újra a programot, és válaszd ki újra a pendrive-ot.");
            bool ok = lm.VentoyTelepit(ventoyMappa, b.Lemez.Szam, b.Frissites, p => j.Haladas(p / 100.0, p + "%"), n, stop);
            if (!ok) throw new IOException("A Ventoy " + (b.Frissites ? "frissítése" : "telepítése") + " nem sikerült. A részletek a naplóban.");
            var efi = lm.EfiEllenoriz(b.Lemez.Szam);
            n(efi.ToString());
            if (!efi.Rendben) throw new IOException("A Ventoy indítópartíciója a telepítés után hibás: " + efi.Hiba);
            string gy = GyokerFelulirva;
            if (gy == null)
            {
                char betu = lm.VentoyBetu(b.Lemez.Szam);
                if (betu == '\0') throw new IOException("A Windows nem csatolta a pendrive adatpartícióját. Húzd ki, dugd vissza, és indítsd újra a programot (frissítés módban folytatja).");
                gy = betu + ":\\";
            }
            n("A pendrive adatpartíciója: " + gy);

            // 3. Hely
            long kell = b.Valasztott.Where(e => !MarMegvan(e, gy)).Sum(e => e.Meret) + Tartalek;
            long van = GyokerFelulirva == null ? lm.SzabadHely(gy[0]) : long.MaxValue;
            if (kell > van) throw new IOException(string.Format("Nincs elég hely a pendrive-on: {0:0.0} GB kellene, {1:0.0} GB szabad.", kell / 1e9, van / 1e9));

            // 4. A Gépmentő fájljai
            j.Lepes("A Gépmentő fájljainak felmásolása");
            var gmFajlok = GepmentoKibont(gmZip, gy, n);

            // 5. Rendszerek és modellek
            int i = 0;
            foreach (var e in b.Valasztott)
            {
                i++;
                string cel = e.HelyiUt(gy);
                if (MarMegvan(e, gy)) { n(e.Fajl + ": már a pendrive-on van, a végén ellenőrzöm."); continue; }
                j.Lepes(string.Format("Letöltés ({0}/{1}): {2}", i, b.Valasztott.Count, e.Cim));
                Letolt(e, cel, stop, n);
            }

            // 6. Visszaellenőrzés a pendrive-ról olvasva
            j.Lepes("A pendrive visszaellenőrzése");
            var hibas = new List<string>();
            foreach (var e in b.Valasztott)
            {
                stop.ThrowIfCancellationRequested();
                string cel = e.HelyiUt(gy);
                string h = Hash(cel, "Ellenőrzés: " + e.Fajl, stop);
                if (h == e.Sha256.ToLowerInvariant()) { n("Rendben: " + e.Fajl); continue; }
                n("ELTÉRÉS: " + e.Fajl + " – újra letöltöm.");
                File.Delete(cel);
                Letolt(e, cel, stop, n);
                if (Hash(cel, "Újraellenőrzés: " + e.Fajl, stop) != e.Sha256.ToLowerInvariant()) hibas.Add(e.Fajl);
            }
            foreach (var kv in gmFajlok)
            {
                string cel = Path.Combine(gy, kv.Key.Replace('/', Path.DirectorySeparatorChar));
                if (!File.Exists(cel) || Hash(cel, null, stop) != kv.Value) hibas.Add(kv.Key);
            }
            n("A Gépmentő fájljai: " + (gmFajlok.Count - hibas.Count(h => gmFajlok.ContainsKey(h))) + "/" + gmFajlok.Count + " rendben.");
            efi = lm.EfiEllenoriz(b.Lemez.Szam);
            n("Záró ellenőrzés: " + efi);
            if (!efi.Rendben) hibas.Add("VTOYEFI indítópartíció");

            // 7. Jegyzőkönyv a pendrive-ra
            var jk = new StringBuilder();
            jk.AppendLine("Gépmentő pendrive – készítési jegyzőkönyv");
            jk.AppendLine("Készült: " + DateTime.Now.ToString("yyyy-MM-dd HH:mm"));
            jk.AppendLine("Ventoy: " + b.Lista.VentoyMappa + (b.Frissites ? " (frissítés)" : " (új telepítés)"));
            jk.AppendLine("Letöltési lista verziója: " + b.Lista.Verzio);
            foreach (var e in b.Valasztott) jk.AppendLine(e.Sha256.ToLowerInvariant() + "  " + e.Fajl);
            jk.AppendLine(hibas.Count == 0 ? "Eredmény: minden fájl és az indítópartíció rendben." : "Eredmény: HIBÁS – " + string.Join(", ", hibas));
            jk.AppendLine();
            jk.Append(naplo);
            File.WriteAllText(Path.Combine(gy, "GEPMENTO_PENDRIVE.txt"), jk.ToString(), new UTF8Encoding(true));

            if (hibas.Count > 0) throw new IOException("A visszaellenőrzés hibát talált: " + string.Join(", ", hibas) + ". Próbáld másik pendrive-val, vagy futtasd újra (frissítés módban folytatja).");
            j.Lepes("Kész");
            j.Haladas(1, "");
        }

        bool MarMegvan(Letoltendo e, string gy)
        {
            var f = new FileInfo(e.HelyiUt(gy));
            return f.Exists && e.Meret > 0 && f.Length == e.Meret;
        }

        // A programmal együtt telepített példányt használja, ha van és ép (Store-csomag); különben letölti.
        string Beszerez(Letoltendo e, string cel, CancellationToken stop, Action<string> n)
        {
            if (!string.IsNullOrEmpty(b.BeepitettMappa))
            {
                string helyi = Path.Combine(b.BeepitettMappa, e.Fajl);
                if (File.Exists(helyi) && Hash(helyi, "Ellenőrzés: " + e.Fajl, stop) == e.Sha256.ToLowerInvariant())
                { n(e.Fajl + ": a programmal együtt telepített példány, ellenőrizve."); return helyi; }
                n(e.Fajl + ": a beépített példány hiányzik vagy eltér, letöltöm.");
            }
            Letolt(e, cel, stop, n);
            return cel;
        }

        void Letolt(Letoltendo e, string cel, CancellationToken stop, Action<string> n)
        {
            if (File.Exists(cel) && (e.Meret == 0 || new FileInfo(cel).Length == e.Meret)
                && Hash(cel, "Meglévő fájl ellenőrzése: " + Path.GetFileName(cel), stop) == e.Sha256.ToLowerInvariant())
            { n(Path.GetFileName(cel) + ": a meglévő példány jó."); return; }
            n("Letöltés: " + e.Fajl + " (" + Letolto.Gazda(e.Cimek[0]) + ")");
            Letolto.Letolt(e, cel, (k, o, s) =>
            {
                string sz = o > 0 ? string.Format("{0:0.00} / {1:0.00} GB", k / 1e9, o / 1e9) : string.Format("{0:0.00} GB", k / 1e9);
                if (s > 0) { sz += string.Format("  ·  {0:0.0} MB/s", s / 1e6); if (o > 0) sz += "  ·  hátra kb. " + Ido((o - k) / s); }
                j.Haladas(o > 0 ? (double)k / o : -1, sz);
            }, stop, n);
        }

        string Hash(string fajl, string felirat, CancellationToken stop)
        {
            return Letolto.FajlHash(fajl, (k, o, s) => { if (felirat != null) j.Haladas(o > 0 ? (double)k / o : -1, felirat); }, stop);
        }

        static string Ido(double mp)
        {
            if (mp < 90) return (int)mp + " mp";
            if (mp < 5400) return (int)(mp / 60) + " perc";
            return string.Format("{0:0.0} óra", mp / 3600);
        }

        // A Gépmentő zipjét a pendrive gyökerébe bontja. Visszaadja a zipben lévő SHA256SUMS.txt szerinti hash-eket
        // (csak a ténylegesen kibontott fájlokra), hogy a végén vissza lehessen ellenőrizni.
        Dictionary<string, string> GepmentoKibont(string zip, string gy, Action<string> n)
        {
            var hashek = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            string teljes = Path.GetFullPath(gy);
            if (!teljes.EndsWith(Path.DirectorySeparatorChar.ToString())) teljes += Path.DirectorySeparatorChar;
            var kibontott = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            using (var z = ZipFile.OpenRead(zip))
            {
                foreach (var e in z.Entries)
                {
                    if (e.FullName.EndsWith("/")) continue;
                    Manifest.BiztonsagosUt(e.FullName.Replace('\\', '/'));
                    string ut = Path.GetFullPath(Path.Combine(gy, e.FullName.Replace('/', Path.DirectorySeparatorChar)));
                    if (!ut.StartsWith(teljes, StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException("Gyanús útvonal: " + e.FullName);
                    Directory.CreateDirectory(Path.GetDirectoryName(ut));
                    e.ExtractToFile(ut, true);
                    kibontott.Add(e.FullName.Replace('\\', '/'));
                }
                var sums = z.GetEntry("SHA256SUMS.txt");
                if (sums != null)
                    using (var r = new StreamReader(sums.Open()))
                    {
                        string sor;
                        while ((sor = r.ReadLine()) != null)
                        {
                            var t = sor.Split(new[] { ' ' }, 2, StringSplitOptions.RemoveEmptyEntries);
                            if (t.Length != 2) continue;
                            string nev = t[1].Trim().TrimStart('*');
                            if (kibontott.Contains(nev)) hashek[nev] = t[0].ToLowerInvariant();
                        }
                    }
            }
            n("Felmásolva: " + kibontott.Count + " fájl a Gépmentő csomagból.");
            return hashek;
        }
    }
}
