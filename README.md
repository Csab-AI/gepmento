# Gépmentő – Második rajt

**Régi laptopok és asztali gépek felújítása egyetlen pendrive-ról:** felmérés, a teljes lemez biztonságos törlése, majd automatikus Linux-telepítés magyar nyelvvel. A gép az új tulajdonosnál úgy indul, mint egy új gép: ő adja meg a nevét és a jelszavát.

*English summary below.*

> ⚠️ **A telepítés a kiválasztott lemezen MINDENT végleg töröl** – a Windowst, a fájlokat, a helyreállító partíciókat is. Adatmentés nincs. A program ezt kétszer megerősítteti: lemezválasztás után a `TORLES` szót kell beírni.

## Mit csinál?

1. **Felmérés Windowsban** – a `FELMERES.exe` (Windows XP SP2-től fut, telepítés nélkül) megnézi a processzort, a memóriát és az indítási módot, és megmondja, melyik rendszer illik a géphez.
2. **Indítás a pendrive-ról** – a pendrive [Ventoy](https://www.ventoy.net/) menüjéből választható: Linux Mint Xfce, MATE, Cinnamon (64 bites gépekre) vagy antiX (32 bites és nagyon régi gépekre). A rendszer előbb kipróbálható, a gépen ilyenkor semmi nem változik.
3. **Telepítés** – a „Második rajt” ablak a pendrive-ról indított rendszerben magától megnyílik. Telepítéskor:
   - SSD-n előbb a gyártó saját biztonságos törlését próbálja (NVMe format/sanitize, ATA Secure Erase), ha nem érhető el: TRIM;
   - a teljes lemezt nullákkal felülírja, és 64 véletlen mintával, valamint az elejét és a végét visszaolvasva ellenőrzi;
   - telepíti a rendszert magyar nyelvvel, magyar billentyűzettel, budapesti időzónával – a magyar nyelvi csomagokat internet nélkül, a pendrive-ról;
   - OEM-módba állítja: az első indításkor az új tulajdonos adja meg a nevét és a jelszavát.
4. **Segéd a célgépen** – a menüben a „Segéd – kérdezz a gépről” pont 26 előre megírt, ellenőrzött választ ad a mindennapi kérdésekre (wifi, nyomtatás, programok, fájlok, frissítés…), szabad kérdésekre pedig egy kis helyi AI-modell felel. **Internet nem kell hozzá, semmi nem megy ki a gépről.** Csak akkor fut, ha a felhasználó elindítja. Az AI tévedhet; ezt a felület ki is írja.

## Mire nem jó?

- Nem ment adatot. Ha valami fontos, előbb mentsd le máshová.
- A törlés nem akkreditált adattörlési tanúsítás. Ha az SSD gyári törlése nem indítható (laptopokon gyakori, „frozen” állapot), a gép csak felülírást és TRIM-et kap.
- Secure Boot bekapcsolt állapotában az antiX nem indul; a Ventoy indításához is ki kell kapcsolni egyes gépeken.
- 256 MB-nál kevesebb memóriájú gépekre nem telepít.

## Hogyan készül a pendrive?

Jelenleg kézzel (a pendrive-készítő program fejlesztés alatt):

1. Telepítsd a [Ventoy](https://www.ventoy.net/)-t egy legalább 32 GB-os pendrive-ra.
2. Másold rá a [kiadás](../../releases) tartalmát (`pendrive/` mappa, `ventoy/` mappa a két csomaggal, `FELMERES.exe`).
3. Töltsd le a hivatalos oldalukról, és másold a pendrive gyökerébe: Linux Mint 22.3 (Xfce/MATE/Cinnamon) ISO, antiX 26.1 386-full ISO. Az ellenőrzőösszegeket a `SHA256SUMS.txt` tartalmazza.
4. A helyi AI-hoz: a Qwen3 modellfájlokat (`Qwen3-0.6B-Q8_0.gguf`, `Qwen3-1.7B-Q4_K_M.gguf`) tedd a pendrive `AI` mappájába. Nélkülük a segéd a kész válaszokkal működik.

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

A kész fájlok a [Releases](https://github.com/Csab-AI/gepmento/releases) oldalon vannak (`FELMERES.exe`, `gepmento-pendrive.zip`, `SHA256SUMS.txt`). Minden kiadást a GitHub Actions fordít ebből a tárolóból.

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

**Gépmentő** ("machine rescuer") refurbishes old laptops and desktops from a single USB stick: a Windows assessment tool (`FELMERES.exe`, runs on Windows XP SP2 and later), a Ventoy menu with Linux Mint (64-bit) and antiX (32-bit), and an installer that securely wipes the whole disk (vendor secure erase where available, full zero overwrite, sampled read-back verification), installs the system in Hungarian (offline language packs) and leaves it in OEM mode so the new owner creates their own account at first boot. The installed machine gets a local, offline help assistant with curated answers and an optional small local LLM. No data is sent anywhere. **The install erases everything on the selected disk.** The user interface is Hungarian. Licensed under GPL-3.0.
