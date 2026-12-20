// Gépmentő pendrive-író – tesztek (mono alatt is futnak; a Windows-specifikus lemezműveletek álcázva).
// Használat: mono Teszt.exe <munkamappa> <port>
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using Gepmento;

static class Teszt
{
    static int hibak = 0, oke = 0;
    static string M, U;

    static void Ell(bool f, string nev) { if (f) { oke++; Console.WriteLine("  OK   " + nev); } else { hibak++; Console.WriteLine("  HIBA " + nev); } }
    static string Sha(string f) { using (var s = SHA256.Create()) using (var x = File.OpenRead(f)) return Letolto.Hex(s.ComputeHash(x)); }
    static void Nyel(Action a, string nev) { try { a(); Ell(false, nev + " (nem dobott hibát)"); } catch (Exception) { Ell(true, nev); } }

    class Jelzo : IJelzo
    {
        public List<string> Lepesek = new List<string>();
        public void Lepes(string s) { Lepesek.Add(s); }
        public void Haladas(double a, string s) { }
        public void Naplo(string s) { }
    }

    class AlLemez : ILemezMuvelet
    {
        public bool Siker = true; public bool Azonos = true; public VtoyEfiEredmeny Efi = new VtoyEfiEredmeny { Rendben = true }; public List<string> Hivasok = new List<string>();
        public bool VentoyTelepit(string m, int l, bool f, Action<int> sz, Action<string> n, CancellationToken s)
        { Hivasok.Add((f ? "U" : "I") + l + ":" + File.Exists(Path.Combine(m, "Ventoy2Disk.exe"))); sz(100); return Siker; }
        public char VentoyBetu(int l) { return 'Z'; }
        public bool UgyanazALemez(UsbLemez l) { return Azonos; }
        public VtoyEfiEredmeny EfiEllenoriz(int l) { return Efi; }
        public long SzabadHely(char b) { return long.MaxValue; }
    }

    static Letoltendo Elem(string id, string fajl, string forras, params string[] utak)
    {
        return new Letoltendo { Id = id, Fajl = fajl, Cim = id, Meret = new FileInfo(forras).Length, Sha256 = Sha(forras), Cimek = utak.Select(u => U + u).ToList() };
    }

