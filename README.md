# Gépmentő – Második rajt

**Régi laptopok és asztali gépek felújítása egyetlen pendrive-ról:** felmérés, a teljes lemez biztonságos törlése, majd automatikus Linux-telepítés magyar nyelvvel. A gép az új tulajdonosnál úgy indul, mint egy új gép: ő adja meg a nevét és a jelszavát.

*English summary below.*

> ⚠️ **A telepítés a kiválasztott lemezen MINDENT végleg töröl** – a Windowst, a fájlokat, a helyreállító partíciókat is. Adatmentés nincs. A program ezt kétszer megerősítteti: lemezválasztás után a `TORLES` szót kell beírni.

## Mit csinál?

1. **Felmérés Windowsban** – a `FELMERES.exe` (Windows XP SP2-től fut, telepítés nélkül) megnézi a processzort, a memóriát és az indítási módot, jelzi, ha Broadcom Wi-Fi-kártya van a gépben, és megmondja, melyik rendszer illik a géphez.
2. **Indítás a pendrive-ról** – a pendrive [Ventoy](https://www.ventoy.net/) menüjéből választható: Linux Mint Xfce, MATE, Cinnamon (64 bites gépekre) vagy antiX (32 bites és nagyon régi gépekre). A rendszer előbb kipróbálható, a gépen ilyenkor semmi nem változik.
3. **Telepítés** – a „Második rajt” ablak a pendrive-ról indított rendszerben magától megnyílik. Telepítéskor:
   - SSD-n előbb a gyártó saját biztonságos törlését próbálja (NVMe format/sanitize, ATA Secure Erase), ha nem érhető el: TRIM;
   - a teljes lemezt nullákkal felülírja, és 64 véletlen mintával, valamint az elejét és a végét visszaolvasva ellenőrzi;
   - telepíti a rendszert magyar nyelvvel, magyar billentyűzettel, budapesti időzónával – a magyar nyelvi csomagokat, a multimédia-kodekeket (`mint-meta-codecs`) és a Firefox/Thunderbird magyar nyelvét internet nélkül, a pendrive-ról (Mintnél; a rendszerfrissítések internetet kérnek). Broadcom Wi-Fi-kártyás gépen a meghajtót is felteszi, a Mint ISO saját csomagtárából;
   - OEM-módba állítja: az első indításkor az új tulajdonos adja meg a nevét és a jelszavát.
4. **Segéd a célgépen** – a menüben a „Segéd – kérdezz a gépről” pont 26 előre megírt, ellenőrzött választ ad a mindennapi kérdésekre (wifi, nyomtatás, programok, fájlok, frissítés…), szabad kérdésekre pedig egy kis helyi AI-modell felel. **Internet nem kell hozzá, semmi nem megy ki a gépről.** Csak akkor fut, ha a felhasználó elindítja. Az AI tévedhet; ezt a felület ki is írja.

## Mire nem jó?

- Nem ment adatot. Ha valami fontos, előbb mentsd le máshová.
- A törlés nem akkreditált adattörlési tanúsítás. Ha az SSD gyári törlése nem indítható (laptopokon gyakori, „frozen” állapot), a gép csak felülírást és TRIM-et kap.
- Secure Boot bekapcsolt állapotában az antiX nem indul; a Ventoy indításához is ki kell kapcsolni egyes gépeken.
- 256 MB-nál kevesebb memóriájú gépekre nem telepít.

## Hogyan készül a pendrive?

Három lépés, részletes, képernyőről képernyőre leírással: **[KEZIKONYV.html](pendrive/KEZIKONYV.html)** (a pendrive-ra is felkerül).

1. **Ventoy** a [hivatalos oldalról](https://www.ventoy.net/en/download.html) egy legalább 32 GB-os pendrive-ra (Ventoy2Disk → Install).
2. A **`gepmento-pendrive.zip`** ([legfrissebb kiadás](https://github.com/Csab-AI/gepmento/releases/latest)) kicsomagolása a pendrive **gyökerébe**.
3. Dupla kattintás a pendrive-on a **`LETOLTES.cmd`**-re: letölti a Linux Mint 22.3 (Xfce/MATE/Cinnamon) és az antiX 26.1 rendszerképet, valamint a két helyi AI-modellt a hivatalos forrásokból, megszakítás után folytatja, és mindent SHA-256-tal ellenőriz. A munkát a `letoltes.ps1` végzi – szöveges fájl, bárki elolvashatja; a letöltési lista a `letoltesek.json`.

Haladóknak: a kiadásban van egy egylépéses Windows-program is (`GepmentoPendrive.exe`), amely a fentieket egyben elvégzi. Aláíratlan, ezért a víruskeresők gyanúsnak jelölhetik; a fenti háromlépéses út ezt nem igényli.

Az offline csomagok listáját (`tools/offline_csomagok.lista`, SHA-256-tal) a `tools/offline_lista.py` állítja elő a három Mint ISO csomaglistájából; érdemes újrafuttatni új Mint-kiadásnál, mert a Firefox/Thunderbird verziója és a csomagforrások változnak. A kodekek és a böngészők (kb. 210 MB) csak a pendrive `Nyelv/mint22/` mappájában vannak, az indítócsomagba (ami a gép memóriájába töltődik) nem kerülnek.

## Fordítás

```sh
bash tools/fetch_deps.sh      # külső függőségek a hivatalos forrásokból, ellenőrzőösszeggel
bash tools/build_release.sh   # FELMERES.exe + a két Ventoy-csomag + SHA256SUMS → build/release/
bash tests/check.sh           # szintaxis, csomagjogok, a segéd válaszpárosítása
```

Szükséges: `gcc-mingw-w64-i686`, `python3`, `nodejs`, `curl`. A kiadásokat a GitHub Actions fordítja (`.github/workflows/build.yml`), a kész fájlok a forrásból ellenőrizhetően készülnek.

## Adatvédelem

Lásd: [PRIVACY.md](PRIVACY.md). Röviden: a program semmilyen adatot nem küld sehová.

## Letöltés

A kész fájlok a [Releases](https://github.com/Csab-AI/gepmento/releases) oldalon vannak (`gepmento-pendrive.zip`, `FELMERES.exe`, `SHA256SUMS.txt`, haladóknak `GepmentoPendrive.exe`). Minden kiadást a GitHub Actions fordít ebből a tárolóból.

## Code signing policy / Kódaláírási szabályzat

Free code signing provided by [SignPath.io](https://about.signpath.io/), certificate by [SignPath Foundation](https://signpath.org/) – a SignPath Foundation nyílt forrású programjába való felvétel után. Addig a kiadások aláíratlanok.

- Szerepkörök: szerző, átnéző és jóváhagyó – Darabos Csaba ([@Csab-AI](https://github.com/Csab-AI))
- Adatvédelem: [PRIVACY.md](PRIVACY.md)
- A teljes szabályzat: [CODE_SIGNING_POLICY.md](CODE_SIGNING_POLICY.md)

## Licenc

GPL-3.0 – lásd [LICENSE](LICENSE). A felhasznált külső összetevők licencei: [THIRD_PARTY.md](THIRD_PARTY.md).

## Szerző

Darabos Csaba – [LinkedIn](https://www.linkedin.com/in/darabos-csaba)

---

## English summary

**Gépmentő** ("machine rescuer") refurbishes old laptops and desktops from a single USB stick: a Windows assessment tool (`FELMERES.exe`, runs on Windows XP SP2 and later), a Ventoy menu with Linux Mint (64-bit) and antiX (32-bit), and an installer that securely wipes the whole disk (vendor secure erase where available, full zero overwrite, sampled read-back verification), installs the system in Hungarian (offline language packs) and leaves it in OEM mode so the new owner creates their own account at first boot. The installed machine gets a local, offline help assistant with curated answers and an optional small local LLM. No data is sent anywhere. To build the stick: install Ventoy, unzip `gepmento-pendrive.zip` to the stick's root and run `LETOLTES.cmd`, which downloads and SHA-256-verifies the ISOs and models (see `pendrive/KEZIKONYV.html`). **The install erases everything on the selected disk.** The user interface is Hungarian. Licensed under GPL-3.0.
