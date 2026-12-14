# Microsoft Store – beküldési anyag

Minden mező a Partner Center beküldési lépései szerint, bemásolható formában.

## 1. Csomag (Packages)

- Fájl: `Gepmento.msix` a GitHub-kiadásból (a build készíti, aláíratlan – a Store írja alá).
- Az első beküldés előtt a `src/pendrive-iro/msix/identity.json`-ba be kell írni a Partner Center
  **Product identity** oldaláról: `Package/Identity/Name`, `Package/Identity/Publisher`, `Package/Properties/PublisherDisplayName`.
- Eszközcsalád: csak **Windows 10/11 Desktop**.

## 2. Tulajdonságok (Properties)

- Kategória: **Utilities + tools** (Segédprogramok és eszközök).
- Adatvédelmi nyilatkozat URL: `https://github.com/Csab-AI/gepmento/blob/main/PRIVACY.md`
- Webhely: `https://github.com/Csab-AI/gepmento`
- Támogatás: `https://github.com/Csab-AI/gepmento/issues`
- Rendszerkövetelmény: internetkapcsolat, USB-port, legalább 32 GB-os pendrive.

## 3. Korhatár-besorolás (Age ratings)

IARC-kérdőív: segédprogram, nincs felhasználók közti kommunikáció, nincs vásárlás, nincs erőszak → várhatóan **3+ / PEGI 3**.

## 4. Áruházi adatlap – magyar (hu-HU)

**Termék neve:** Gépmentő – pendrive-író

**Rövid leírás:**
Régi számítógépekből újra használható gép: elkészíti a Gépmentő pendrive-ot, amellyel Linux telepíthető a régi gépekre.

**Leírás:**
```
A Gépmentő segít a régi, lassú vagy már nem támogatott számítógépeket újra használhatóvá tenni. Ez a program elkészíti a Gépmentő pendrive-ot: egyetlen gombnyomással.

Mit csinál?
• A kiválasztott pendrive-ot indíthatóvá teszi (Ventoy).
• Rámásolja a Gépmentő menüjét és telepítőjét.
• A hivatalos forrásokból letölti a Linux Mint (Xfce, MATE, Cinnamon) és az antiX rendszerképet, valamint két kis, helyben futó AI-segédmodellt.
• Minden fájlt ellenőrzőösszeggel ellenőriz, és a végén visszaolvassa a pendrive-ot.
• Ha a letöltés megszakad, onnan folytatja, ahol abbahagyta.

A kész pendrive-ról a régi gép elindul, és a menü végigvezet a telepítésen: magyar nyelvű rendszer, biztonságos adattörlés, és a gép első indításakor az új tulajdonos hozza létre a saját fiókját.

Fontos:
• A pendrive teljes tartalma törlődik (meglévő Gépmentő pendrive esetén frissítés is választható, ilyenkor az adatok megmaradnak).
• Legalább 32 GB-os pendrive kell.
• A program rendszergazdai jogot kér, mert a pendrive indítórészét írja.
• A program semmilyen személyes adatot nem gyűjt és nem küld el.

Szabad szoftver (GPL-3.0): github.com/Csab-AI/gepmento
```

**Funkciók (Product features, soronként):**
```
Indítható pendrive egy gombnyomással
Linux Mint és antiX a hivatalos forrásokból
Minden fájl ellenőrzőösszeggel ellenőrizve
Megszakadt letöltés folytatása
Meglévő pendrive frissítése adatvesztés nélkül
Nincs adatgyűjtés, nyílt forráskód
```

**Kulcsszavak:** `pendrive, USB, Linux, régi számítógép, felújítás, Ventoy, Linux Mint, telepítő`

**Szerzői jogi sor:** `© 2026 Darabos Csaba – GPL-3.0`

**Képernyőképek:** legalább 1 (1366×768 vagy nagyobb, PNG). Javaslat: a főablak a pendrive kiválasztásával; a program futás közben (haladásjelző); a kész állapot.
Készítés: a programablak legyen aktív, **Alt + PrintScreen**, majd Paint → Beillesztés → Mentés PNG-ként.

## 5. Megjegyzések a jóváhagyóknak (Notes for certification)

```
Gépmentő is a free, open-source (GPL-3.0) tool that prepares a bootable USB drive used to refurbish old PCs with Linux.
Source code: https://github.com/Csab-AI/gepmento

Restricted capabilities:
- runFullTrust: classic .NET Framework 4.8 WinForms desktop application.
- allowElevation: the app must write the boot sectors and partition table of the USB drive the user selects (via the bundled, unmodified Ventoy 1.1.19 tool, GPL-3.0). This requires administrator rights. The app only lists removable USB disks (BusType USB, not boot/system disks) and asks for explicit confirmation (the user must type "TORLES") before erasing a drive.

The Ventoy tool and the Gépmentő files are bundled inside the package; the app does not download or run any executable code. At runtime it only downloads Linux ISO images and AI model files (data, not executed on Windows) from their official mirrors over HTTPS and verifies each with a pinned SHA-256 hash.

No personal data is collected or transmitted (privacy policy: https://github.com/Csab-AI/gepmento/blob/main/PRIVACY.md).

How to test: insert an empty USB drive (32 GB or larger is recommended; 16 GB works if only one system is selected), start the app, select the drive, keep the defaults and press "Pendrive elkészítése". The UI is Hungarian.
```

## 6. Árazás és elérhetőség

- Ár: **Ingyenes**.
- Piacok: mind (a felület magyar nyelvű; elsősorban Magyarország).
- Láthatóság: nyilvános.
