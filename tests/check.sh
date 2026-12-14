#!/bin/bash
# Gépmentő – gyors ellenőrzések (CI-ben és helyben is futtatható)
set -euo pipefail
GY="$(cd "$(dirname "$0")/.." && pwd)"
cd "$GY"
echo "1) szintaxis"
bash -n src/telepito/masodik-rajt/rajt-telepit.sh src/telepito/csomagol.sh tools/*.sh
for f in src/telepito/masodik-rajt/oem_inditas.sh src/telepito/scripts/casper-bottom/99masodikrajt src/telepito/scripts/antix-live-custom/9.sh; do sh -n "$f"; done
python3 -m py_compile src/telepito/masodik-rajt/rajt_gui.py src/telepito/masodik-rajt/oem_elso_indulas.py src/seged/seged.py
node --check src/seged/app.js; node --check src/seged/valaszok.js
python3 -c "import json;json.load(open('pendrive/ventoy/ventoy.json'))"

echo "2) a motor nem tartalmazhat ERR-csapdát kiváltó, védetlen leválasztást (umount/dmsetup remove || true nélkül)"
! grep -nE '^\s*(umount|dmsetup remove)[^|]*$' src/telepito/masodik-rajt/rajt-telepit.sh | grep -v 'if ' || { echo "védetlen umount/dmsetup"; exit 1; }

echo "3) a segéd válaszpárosítása"
node --input-type=module -e "
import {VALASZOK} from '$GY/src/seged/valaszok.js';
const src=(await import('fs')).readFileSync('$GY/src/seged/app.js','utf8');
const tiszta=s=>s.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g,'').replace(/\s+/g,' ');
const legjobb=eval('('+src.slice(src.indexOf('function legjobb'),src.indexOf('function buborek')).trim()+')');
const VARAS={'wifi':'Hogyan csatlakozom a wifihez?','nem szól a laptop':'Nincs hang. Mit nézzek meg?','hogyan telepítek programot':'Hogyan telepítek új programot?',
 'képernyőkép':'Hogyan készítek képernyőképet?','word fájlt kaptam emailben':'Hogyan nyitok meg Word- vagy Excel-fájlt?','elfelejtettem a jelszavam':'Elfelejtettem a jelszavamat.',
 'kell vírusirtó?':'Kell vírusirtó?','lassú a gép':'Lassú a gép. Mit tehetek?','frissítés':'Kell frissíteni a gépet? Hogyan?'};
let hiba=0;for(const [k,v] of Object.entries(VARAS)){const [i,p]=legjobb(k);const q=i>=0&&p>=2?VALASZOK[i].q:'-';if(q!==v){console.log('ROSSZ:',k,'->',q);hiba++}}
for(const k of ['mi a fővárosa Ausztráliának','programozni szeretnék']){const [i,p]=legjobb(k);if(p>=2){console.log('HAMIS TALÁLAT:',k,'->',VALASZOK[i].q);hiba++}}
if(hiba)process.exit(1);console.log('  rendben:',Object.keys(VARAS).length+2,'eset');"

if [ -f build/deps/seged/core.wasm ]; then
  echo "4) csomagolás és jogok (a kész csomagon)"
  bash src/telepito/csomagol.sh build/test-ventoy build/deps/nyelv/mint22
fi
if command -v mcs >/dev/null && command -v mono >/dev/null; then
  echo "5) pendrive-író tesztek"
  bash tests/pendrive-iro/futtat.sh "$(mktemp -d)" 8765 | tail -3
fi
# PowerShell 5.1 a BOM nélküli UTF-8 szkriptet rossz kódlappal olvassa: minden .ps1 BOM-mal kezdődjön
for f in $(git ls-files '*.ps1' 2>/dev/null || find . -name '*.ps1'); do
  [ "$(head -c3 "$f" | od -An -tx1 | tr -d ' ')" = "efbbbf" ] || { echo "HIBA: hiányzik a BOM: $f"; exit 1; }
done
if command -v pwsh >/dev/null; then
  echo "6) letöltő (LETOLTES.cmd) tesztjei"
  W6="$(mktemp -d)"; mkdir -p "$W6/srv"
  python3 tests/pendrive-iro/szerver.py "$W6/srv" 8771 & S6=$!; sleep 1
  pwsh -NoProfile -File tests/letoltes/teszt.ps1 "$W6" 8771 | tail -1; R6=${PIPESTATUS[0]}; kill $S6 2>/dev/null || true
  [ "$R6" = 0 ] || { echo "HIBA: letöltő-tesztek"; exit 1; }
fi
echo "Minden ellenőrzés rendben."
