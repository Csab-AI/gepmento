#!/bin/bash
# Gépmentő – külső függőségek letöltése a hivatalos forrásokból, rögzített ellenőrzőösszeggel.
# Semmi nem kerül a tárolóba: a fordításkor töltjük le, és ha bármelyik hash eltér, leáll.
# Kimenet: build/deps/nyelv/mint22/*.deb (+ kodek/, bongeszo/, vissza/ almappa)  és  build/deps/seged/{engine.js,core.wasm,compat.wasm}
set -euo pipefail
GYOKER="$(cd "$(dirname "$0")/.." && pwd)"
KI="$GYOKER/build/deps"
mkdir -p "$KI/nyelv/mint22" "$KI/seged" "$KI/tmp"
hiba() { echo "HIBA: $*" >&2; exit 1; }
letolt() { # url cél sha256
  curl -fsSL --retry 3 -o "$2" "$1" || hiba "letöltés: $1"
  echo "$3  $2" | sha256sum -c --quiet - || hiba "eltérő ellenőrzőösszeg: $1"
}

# Linux Mint 22 (Ubuntu 24.04 noble) magyar nyelvi csomagok és nvme-cli – archive.ubuntu.com
UB=http://archive.ubuntu.com/ubuntu
while read -r sha ut; do
  [ -n "$sha" ] && letolt "$UB/$ut" "$KI/nyelv/mint22/$(basename "$ut")" "$sha"
done <<'EOF'
51e1ff0bc7f91eb13b5d46158ab0dade9759bf16cdb1f0127e773e35803ca032 pool/main/libr/libreoffice-dictionaries/hunspell-hu_24.2.1-1_all.deb
e058d0de352206141e4b23647710dd5bdb75f6cd06b389fb6dcac08b75120339 pool/main/libr/libreoffice-dictionaries/hyphen-hu_24.2.1-1_all.deb
b78a339c45325acb1626e24671b871d0e9f35b1904ad44769be43967afb284c0 pool/main/l/language-pack-gnome-hu-base/language-pack-gnome-hu-base_24.04+20260905_all.deb
9cd326a25c7568172bf48167508d94101ca74550327f5f72ea7bca31471264eb pool/main/l/language-pack-gnome-hu/language-pack-gnome-hu_24.04+20260905_all.deb
78b05fed47fae6b42c45a1aba26999391a1c0b0e14ee98cfc4f2d1b19b708611 pool/main/l/language-pack-hu-base/language-pack-hu-base_24.04+20260905_all.deb
7809b201dabaaef66ea25c76a3a01831cba5875dda65d6feae4189f7a1351b63 pool/main/l/language-pack-hu/language-pack-hu_24.04+20260905_all.deb
8b0d7063e7a38ad75fe3527b2c0ddda906b5b8b46c2d41f54fb9c0d19bf91fe0 pool/main/libr/libreoffice/libreoffice-l10n-hu_24.2.7-0ubuntu0.24.04.7_all.deb
2e2bf58e08848870834e31f7c38927bf8a862d875773faa8b4baa1768c09720b pool/main/n/nvme-cli/nvme-cli_2.8-1ubuntu0.1_amd64.deb
EOF

# Offline telepítendő csomagok: multimédia-kodekek (kodek/), a Firefox/Thunderbird magyar nyelvi csomagja
# a hozzájuk illő Firefox/Thunderbird verzióval (bongeszo/), és a lecserélt csomag régi verziója (vissza/). A lista: tools/offline_csomagok.lista
# (a tools/offline_lista.py állítja elő a Mint ISO-k csomaglistáiból). Ezek NEM kerülnek az indítócsomagba
# (a gép memóriájában nem foglalnak helyet), csak a pendrive Nyelv/mint22/<csoport>/ mappájába.
rm -f "$KI/nyelv/mint22/kodek/ELTAVOLIT"; mkdir -p "$KI/nyelv/mint22/kodek"
while read -r sha csop url; do
  case "$sha" in ''|'#'*) continue ;; esac
  # "-  eltavolit  <csomag>": amit a telepítés előtt el kell távolítani (a "vissza/" mappa régi verziója hibánál visszatehető)
  if [ "$sha" = "-" ]; then echo "$url" >> "$KI/nyelv/mint22/kodek/ELTAVOLIT"; continue; fi
  mkdir -p "$KI/nyelv/mint22/$csop"
  letolt "$url" "$KI/nyelv/mint22/$csop/$(basename "$url")" "$sha"
done < "$GYOKER/tools/offline_csomagok.lista"

# Helyi AI-motor: @wllama/wllama 4.0.0 (MIT, llama.cpp alapú) – registry.npmjs.org
curl -fsSL --retry 3 -o "$KI/tmp/wllama.tgz" https://registry.npmjs.org/@wllama/wllama/-/wllama-4.0.0.tgz || hiba "wllama"
curl -fsSL --retry 3 -o "$KI/tmp/compat.tgz" https://registry.npmjs.org/@wllama/wllama-compat/-/wllama-compat-4.0.0.tgz || hiba "wllama-compat"
tar -xzf "$KI/tmp/wllama.tgz" -C "$KI/tmp" package/esm/index.js package/esm/wasm/wllama.wasm package/LICENSE 2>/dev/null \
  || tar -xzf "$KI/tmp/wllama.tgz" -C "$KI/tmp" package/esm/index.js package/esm/wasm/wllama.wasm
cp "$KI/tmp/package/esm/index.js" "$KI/seged/engine.js"
cp "$KI/tmp/package/esm/wasm/wllama.wasm" "$KI/seged/core.wasm"
mkdir -p "$KI/tmp/c"; tar -xzf "$KI/tmp/compat.tgz" -C "$KI/tmp/c" package/wasm/wllama.wasm
cp "$KI/tmp/c/package/wasm/wllama.wasm" "$KI/seged/compat.wasm"
( cd "$KI/seged" && sha256sum -c --quiet - ) <<'EOF' || hiba "a wllama fájlok ellenőrzőösszege eltér"
062c3fbaa266dea3ee991c699c176c21cf22e7199b0cac6481182b8708fc703b  engine.js
b012436a101ede8c877f2d26644c3181429d4fb8da4fd90c356110d86bfd74a6  core.wasm
6c5445f579a152c19ccad65aacebb57084d1db2f1b87ad473fa3acc0051ac72f  compat.wasm
EOF
rm -rf "$KI/tmp"
echo "Függőségek rendben: $KI"