    static void Main(string[] a)
    {
        M = a[0]; U = "http://127.0.0.1:" + a[1] + "/";
        var srv = Path.Combine(M, "srv"); Directory.CreateDirectory(srv);
        var rnd = new Random(42);
        byte[] adat = new byte[5 * 1024 * 1024 + 123]; rnd.NextBytes(adat);
        File.WriteAllBytes(Path.Combine(srv, "nagy.bin"), adat);
        string forras = Path.Combine(srv, "nagy.bin");
        var naplo = new List<string>(); Action<string> n = s => naplo.Add(s);

        Console.WriteLine("1) Letöltési lista");
        string sablon = File.ReadAllText(a[2]);
        string jo = sablon.Replace("@GM_SIZE@", "1").Replace("@GM_SHA256@", new string('a', 64)).Replace("@GM_URL@", "https://example.org/x.zip");
        var m = Manifest.Olvas(jo);
        Ell(m.Elemek.Count == 6 && m.Elemek.All(e => e.Alapbol), "a sablon beolvasható, 6 elem, mind alapból kijelölve");
        Ell(m.Elemek.Sum(e => e.Meret) > 13e9 && m.Elemek.Sum(e => e.Meret) < 14e9, "összméret kb. 13,3 GB");
        Nyel(() => Manifest.Olvas(jo.Replace("AI/Qwen3-0.6B-Q8_0.gguf", "../Qwen.gguf")), "'..' a célútvonalban elutasítva");
        Nyel(() => Manifest.Olvas(jo.Replace("AI/Qwen3-0.6B-Q8_0.gguf", "C:/Windows/x.gguf")), "meghajtós célútvonal elutasítva");
        Nyel(() => Manifest.Olvas(jo.Replace("https://huggingface.co/Qwen", "http://huggingface.co/Qwen")), "nem https cím elutasítva");
        Nyel(() => Manifest.Olvas(jo.Replace("9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031", "9465e63a")), "rövid ellenőrzőösszeg elutasítva");
        Nyel(() => Manifest.Olvas(jo.Replace("\"id\": \"mint-mate\"", "\"id\": \"mint-xfce\"")), "ismétlődő azonosító elutasítva");

        Console.WriteLine("2) Letöltés");
        var cel = Path.Combine(M, "ki"); Directory.CreateDirectory(cel);
        var e1 = Elem("t1", "a.bin", forras, "jo/nagy.bin");
        Letolto.Letolt(e1, Path.Combine(cel, "a.bin"), null, CancellationToken.None, n);
        Ell(Sha(Path.Combine(cel, "a.bin")) == e1.Sha256 && !File.Exists(Path.Combine(cel, "a.bin.part")), "teljes letöltés, a .part átnevezve");

        File.WriteAllBytes(Path.Combine(cel, "b.bin.part"), adat.Take(2 * 1024 * 1024).ToArray());
        Letolto.Letolt(Elem("t2", "b.bin", forras, "jo/nagy.bin"), Path.Combine(cel, "b.bin"), null, CancellationToken.None, n);
        Ell(Sha(Path.Combine(cel, "b.bin")) == e1.Sha256, "folytatás a félkész fájlból (Range)");

        File.WriteAllBytes(Path.Combine(cel, "c.bin.part"), adat.Take(1024 * 1024).ToArray());
        Letolto.Letolt(Elem("t3", "c.bin", forras, "norange/nagy.bin"), Path.Combine(cel, "c.bin"), null, CancellationToken.None, n);
        Ell(Sha(Path.Combine(cel, "c.bin")) == e1.Sha256, "Range-et nem ismerő szerver: elölről, helyes eredmény");

        var hibasPart = adat.Take(1024 * 1024).ToArray(); hibasPart[500] ^= 1;
        File.WriteAllBytes(Path.Combine(cel, "d.bin.part"), hibasPart);
        Letolto.Letolt(Elem("t4", "d.bin", forras, "jo/nagy.bin"), Path.Combine(cel, "d.bin"), null, CancellationToken.None, n);
        Ell(Sha(Path.Combine(cel, "d.bin")) == e1.Sha256, "sérült félkész fájl: eltérő hash után elölről, helyes eredmény");

        Letolto.Letolt(Elem("t5", "e.bin", forras, "rossz/nagy.bin", "jo/nagy.bin"), Path.Combine(cel, "e.bin"), null, CancellationToken.None, n);
        Ell(Sha(Path.Combine(cel, "e.bin")) == e1.Sha256, "rossz tükör után a második tükörről helyes");

        Letolto.Letolt(Elem("t6", "f.bin", forras, "szakad/nagy.bin"), Path.Combine(cel, "f.bin"), null, CancellationToken.None, n);
        Ell(Sha(Path.Combine(cel, "f.bin")) == e1.Sha256, "megszakadt kapcsolat után folytatja");

        Nyel(() => Letolto.Letolt(Elem("t7", "g.bin", forras, "rossz/nagy.bin"), Path.Combine(cel, "g.bin"), null, CancellationToken.None, n), "csak rossz tükör: hiba, nincs hamis siker");
        Ell(!File.Exists(Path.Combine(cel, "g.bin")), "rossz adat nem kerül a célfájlba");

        var cts = new CancellationTokenSource(); cts.Cancel();
        Nyel(() => Letolto.Letolt(Elem("t8", "h.bin", forras, "jo/nagy.bin"), Path.Combine(cel, "h.bin"), null, cts.Token, n), "megszakítás tiszteletben tartva");

        Console.WriteLine("3) VTOYEFI ellenőrzés lemezképeken");
        foreach (var kep in new[] { "jo_mbr.img", "jo_gpt.img", "ures.img", "nincsgrub.img", "rosszcimke.img", "egypart.img" })
        {
            var r = Particio.Ellenoriz(File.OpenRead(Path.Combine(M, kep)));
            bool vart = kep.StartsWith("jo_");
            Ell(r.Rendben == vart, kep + ": " + r);
        }

        Console.WriteLine("4) Teljes folyamat álpendrive-on");
        var gm = Path.Combine(M, "gm"); Directory.CreateDirectory(Path.Combine(gm, "ventoy")); Directory.CreateDirectory(Path.Combine(gm, "Nyelv"));
        File.WriteAllText(Path.Combine(gm, "START.html"), "<h1>start</h1>");
        File.WriteAllText(Path.Combine(gm, "ventoy", "ventoy.json"), "{}");
        File.WriteAllText(Path.Combine(gm, "Nyelv", "a.deb"), "deb");
        var sums = new StringBuilder();
        foreach (var f in new[] { "START.html", "ventoy/ventoy.json", "Nyelv/a.deb" }) sums.AppendLine(Sha(Path.Combine(gm, f.Replace('/', Path.DirectorySeparatorChar))) + "  " + f);
        sums.AppendLine(new string('b', 64) + "  antiX-26.1_386-full.iso");
        File.WriteAllText(Path.Combine(gm, "SHA256SUMS.txt"), sums.ToString());
        string gmZip = Path.Combine(srv, "gm.zip"); if (File.Exists(gmZip)) File.Delete(gmZip);
        ZipFile.CreateFromDirectory(gm, gmZip);
        var vt = Path.Combine(M, "vt"); Directory.CreateDirectory(Path.Combine(vt, "ventoy-9.9.9"));
        File.WriteAllText(Path.Combine(vt, "ventoy-9.9.9", "Ventoy2Disk.exe"), "MZ");
        string vtZip = Path.Combine(srv, "vt.zip"); if (File.Exists(vtZip)) File.Delete(vtZip);
        ZipFile.CreateFromDirectory(vt, vtZip);
        var iso = Path.Combine(srv, "kicsi.iso"); File.WriteAllBytes(iso, adat.Take(3 * 1024 * 1024).ToArray());
        var lista = new Manifest
        {
            Verzio = 1, VentoyMappa = "ventoy-9.9.9",
            Ventoy = Elem("ventoy", "vt.zip", vtZip, "jo/vt.zip"),
            Gepmento = Elem("gepmento", "gm.zip", gmZip, "jo/gm.zip"),
            Elemek = new List<Letoltendo> { Elem("iso", "kicsi.iso", iso, "jo/kicsi.iso"), Elem("modell", "AI/m.gguf", forras, "szakad/nagy.bin") }
        };
        var pd = Path.Combine(M, "pendrive"); if (Directory.Exists(pd)) Directory.Delete(pd, true); Directory.CreateDirectory(pd);
        var al = new AlLemez(); var j = new Jelzo();
        var b = new Beallitas { Lista = lista, Lemez = new UsbLemez { Szam = 3 }, Frissites = false, Valasztott = lista.Elemek, Gyorsitotar = Path.Combine(M, "cache") };
        new Folyamat(b, j, al) { GyokerFelulirva = pd }.Futtat(CancellationToken.None);
        Ell(al.Hivasok.SequenceEqual(new[] { "I3:True" }), "Ventoy telepítés a 3-as lemezre, kicsomagolt Ventoy2Disk.exe-vel");
        Ell(File.Exists(Path.Combine(pd, "START.html")) && File.Exists(Path.Combine(pd, "ventoy", "ventoy.json")) && File.Exists(Path.Combine(pd, "Nyelv", "a.deb")), "a Gépmentő fájljai a gyökérben");
        Ell(Sha(Path.Combine(pd, "kicsi.iso")) == lista.Elemek[0].Sha256 && Sha(Path.Combine(pd, "AI", "m.gguf")) == e1.Sha256, "rendszerkép és modell (alkönyvtárban) a pendrive-on, helyes hash");
        var jk = File.ReadAllText(Path.Combine(pd, "GEPMENTO_PENDRIVE.txt"));
        Ell(jk.Contains("minden fájl és az indítópartíció rendben"), "jegyzőkönyv: rendben");

        // frissítés: a sérült modellt újra kell töltenie, az ép rendszerképet nem
        var mf = Path.Combine(pd, "AI", "m.gguf"); var bb = File.ReadAllBytes(mf); bb[100] ^= 0xFF; File.WriteAllBytes(mf, bb);
        al.Hivasok.Clear(); b.Frissites = true;
        var lekeres0 = Szoveg(U + "lista");
        new Folyamat(b, new Jelzo(), al) { GyokerFelulirva = pd }.Futtat(CancellationToken.None);
        var lekeres1 = Szoveg(U + "lista");
        Ell(al.Hivasok.SequenceEqual(new[] { "U3:True" }), "frissítés módban /U");
        Ell(Sha(mf) == e1.Sha256, "frissítéskor a sérült modell újratöltve");
        Ell(!lekeres1.Substring(lekeres0.Length - 1).Contains("kicsi.iso"), "frissítéskor az ép rendszerképet nem tölti le újra");

        // hibás indítópartíció: a folyamat megáll, és nem jelent sikert
        al.Efi = new VtoyEfiEredmeny { Rendben = false, Hiba = "teszt" };
        Nyel(() => new Folyamat(b, new Jelzo(), al) { GyokerFelulirva = pd }.Futtat(CancellationToken.None), "hibás VTOYEFI esetén megáll");
        al.Efi = new VtoyEfiEredmeny { Rendben = true }; al.Siker = false;
        Nyel(() => new Folyamat(b, new Jelzo(), al) { GyokerFelulirva = pd }.Futtat(CancellationToken.None), "sikertelen Ventoy-telepítésnél megáll");
        // közben kicserélt pendrive: a Ventoy el sem indul
        al.Siker = true; al.Azonos = false; al.Hivasok.Clear();
        Nyel(() => new Folyamat(b, new Jelzo(), al) { GyokerFelulirva = pd }.Futtat(CancellationToken.None), "kicserélt pendrive esetén megáll");
        Ell(al.Hivasok.Count == 0, "kicserélt pendrive esetén a Ventoy nem fut le");
        al.Azonos = true;

        // Store-csomag: a Ventoy és a Gépmentő zip a programmal együtt érkezik, nem tölti le őket
        al.Efi = new VtoyEfiEredmeny { Rendben = true }; al.Siker = true; al.Hivasok.Clear();
        var bem = Path.Combine(M, "beepitett"); Directory.CreateDirectory(bem);
        File.Copy(vtZip, Path.Combine(bem, "vt.zip"), true); File.Copy(gmZip, Path.Combine(bem, "gm.zip"), true);
        Directory.Delete(Path.Combine(M, "cache"), true);
        var pd2 = Path.Combine(M, "pendrive2"); if (Directory.Exists(pd2)) Directory.Delete(pd2, true); Directory.CreateDirectory(pd2);
        var b2 = new Beallitas { Lista = lista, Lemez = new UsbLemez { Szam = 4 }, Frissites = false, Valasztott = new List<Letoltendo> { lista.Elemek[0] }, Gyorsitotar = Path.Combine(M, "cache"), BeepitettMappa = bem };
        var l0 = Szoveg(U + "lista");
        new Folyamat(b2, new Jelzo(), al) { GyokerFelulirva = pd2 }.Futtat(CancellationToken.None);
        var l1 = Szoveg(U + "lista").Substring(l0.Length - 1);
        Ell(!l1.Contains("vt.zip") && !l1.Contains("gm.zip"), "beépített zipek: nincs letöltés");
        Ell(al.Hivasok.SequenceEqual(new[] { "I4:True" }) && File.Exists(Path.Combine(pd2, "START.html")), "beépített zipekből telepít");
        // sérült beépített zip: letölti helyette
        var rz = File.ReadAllBytes(Path.Combine(bem, "gm.zip")); rz[10] ^= 1; File.WriteAllBytes(Path.Combine(bem, "gm.zip"), rz);
        al.Hivasok.Clear(); l0 = Szoveg(U + "lista");
        new Folyamat(b2, new Jelzo(), al) { GyokerFelulirva = pd2 }.Futtat(CancellationToken.None);
        Ell(Szoveg(U + "lista").Substring(l0.Length - 1).Contains("gm.zip"), "sérült beépített zip helyett letölt");

        // gyanús zip-útvonal
        string rosszZip = Path.Combine(srv, "rossz.zip"); if (File.Exists(rosszZip)) File.Delete(rosszZip);
        using (var z = ZipFile.Open(rosszZip, ZipArchiveMode.Create)) using (var w = new StreamWriter(z.CreateEntry("../kiszokott.txt").Open())) w.Write("x");
        al.Siker = true; lista.Gepmento = Elem("gepmento", "gm.zip", rosszZip, "jo/rossz.zip");
        File.Delete(Path.Combine(M, "cache", "gepmento-pendrive.zip"));
        Nyel(() => new Folyamat(b, new Jelzo(), al) { GyokerFelulirva = pd }.Futtat(CancellationToken.None), "'../' a Gépmentő-zipben elutasítva");
        Ell(!File.Exists(Path.Combine(M, "kiszokott.txt")), "a zipből nem került fájl a pendrive-on kívülre");

        Console.WriteLine(string.Format("\n{0} rendben, {1} hiba", oke, hibak));
        Environment.Exit(hibak == 0 ? 0 : 1);
    }

    static string Szoveg(string url) { return Letolto.Szoveg(url, 5000); }
}
