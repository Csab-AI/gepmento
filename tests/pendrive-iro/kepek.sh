#!/bin/bash
# Tesztlemezképek a VTOYEFI-ellenőrzéshez (mtools, mkfs.fat, sfdisk kell).
set -euo pipefail
D="$1"; mkdir -p "$D"; cd "$D"
fat() { # kép offset(szektor) címke [mappák...]
  local kep="$1" off="$2" cimke="$3"; shift 3
  dd if=/dev/zero of=part.tmp bs=1M count=32 status=none
  mkfs.fat -F 16 -n "$cimke" part.tmp >/dev/null
  for m in "$@"; do mmd -i part.tmp "::$m"; done
  dd if=part.tmp of="$kep" bs=512 seek="$off" conv=notrunc status=none
  rm part.tmp
}
uj() { truncate -s 0 "$1"; truncate -s 40M "$1"; }
# MBR, 1. partíció adat, 2. partíció 32 MB VTOYEFI, EFI + grub
uj jo_mbr.img; printf 'label: dos\n2048,4096,7\n8192,65536,ef\n' | sfdisk -q jo_mbr.img; fat jo_mbr.img 8192 VTOYEFI EFI grub tool
# GPT változat
uj jo_gpt.img; printf 'label: gpt\n2048,4096\n8192,65536\n' | sfdisk -q jo_gpt.img; fat jo_gpt.img 8192 VTOYEFI EFI grub
# a 2. partíció létezik, de üres (ez volt a valódi hiba)
uj ures.img; printf 'label: dos\n2048,4096,7\n8192,65536,ef\n' | sfdisk -q ures.img
# grub mappa hiányzik
uj nincsgrub.img; printf 'label: dos\n2048,4096,7\n8192,65536,ef\n' | sfdisk -q nincsgrub.img; fat nincsgrub.img 8192 VTOYEFI EFI
# rossz címke
uj rosszcimke.img; printf 'label: dos\n2048,4096,7\n8192,65536,ef\n' | sfdisk -q rosszcimke.img; fat rosszcimke.img 8192 ADATOK EFI grub
# egyetlen partíció (nem Ventoy)
uj egypart.img; printf 'label: dos\n2048,,7\n' | sfdisk -q egypart.img
ls -la
