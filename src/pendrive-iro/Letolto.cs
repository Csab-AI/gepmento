// Gépmentő pendrive-író – folytatható letöltés tükrökkel, menet közbeni SHA-256 számítással.
using System;
using System.IO;
using System.Net;
using System.Security.Cryptography;
using System.Threading;

namespace Gepmento
{
    public delegate void Haladas(long kesz, long osszes, double bajtPerMp);

    public static class Letolto
    {
        static Letolto()
        {
            // TLS 1.2 és 1.3 (Windows 10/11 + .NET 4.8)
            try { ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12 | (SecurityProtocolType)12288; }
            catch (NotSupportedException) { ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12; }
            ServicePointManager.DefaultConnectionLimit = 8;
        }

        public const int Puffer = 1 << 20;

        // Letölti az elemet a cel fájlba. A félkész letöltés a cel + ".part" fájlban marad, és legközelebb onnan folytatódik.
        // Siker esetén a .part átnevezésre kerül. Ha a hash eltér, a következő tükörrel próbálkozik.
        public static void Letolt(Letoltendo e, string cel, Haladas haladas, CancellationToken stop, Action<string> naplo)
        {
            string part = cel + ".part";
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(cel)));
            Exception utolso = null;
            foreach (var url in e.Cimek)
            {
                for (int proba = 1; proba <= 3; proba++)
                {
                    stop.ThrowIfCancellationRequested();
                    try
                    {
                        string hash = EgyLetoltes(url, part, e.Meret, haladas, stop);
                        if (!string.Equals(hash, e.Sha256, StringComparison.OrdinalIgnoreCase))
                        {
                            naplo("Eltérő ellenőrzőösszeg (" + Gazda(url) + "), a félkész fájlt törlöm.");
                            File.Delete(part);
                            utolso = new InvalidDataException("Eltérő ellenőrzőösszeg: " + e.Fajl);
                            if (proba == 1) continue; // egyszer elölről újrapróbálja ugyanonnan
                            break;                    // ez a tükör rossz adatot ad: jöhet a következő
                        }
                        if (File.Exists(cel)) File.Delete(cel);
                        File.Move(part, cel);
                        return;
                    }
                    catch (OperationCanceledException) { throw; }
                    catch (Exception ex) when (ex is WebException || ex is IOException || ex is InvalidDataException)
                    {
                        utolso = ex;
                        naplo("Letöltési hiba (" + Gazda(url) + ", " + proba + ". próba): " + ex.Message);
                        if (ex is IOException && Lemezhiba(ex)) throw; // betelt vagy kihúzott pendrive: nincs értelme újrapróbálni
                        Thread.Sleep(2000 * proba);
                    }
                }
            }
            throw new IOException("Nem sikerült letölteni: " + e.Fajl + (utolso != null ? " – " + utolso.Message : ""), utolso);
        }

        static bool Lemezhiba(Exception ex)
        {
            int hr = ex.HResult & 0xFFFF;
            return hr == 112 /*nincs hely*/ || hr == 21 /*nem kész*/ || hr == 1167 /*eszköz leválasztva*/ || hr == 31;
        }

        public static string Gazda(string url)
        {
            try { return new Uri(url).Host; } catch { return url; }
        }

        // Egy letöltési kísérlet. Visszaadja a teljes fájl SHA-256-ját (kisbetűs hex).
        static string EgyLetoltes(string url, string part, long ismertMeret, Haladas haladas, CancellationToken stop)
        {
            using (var sha = SHA256.Create())
            {
                long megvan = File.Exists(part) ? new FileInfo(part).Length : 0;
                if (ismertMeret > 0 && megvan > ismertMeret) { File.Delete(part); megvan = 0; }
                if (megvan > 0) megvan = Hashel(part, megvan, sha, haladas, ismertMeret, stop); // a meglévő rész hashe
                if (ismertMeret > 0 && megvan == ismertMeret)
                {
                    sha.TransformFinalBlock(new byte[0], 0, 0);
                    return Hex(sha.Hash);
                }

                var req = (HttpWebRequest)WebRequest.Create(url);
                req.UserAgent = "Gepmento-pendrive-iro/1.0 (+https://github.com/Csab-AI/gepmento)";
                req.AllowAutoRedirect = true;
                req.MaximumAutomaticRedirections = 10;
                req.Timeout = 30000;
                req.ReadWriteTimeout = 60000;
                if (megvan > 0) req.AddRange(megvan);
                using (stop.Register(() => { try { req.Abort(); } catch { } }))
                using (var resp = (HttpWebResponse)req.GetResponse())
                {
                    bool folytat = megvan > 0 && resp.StatusCode == HttpStatusCode.PartialContent;
                    if (megvan > 0 && !folytat)
                    {
                        // a szerver nem támogatja a folytatást: elölről
                        megvan = 0;
                        sha.Initialize();
                    }
                    long osszes = ismertMeret > 0 ? ismertMeret : (resp.ContentLength > 0 ? megvan + resp.ContentLength : -1);
                    using (var be = resp.GetResponseStream())
                    using (var ki = new FileStream(part, folytat ? FileMode.Append : FileMode.Create, FileAccess.Write, FileShare.Read, Puffer))
                    {
                        var buf = new byte[Puffer];
                        var ora = System.Diagnostics.Stopwatch.StartNew();
                        long ablakKezd = megvan; double sebesseg = 0; long utolsoJelzes = 0;
                        int n;
                        while ((n = be.Read(buf, 0, buf.Length)) > 0)
                        {
                            stop.ThrowIfCancellationRequested();
                            ki.Write(buf, 0, n);
                            sha.TransformBlock(buf, 0, n, null, 0);
                            megvan += n;
                            if (ismertMeret > 0 && megvan > ismertMeret) throw new InvalidDataException("A szerver több adatot küldött a vártnál.");
                            if (ora.ElapsedMilliseconds - utolsoJelzes > 500)
                            {
                                double mp = ora.Elapsed.TotalSeconds;
                                if (mp > 0) sebesseg = (megvan - ablakKezd) / mp;
                                utolsoJelzes = ora.ElapsedMilliseconds;
                                haladas?.Invoke(megvan, osszes, sebesseg);
                            }
                        }
                        ki.Flush(true);
                        haladas?.Invoke(megvan, osszes, sebesseg);
                    }
                    if (ismertMeret > 0 && megvan != ismertMeret)
                        throw new IOException("Megszakadt a letöltés (" + megvan + " / " + ismertMeret + " bájt).");
                }
                sha.TransformFinalBlock(new byte[0], 0, 0);
                return Hex(sha.Hash);
            }
        }

        // A fájl első 'hossz' bájtját hozzáadja a hash-hez; visszaadja a beolvasott hosszt.
        static long Hashel(string fajl, long hossz, HashAlgorithm sha, Haladas haladas, long osszes, CancellationToken stop)
        {
            using (var f = new FileStream(fajl, FileMode.Open, FileAccess.Read, FileShare.Read, Puffer))
            {
                var buf = new byte[Puffer]; long kesz = 0; int n;
                while (kesz < hossz && (n = f.Read(buf, 0, (int)Math.Min(buf.Length, hossz - kesz))) > 0)
                {
                    stop.ThrowIfCancellationRequested();
                    sha.TransformBlock(buf, 0, n, null, 0);
                    kesz += n;
                    if ((kesz & ((64L << 20) - 1)) < n) haladas?.Invoke(kesz, osszes, 0);
                }
                return kesz;
            }
        }

        // Teljes fájl SHA-256-ja (a pendrive visszaellenőrzéséhez).
        public static string FajlHash(string fajl, Haladas haladas, CancellationToken stop)
        {
            using (var sha = SHA256.Create())
            {
                long hossz = new FileInfo(fajl).Length;
                Hashel(fajl, hossz, sha, (k, o, s) => haladas?.Invoke(k, hossz, s), hossz, stop);
                sha.TransformFinalBlock(new byte[0], 0, 0);
                return Hex(sha.Hash);
            }
        }

        public static string Hex(byte[] b)
        {
            var c = new char[b.Length * 2];
            for (int i = 0; i < b.Length; i++)
            {
                c[2 * i] = "0123456789abcdef"[b[i] >> 4];
                c[2 * i + 1] = "0123456789abcdef"[b[i] & 15];
            }
            return new string(c);
        }

        // Kis szöveges fájl (a letöltési lista) letöltése.
        public static string Szoveg(string url, int timeoutMs)
        {
            var req = (HttpWebRequest)WebRequest.Create(url);
            req.UserAgent = "Gepmento-pendrive-iro/1.0";
            req.Timeout = timeoutMs;
            req.ReadWriteTimeout = timeoutMs;
            using (var resp = req.GetResponse())
            using (var r = new StreamReader(resp.GetResponseStream(), System.Text.Encoding.UTF8))
            {
                var buf = new char[512 * 1024];
                int n = r.ReadBlock(buf, 0, buf.Length);
                if (n == buf.Length) throw new InvalidDataException("A letöltési lista túl nagy.");
                return new string(buf, 0, n);
            }
        }
    }
}
