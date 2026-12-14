#!/bin/bash
# Gépmentő – kiadás összeállítása: FELMERES.exe, a két Ventoy-csomag, a pendrive fájljai, SHA256SUMS.
# Előtte: tools/fetch_deps.sh
set -euo pipefail
GY="$(cd "$(dirname "$0")/.." && pwd)"
KI="$GY/build/release"
rm -rf "$KI"; mkdir -p "$KI/ventoy" "$KI/Nyelv"
( cd "$GY/src/felmeres" && sh build.sh ) && mv "$GY/src/felmeres/FELMERES.exe" "$KI/FELMERES.exe"
bash "$GY/src/telepito/csomagol.sh" "$KI/ventoy" "$GY/build/deps/nyelv/mint22"
cp "$GY/pendrive/"*.html "$KI/"
cp "$GY/pendrive/ventoy/"ventoy.json "$GY/pendrive/ventoy/"ventoy_grub.cfg "$KI/ventoy/"
cp -r "$GY/build/deps/nyelv/mint22" "$KI/Nyelv/"
# a pendrive/kiegeszites a saját gépes ISO-másoláshoz kell, a kiadásba nem kerül
cp "$GY/LICENSE" "$GY/THIRD_PARTY.md" "$GY/PRIVACY.md" "$KI/"
# letöltő a pendrive-ra (LETOLTES.cmd) és a letöltési lista (a pendrive-író listájának elemei)
cp "$GY/src/letoltes/LETOLTES.cmd" "$GY/src/letoltes/letoltes.ps1" "$KI/"
python3 - "$GY/src/pendrive-iro/pendrive-manifest.template.json" "$KI/letoltesek.json" <<'PY'
import json,sys
t=open(sys.argv[1],encoding='utf-8').read().replace('@GM_SIZE@','0').replace('@GM_SHA256@','').replace('@GM_URL@','')
d=json.loads(t)
json.dump({'version':d['version'],'items':d['items']},open(sys.argv[2],'w',encoding='utf-8'),ensure_ascii=False,indent=1)
PY
( cd "$KI" && find . -type f ! -name SHA256SUMS.txt | sed 's#^\./##' | sort | xargs sha256sum > SHA256SUMS.txt )
cat >> "$KI/SHA256SUMS.txt" <<'EOF'
6ec6f6522c69b4411d32f61e853709cdaf94df709c264b2a4d7de9724ce57fbc  antiX-26.1_386-full.iso
EOF
rm -f "$GY/build/gepmento-pendrive.zip"
( cd "$KI" && zip -qrX ../gepmento-pendrive.zip . )

# Pendrive-író: letöltési lista a most készült zip ellenőrzőösszegével, majd a program fordítása
ZIP="$GY/build/gepmento-pendrive.zip"
TAG="${GITHUB_REF_NAME:-}"
case "$TAG" in v*) GMURL="https://github.com/Csab-AI/gepmento/releases/download/$TAG/gepmento-pendrive.zip" ;;
                *) GMURL="https://github.com/Csab-AI/gepmento/releases/latest/download/gepmento-pendrive.zip" ;; esac
sed -e "s/@GM_SIZE@/$(stat -c %s "$ZIP")/" -e "s/@GM_SHA256@/$(sha256sum "$ZIP" | cut -d' ' -f1)/" -e "s#@GM_URL@#$GMURL#" \
  "$GY/src/pendrive-iro/pendrive-manifest.template.json" > "$GY/build/pendrive-manifest.json"
python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$GY/build/pendrive-manifest.json"
bash "$GY/src/pendrive-iro/build.sh" "$GY/build/pendrive-manifest.json" "$GY/build/GepmentoPendrive.exe"
( cd "$GY/build" && sha256sum gepmento-pendrive.zip pendrive-manifest.json GepmentoPendrive.exe > release-SHA256SUMS.txt )
# Ventoy a Store-csomagba (hivatalos kiadás, ellenőrzőösszeggel)
VZ="$GY/build/ventoy-1.1.19-windows.zip"
[ -f "$VZ" ] || curl -sSfL -o "$VZ" https://github.com/ventoy/Ventoy/releases/download/v1.1.19/ventoy-1.1.19-windows.zip
echo "08c5b2ffabcb81da89eb24fc3607842cb58ada3ee67579f16682208aef685b00  $VZ" | sha256sum -c --quiet
echo "Kész: $KI, build/gepmento-pendrive.zip, build/GepmentoPendrive.exe"
