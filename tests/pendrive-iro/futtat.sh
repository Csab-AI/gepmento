#!/bin/bash
# A pendrive-író tesztjei mono alatt: lemezképek, helyi tesztszerver, majd a tesztprogram.
set -euo pipefail
GY="$(cd "$(dirname "$0")/../.." && pwd)"
W="${1:-$(mktemp -d)}"; PORT="${2:-8765}"
mkdir -p "$W/srv"
bash "$GY/tests/pendrive-iro/kepek.sh" "$W" >/dev/null
python3 "$GY/tests/pendrive-iro/szerver.py" "$W/srv" "$PORT" & SRV=$!
trap 'kill $SRV 2>/dev/null || true' EXIT
sleep 1
cd "$GY/src/pendrive-iro"
mcs -nologo -nowarn:162,168,219 -out:"$W/Teszt.exe" -r:System.IO.Compression.dll -r:System.IO.Compression.FileSystem.dll \
  -r:System.Runtime.Serialization.dll -r:System.Core.dll -r:System.Management.dll \
  Manifest.cs Letolto.cs Particio.cs VentoyTelepito.cs Folyamat.cs Lemezek.cs "$GY/tests/pendrive-iro/Teszt.cs"
LANG=C.UTF-8 mono "$W/Teszt.exe" "$W" "$PORT" "$GY/src/pendrive-iro/pendrive-manifest.template.json"
