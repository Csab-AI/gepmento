#!/bin/bash
# Második rajt – a két Ventoy injektáló csomag építése ÉS ellenőrzése.
# Csak ezzel a szkripttel szabad csomagot készíteni: a kész tar-t kicsomagolva ellenőrzi
# (végrehajtási jogok, szintaxis, kötelező fájlok), hiba esetén nem ad ki semmit.
# Használat: csomagol.sh <kimeneti ventoy mappa> <nyelvi csomagok mappája (mint22)>
set -euo pipefail
ITT="$(cd "$(dirname "$0")" && pwd)"
KI="${1:?kimeneti mappa}"; NYELV="${2:?nyelvi csomagok mappája}"
M="$ITT/masodik-rajt"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
hiba() { echo "HIBA: $*" >&2; exit 1; }

bash -n "$M/rajt-telepit.sh" || hiba "rajt-telepit.sh szintaxis"
python3 -m py_compile "$M/rajt_gui.py" "$M/oem_elso_indulas.py" || hiba "python szintaxis"
sh -n "$M/oem_inditas.sh" && sh -n "$ITT/scripts/casper-bottom/99masodikrajt" && sh -n "$ITT/scripts/antix-live-custom/9.sh" \
  || hiba "sh szintaxis"
ls "$NYELV"/language-pack-hu-base_*.deb "$NYELV"/nvme-cli_*.deb >/dev/null || hiba "hiányos nyelvi mappa: $NYELV"

# --- Mint
mkdir -p "$T/m/masodik-rajt/nyelv/mint22" "$T/m/scripts/casper-bottom"
install -m 755 "$M/rajt-telepit.sh" "$M/rajt_gui.py" "$T/m/masodik-rajt/"
install -m 644 "$M/masodik-rajt.desktop" "$M/VERZIO" "$T/m/masodik-rajt/"
install -m 644 "$NYELV"/*.deb "$T/m/masodik-rajt/nyelv/mint22/"
install -m 755 "$ITT/scripts/casper-bottom/99masodikrajt" "$T/m/scripts/casper-bottom/"
install -m 644 "$ITT/scripts/casper-bottom/ORDER" "$T/m/scripts/casper-bottom/"
# --- antiX
mkdir -p "$T/a/masodik-rajt" "$T/a/live/custom/antiX"
install -m 755 "$M/rajt-telepit.sh" "$M/rajt_gui.py" "$M/oem_elso_indulas.py" "$M/oem_inditas.sh" "$T/a/masodik-rajt/"
install -m 644 "$M/masodik-rajt.desktop" "$M/VERZIO" "$T/a/masodik-rajt/"
install -m 755 "$ITT/scripts/antix-live-custom/9.sh" "$T/a/live/custom/antiX/"
# --- Segéd (mindkét csomagba)
SG="$ITT/../seged"
# az AI-motor fájljai (engine.js, core.wasm, compat.wasm) a tools/fetch_deps.sh kimenetéből
MOTOR="${MOTOR_DIR:-$ITT/../../build/deps/seged}"
[ -f "$MOTOR/core.wasm" ] || hiba "hiányzik az AI-motor ($MOTOR); futtasd: tools/fetch_deps.sh"
for c in m a; do
  mkdir -p "$T/$c/masodik-rajt/seged"
  install -m 755 "$SG/seged.py" "$T/$c/masodik-rajt/seged/"
  install -m 644 "$SG"/{app.html,app.js,valaszok.js} "$T/$c/masodik-rajt/seged/"
  install -m 644 "$ITT/../../THIRD_PARTY.md" "$T/$c/masodik-rajt/seged/THIRD_PARTY.md"
  install -m 644 "$ITT/../../LICENSE" "$T/$c/masodik-rajt/LICENSE"
done
# az AI-motor csak a Mint csomagba kell (antiX-re nem kerül modell; a gyenge gépek memóriáját ne foglalja)
install -m 644 "$MOTOR"/{engine.js,core.wasm,compat.wasm} "$T/m/masodik-rajt/seged/"
python3 -m py_compile "$SG/seged.py" || hiba "seged.py szintaxis"
if command -v node >/dev/null; then node --check "$SG/app.js" && node --check "$SG/valaszok.js" || hiba "segéd JS szintaxis"; fi
find "$T/m" "$T/a" -type d -exec chmod 755 {} +

mkdir -p "$KI"
tar --owner=0 --group=0 --numeric-owner -C "$T/m" -czf "$T/mint.tgz" masodik-rajt scripts
tar --owner=0 --group=0 --numeric-owner -C "$T/a" -czf "$T/antix.tgz" masodik-rajt live

# --- ellenőrzés a KÉSZ csomagon (úgy, ahogy a Ventoy kicsomagolja)
ellenoriz() { # $1 tgz, többi: kötelezően futtatható fájlok
  local tgz="$1" d; shift; d="$(mktemp -d -p "$T")"
  tar -xzf "$tgz" -C "$d"
  for f in "$@"; do
    [ -f "$d/$f" ] || hiba "$(basename "$tgz"): hiányzik $f"
    [ -x "$d/$f" ] || hiba "$(basename "$tgz"): nem futtatható $f"
  done
  [ -z "$(find "$d" -mindepth 1 ! -perm -o+r)" ] || hiba "$(basename "$tgz"): nem olvasható fájl van benne"
}
ellenoriz "$T/mint.tgz" scripts/casper-bottom/99masodikrajt masodik-rajt/rajt-telepit.sh masodik-rajt/rajt_gui.py masodik-rajt/seged/seged.py
tar -tzf "$T/mint.tgz" > "$T/lista"; grep -q '^masodik-rajt/nyelv/mint22/language-pack-hu-base_' "$T/lista" || hiba "mint: nincsenek benne a nyelvi csomagok"
# a kodekek és a böngészők (több száz MB) csak a pendrive adatpartícióján lehetnek, az indítócsomagba nem kerülhetnek:
# az a gép memóriájába töltődik, a régi gépeken pedig kevés van
grep -qE '/(kodek|bongeszo|vissza)/' "$T/lista" && hiba "mint: a kodek/bongeszo csomagok nem kerülhetnek az indítócsomagba"
[ "$(stat -c %s "$T/mint.tgz")" -lt 50000000 ] || hiba "mint: az indítócsomag túl nagy (a régi gépek memóriája kevés)"
ellenoriz "$T/antix.tgz" live/custom/antiX/9.sh masodik-rajt/rajt-telepit.sh masodik-rajt/rajt_gui.py \
  masodik-rajt/oem_elso_indulas.py masodik-rajt/oem_inditas.sh masodik-rajt/seged/seged.py

cp "$T/mint.tgz" "$KI/masodik_rajt_inject.tar.gz"
cp "$T/antix.tgz" "$KI/masodik_rajt_antix_inject.tar.gz"
echo "Rendben: $(du -h "$KI/masodik_rajt_inject.tar.gz" | cut -f1) + $(du -h "$KI/masodik_rajt_antix_inject.tar.gz" | cut -f1)"
