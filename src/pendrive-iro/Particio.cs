// Gépmentő pendrive-író – a Ventoy indítópartíciójának (VTOYEFI) független ellenőrzése a nyers lemezről.
// Ok: egy pendrive-on a 32 MB-os VTOYEFI partíció üres volt (a Windows törölte a tartalmát), és a gép csak
// GRUB-parancssorig jutott. Ezért a program a végén maga is megnézi: létezik-e a 2. partíció, FAT-e,
// VTOYEFI-e a címkéje, és megvan-e benne az EFI és a grub mappa.
using System;
using System.IO;
using System.Text;

namespace Gepmento
{
    public class VtoyEfiEredmeny
    {
        public bool Rendben;
        public string Tablazat = "";   // MBR vagy GPT
        public string Cimke = "";
        public long KezdoSzektor, Szektorszam;
        public bool VanEfi, VanGrub;
        public string Hiba = "";
        public override string ToString()
        {
            return Rendben
                ? string.Format("VTOYEFI rendben ({0}, {1} MB, EFI és grub mappa megvan)", Tablazat, Szektorszam * 512 / (1024 * 1024))
                : "VTOYEFI HIBÁS: " + Hiba;
        }
    }

    public static class Particio
    {
        const int Sz = 512;

        static byte[] Olvas(Stream s, long lba, int db)
        {
            var b = new byte[Sz * db];
            s.Seek(lba * Sz, SeekOrigin.Begin);
            int kesz = 0;
            while (kesz < b.Length)
            {
                int n = s.Read(b, kesz, b.Length - kesz);
                if (n <= 0) throw new EndOfStreamException("A lemez rövidebb a vártnál.");
                kesz += n;
            }
            return b;
        }

        public static VtoyEfiEredmeny Ellenoriz(Stream lemez)
        {
            var e = new VtoyEfiEredmeny();
            try
            {
                var mbr = Olvas(lemez, 0, 1);
                if (mbr[510] != 0x55 || mbr[511] != 0xAA) { e.Hiba = "nincs érvényes partíciós tábla"; return e; }
                bool gptVedo = mbr[446 + 4] == 0xEE;
                if (gptVedo)
                {
                    e.Tablazat = "GPT";
                    var fej = Olvas(lemez, 1, 1);
                    if (Encoding.ASCII.GetString(fej, 0, 8) != "EFI PART") { e.Hiba = "sérült GPT-fejléc"; return e; }
                    long bejegyzesLba = BitConverter.ToInt64(fej, 72);
                    int bejegyzesMeret = BitConverter.ToInt32(fej, 84);
                    if (bejegyzesMeret < 128 || bejegyzesMeret > 4096) { e.Hiba = "hibás GPT-bejegyzésméret"; return e; }
                    var bej = Olvas(lemez, bejegyzesLba, (bejegyzesMeret * 2 + Sz - 1) / Sz);
                    long elso = BitConverter.ToInt64(bej, bejegyzesMeret + 32);
                    long utolso = BitConverter.ToInt64(bej, bejegyzesMeret + 40);
                    if (elso == 0) { e.Hiba = "nincs második partíció"; return e; }
                    e.KezdoSzektor = elso; e.Szektorszam = utolso - elso + 1;
                }
                else
                {
                    e.Tablazat = "MBR";
                    int o = 446 + 16; // a 2. bejegyzés
                    if (mbr[o + 4] == 0) { e.Hiba = "nincs második partíció"; return e; }
                    e.KezdoSzektor = BitConverter.ToUInt32(mbr, o + 8);
                    e.Szektorszam = BitConverter.ToUInt32(mbr, o + 12);
                }
                if (e.Szektorszam < 2048 || e.Szektorszam > 1024 * 1024) { e.Hiba = "a második partíció mérete szokatlan (" + e.Szektorszam + " szektor)"; return e; }
                FatOlvas(lemez, e);
                if (e.Hiba != "") return e;
                if (!e.Cimke.StartsWith("VTOYEFI")) { e.Hiba = "a második partíció címkéje nem VTOYEFI (" + e.Cimke + ")"; return e; }
                if (!e.VanEfi || !e.VanGrub) { e.Hiba = "a VTOYEFI partícióból hiányzik " + (!e.VanEfi ? "az EFI" : "a grub") + " mappa (a pendrive nem fog indulni)"; return e; }
                e.Rendben = true;
            }
            catch (Exception ex) { e.Hiba = "olvasási hiba: " + ex.Message; }
            return e;
        }

        static void FatOlvas(Stream lemez, VtoyEfiEredmeny e)
        {
            var bs = Olvas(lemez, e.KezdoSzektor, 1);
            if (bs[510] != 0x55 || bs[511] != 0xAA) { e.Hiba = "a második partíció nincs formázva (üres)"; return; }
            int bajtPerSzektor = BitConverter.ToUInt16(bs, 11);
            int szektorPerKlaszter = bs[13];
            int fenntartott = BitConverter.ToUInt16(bs, 14);
            int fatDb = bs[16];
            int gyokerBejegyzes = BitConverter.ToUInt16(bs, 17);
            long fatMeret = BitConverter.ToUInt16(bs, 22);
            bool fat32 = fatMeret == 0;
            if (bajtPerSzektor != 512 || szektorPerKlaszter == 0 || fatDb == 0) { e.Hiba = "a második partíció nem FAT fájlrendszer"; return; }
            if (fat32) fatMeret = BitConverter.ToUInt32(bs, 36);
            e.Cimke = Encoding.ASCII.GetString(bs, fat32 ? 71 : 43, 11).Trim();
            long fatKezd = e.KezdoSzektor + fenntartott;
            long gyokerKezd = fatKezd + fatDb * fatMeret;
            long adatKezd = gyokerKezd + (gyokerBejegyzes * 32 + 511) / 512;
            byte[] gyoker;
            if (!fat32)
                gyoker = Olvas(lemez, gyokerKezd, (gyokerBejegyzes * 32 + 511) / 512);
            else
            {
                // FAT32: a gyökérkönyvtár egy klaszterlánc; elég az első néhány klaszter
                long klaszter = BitConverter.ToUInt32(bs, 44);
                adatKezd = gyokerKezd;
                var ms = new MemoryStream();
                for (int i = 0; i < 8 && klaszter >= 2 && klaszter < 0x0FFFFFF8; i++)
                {
                    var adat = Olvas(lemez, adatKezd + (klaszter - 2) * szektorPerKlaszter, szektorPerKlaszter);
                    ms.Write(adat, 0, adat.Length);
                    var fat = Olvas(lemez, fatKezd + klaszter * 4 / 512, 1);
                    klaszter = BitConverter.ToUInt32(fat, (int)(klaszter * 4 % 512)) & 0x0FFFFFFF;
                }
                gyoker = ms.ToArray();
            }
            for (int i = 0; i + 32 <= gyoker.Length; i += 32)
            {
                byte elso = gyoker[i];
                if (elso == 0) break;
                if (elso == 0xE5) continue;
                byte attr = gyoker[i + 11];
                if (attr == 0x0F) continue; // hosszú név
                string nev = Encoding.ASCII.GetString(gyoker, i, 11);
                if ((attr & 0x08) != 0) { if (e.Cimke == "" || e.Cimke == "NO NAME") e.Cimke = nev.Trim(); continue; }
                if ((attr & 0x10) == 0) continue;
                string t = nev.Trim().ToUpperInvariant();
                if (t == "EFI") e.VanEfi = true;
                if (t == "GRUB") e.VanGrub = true;
            }
        }
    }
}
