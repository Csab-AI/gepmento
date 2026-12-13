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
( cd "$KI" && find . -type f ! -name SHA256SUMS.txt | sed 's#^\./##' | sort | xargs sha256sum > SHA256SUMS.txt )
cat >> "$KI/SHA256SUMS.txt" <<'EOF'
6ec6f6522c69b4411d32f61e853709cdaf94df709c264b2a4d7de9724ce57fbc  antiX-26.1_386-full.iso
EOF
( cd "$KI" && zip -qr ../gepmento-pendrive.zip . )
echo "Kész: $KI és build/gepmento-pendrive.zip"
