#!/bin/sh
# FELMERES.exe fordítása Linuxon (Ubuntu: apt install gcc-mingw-w64-i686)
# Windows XP SP2-től fut: subsystem 5.01, CRT nélkül, csak rendszer-DLL-ek.
set -e
cd "$(dirname "$0")"
i686-w64-mingw32-windres app.rc -O coff -o app.res.o
i686-w64-mingw32-gcc -Os -municode -Wall -Wno-cast-function-type -finput-charset=UTF-8 \
  -fno-asynchronous-unwind-tables -fno-stack-protector -nostdlib -e _start@0 -mwindows \
  felmeres.c app.res.o -o FELMERES.exe \
  -lkernel32 -luser32 -lgdi32 -lcomctl32 -lshell32 -ladvapi32 -lgcc \
  -Wl,--major-subsystem-version,5,--minor-subsystem-version,1,--major-os-version,5,--minor-os-version,1,--dynamicbase,--nxcompat,-s
rm -f app.res.o
echo "Kész: FELMERES.exe"
