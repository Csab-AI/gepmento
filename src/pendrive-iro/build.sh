#!/bin/bash
# A pendrive-író fordítása mono-val (Linuxon és a CI-ben). Használat: build.sh <manifest.json> <kimenet.exe>
set -euo pipefail
cd "$(dirname "$0")"
MAN="$1"; KI="$2"
cp "$MAN" /tmp/pendrive-manifest.json
mcs -nologo -optimize+ -target:winexe -platform:anycpu -sdk:4.5 -out:"$KI" -win32manifest:app.manifest \
  -resource:/tmp/pendrive-manifest.json,pendrive-manifest.json \
  -r:System.Windows.Forms.dll -r:System.Drawing.dll -r:System.Management.dll -r:System.IO.Compression.dll \
  -r:System.IO.Compression.FileSystem.dll -r:System.Runtime.Serialization.dll -r:System.Core.dll \
  Manifest.cs Letolto.cs Particio.cs Lemezek.cs VentoyTelepito.cs Folyamat.cs Ablak.cs Program.cs
echo "Kész: $KI"
