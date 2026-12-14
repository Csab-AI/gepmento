// Gépmentő pendrive-író – a letöltési lista (manifest). A lista a gepmento tároló legfrissebb
// kiadásából jön (pendrive-manifest.json); ha az nem érhető el, a programba épített példányt használja.
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

namespace Gepmento
{
    [DataContract]
    public class Letoltendo
    {
        [DataMember(Name = "id")] public string Id;
        [DataMember(Name = "group")] public string Csoport;
        [DataMember(Name = "title")] public string Cim;
        [DataMember(Name = "file")] public string Fajl;          // cél a pendrive gyökeréhez képest, / elválasztóval
        [DataMember(Name = "size")] public long Meret;           // bájt; 0 = ismeretlen
        [DataMember(Name = "sha256")] public string Sha256;
        [DataMember(Name = "urls")] public List<string> Cimek;
        [DataMember(Name = "default")] public bool Alapbol;

        public string HelyiUt(string gyoker)
        {
            return Path.Combine(gyoker, Fajl.Replace('/', Path.DirectorySeparatorChar));
        }
    }

    [DataContract]
    public class Manifest
    {
        [DataMember(Name = "version")] public int Verzio;
        [DataMember(Name = "gepmento")] public Letoltendo Gepmento;   // a pendrive fájljai (zip)
        [DataMember(Name = "ventoy")] public Letoltendo Ventoy;       // ventoy-x.y.z-windows.zip
        [DataMember(Name = "ventoyFolder")] public string VentoyMappa; // a zipen belüli mappa, pl. ventoy-1.1.19
        [DataMember(Name = "items")] public List<Letoltendo> Elemek;

        public static Manifest Olvas(string json)
        {
            var ser = new DataContractJsonSerializer(typeof(Manifest));
            using (var ms = new MemoryStream(Encoding.UTF8.GetBytes(json)))
            {
                var m = (Manifest)ser.ReadObject(ms);
                m.Ellenoriz();
                return m;
            }
        }

        // Hibás vagy hiányos listával a program ne kezdjen bele semmibe.
        public void Ellenoriz()
        {
            if (Verzio < 1) throw new InvalidDataException("A letöltési lista verziója hiányzik.");
            if (Gepmento == null || Ventoy == null || Elemek == null) throw new InvalidDataException("A letöltési lista hiányos.");
            if (string.IsNullOrEmpty(VentoyMappa) || VentoyMappa.IndexOfAny(new[] { '/', '\\', ':' }) >= 0)
                throw new InvalidDataException("Hibás Ventoy-mappanév a listában.");
            var ids = new HashSet<string>();
            foreach (var e in Mind())
            {
                if (string.IsNullOrEmpty(e.Id) || !ids.Add(e.Id)) throw new InvalidDataException("Hiányzó vagy ismétlődő azonosító: " + e.Id);
                if (e.Sha256 == null || e.Sha256.Length != 64) throw new InvalidDataException("Hibás ellenőrzőösszeg: " + e.Id);
                foreach (char c in e.Sha256) if (!Uri.IsHexDigit(c)) throw new InvalidDataException("Hibás ellenőrzőösszeg: " + e.Id);
                if (e.Cimek == null || e.Cimek.Count == 0) throw new InvalidDataException("Nincs letöltési cím: " + e.Id);
                foreach (var u in e.Cimek)
                    if (!u.StartsWith("https://", StringComparison.Ordinal)) throw new InvalidDataException("Csak https cím engedélyezett: " + u);
                if (e != Gepmento && e != Ventoy) BiztonsagosUt(e.Fajl);
            }
        }

        // A pendrive-on csak a gyökér alatti, ".." nélküli, relatív útvonal fogadható el.
        public static void BiztonsagosUt(string ut)
        {
            if (string.IsNullOrEmpty(ut) || ut.StartsWith("/") || ut.StartsWith("\\") || ut.Contains(":") || ut.Contains("\\"))
                throw new InvalidDataException("Nem megengedett célútvonal: " + ut);
            foreach (var r in ut.Split('/'))
                if (r == "" || r == "." || r == "..") throw new InvalidDataException("Nem megengedett célútvonal: " + ut);
        }

        public IEnumerable<Letoltendo> Mind()
        {
            yield return Gepmento;
            yield return Ventoy;
            foreach (var e in Elemek) yield return e;
        }
    }
}
