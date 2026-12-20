#!/bin/bash
# Második rajt – automatikus telepítő motor (Linux Mint 22.x élő rendszerből)
# Lépések: előellenőrzés → teljes felülírás → minta-visszaolvasás → particionálás
#          → formázás → rendszer másolása → beállítás (magyar, OEM) → rendszerbetöltő
# Kimenet: "@@ <lépés> <százalék> <szöveg>" sorok a grafikus felületnek, minden más naplósor.
# Használat: rajt-telepit.sh --lemez /dev/sdX --megerosites <a lemez neve>
set -Eeuo pipefail
export LC_ALL=C.UTF-8 LANG=C.UTF-8
VERZIO="1.0"
CEL=/mnt/masodik-rajt-cel
NAPLO=/tmp/masodik-rajt-telepites.log
LEMEZ="" MEGEROSITES="" FIRMWARE="" TESZT_WIPE_MB="" CSAK_BETOLTO=""
SQUASH="" POOL="" RENDSZER="" NYELV="" FWBIT=64
SSD_TORLES="nem SSD" NYELV_ALLAPOT="nincs adat"   # a javító módban (--csak-betolto) is legyen értékük (set -u)
ITT="$(dirname "$(readlink -f "$0")")"

while [ $# -gt 0 ]; do
  case "$1" in
    --lemez) LEMEZ="$2"; shift 2 ;;
    --megerosites) MEGEROSITES="$2"; shift 2 ;;
    --firmware) FIRMWARE="$2"; shift 2 ;;          # csak teszthez: bios|uefi
    --csak-betolto) CSAK_BETOLTO=1; shift ;;       # javítás: csak a rendszerbetöltő újratelepítése egy kész lemezre
    --forras) SQUASH="$2"; shift 2 ;;              # csak teszthez
    --rendszer) RENDSZER="$2"; shift 2 ;;          # csak teszthez: mint|antix (egyébként felismeri)
    --nyelv) NYELV="$2"; shift 2 ;;                # csak teszthez: a magyar csomagok mappája
    --pool) POOL="$2"; shift 2 ;;                  # csak teszthez
    --teszt-gyors-torles-mb) TESZT_WIPE_MB="$2"; shift 2 ;;  # csak fejlesztői teszthez
    *) echo "Ismeretlen kapcsoló: $1" >&2; exit 2 ;;
  esac
done

exec > >(tee -a "$NAPLO") 2>&1
jelez() { printf '@@ %s %s %s\n' "$1" "$2" "$3"; }
hiba() { trap - ERR; printf '@@ HIBA 0 %s\n' "$1"; takarit; exit 1; }
trap 'rc=$?; [ "$BASHPID" = "$$" ] || exit $rc; [ $rc -ne 0 ] && printf "@@ HIBA 0 Váratlan hiba (%s. sor, kód: %s). Részletek: %s\n" "$LINENO" "$rc" "$NAPLO"; takarit; exit $rc' ERR
takarit() {
  set +e
  for m in $(findmnt -rn -o TARGET | grep "^$CEL" | sort -r); do umount -l "$m" 2>/dev/null || true; done
  umount /mnt/rajt-ventoy 2>/dev/null || true
  if [ -e /dev/mapper/rajtvtoy ]; then dmsetup remove rajtvtoy 2>/dev/null || true; fi
  set -e
}

# a pendrive adatpartíciója (Ventoy) alatti Nyelv/<név> mappa megkeresése (csak olvasásra csatolva)
pendrive_mappa() { # $1: név (mint22); $2: ha meg van adva, csak a pendrive adatpartíciójáról (nem az indítócsomagból)
  local nev="$1" d="" m dev
  if [ -n "$NYELV" ] && [ -d "$NYELV" ]; then echo "$NYELV"; return 0; fi
  # 1. a telepítővel együtt érkezett csomagok (a Ventoy alatt a pendrive partíciója nem mindig csatolható)
  [ -z "${2:-}" ] && [ -d "$ITT/nyelv/$nev" ] && { echo "$ITT/nyelv/$nev"; return 0; }
  local gy; gy="$(pendrive_gyoker)" || return 1
  [ -d "$gy/Nyelv/$nev" ] && { echo "$gy/Nyelv/$nev"; return 0; }
  return 1
}

# a Ventoy pendrive adatpartíciójának gyökere (csak olvasásra). Ventoy alatt a partíciót a Ventoy saját
# device-mapper eszköze foglalja, ezért közvetlenül nem csatolható: ilyenkor egy második, csak olvasható
# lineáris leképezést készítünk ugyanarra a partícióra.
pendrive_gyoker() {
  local m dev sz
  for m in /mnt/rajt-ventoy /media/*/* /media/* /run/media/*/*; do
    [ -f "$m/ventoy/ventoy.json" ] && { echo "$m"; return 0; }
  done
  mkdir -p /mnt/rajt-ventoy
  for dev in $(lsblk -rpno NAME,LABEL 2>/dev/null | awk '$2=="Ventoy"{print $1}'); do
    if mount -o ro "$dev" /mnt/rajt-ventoy 2>/dev/null; then :
    elif command -v dmsetup >/dev/null && sz="$(blockdev --getsz "$dev" 2>/dev/null)" \
         && { [ -e /dev/mapper/rajtvtoy ] || dmsetup create rajtvtoy --readonly --table "0 $sz linear $dev 0" 2>/dev/null; } \
         && mount -o ro /dev/mapper/rajtvtoy /mnt/rajt-ventoy 2>/dev/null; then :
    else continue; fi
    [ -f /mnt/rajt-ventoy/ventoy/ventoy.json ] && { echo /mnt/rajt-ventoy; return 0; }
    umount /mnt/rajt-ventoy 2>/dev/null || true
  done
  return 1
}

chroot_elo() {
  for d in dev dev/pts proc sys run; do mkdir -p "$CEL/$d"; done
  mount --bind /dev "$CEL/dev"; mount --bind /dev/pts "$CEL/dev/pts"
  mount -t proc proc "$CEL/proc"; mount -t sysfs sys "$CEL/sys"
  if [ -d /sys/firmware/efi/efivars ]; then mount --bind /sys/firmware/efi/efivars "$CEL/sys/firmware/efi/efivars" 2>/dev/null || true; fi
  mount -t tmpfs tmpfs "$CEL/run"
  mkdir -p "$CEL/run/systemd/resolve"
}
ch() { chroot "$CEL" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 DEBIAN_FRONTEND=noninteractive "$@"; }

echo "=== Második rajt telepítő $VERZIO – $(date '+%Y-%m-%d %H:%M:%S') ==="
[ "$(id -u)" = 0 ] || hiba "A telepítőt rendszergazdaként kell futtatni."

# ---------------------------------------------------------------- 0. előellenőrzés
jelez 0 0 "Előellenőrzés"
[ -n "$LEMEZ" ] && [ -b "$LEMEZ" ] || hiba "Nincs ilyen lemez: $LEMEZ"
LTIPUS="$(lsblk -dn -o TYPE "$LEMEZ")"
[ "$LTIPUS" = disk ] || { [ "$LTIPUS" = loop ] && [ -n "$TESZT_WIPE_MB" ]; } || hiba "$LEMEZ nem teljes lemez."
LNEV="$(basename "$LEMEZ")"
[ "$MEGEROSITES" = "$LNEV" ] || hiba "A megerősítés nem egyezik a kiválasztott lemezzel."

# a futó rendszert hordozó lemezek (Ventoy pendrive) soha nem lehetnek célok
vedett_lemezek() {
  local src
  findmnt -rn -o SOURCE | grep '^/dev/' | sed 's/\[.*//' | sort -u | while read -r src; do
    [ -b "$src" ] || continue
    lsblk -sn -o NAME,TYPE "$src" 2>/dev/null | awk '$2=="disk"{gsub(/^[^[:alnum:]]+/,"",$1); print $1}'
  done || true
  losetup -n -O BACK-FILE 2>/dev/null | while read -r f; do
    [ -e "$f" ] || continue
    src="$(df --output=source "$f" 2>/dev/null | tail -1)"
    [ -b "$src" ] && lsblk -sn -o NAME,TYPE "$src" | awk '$2=="disk"{gsub(/^[^[:alnum:]]+/,"",$1); print $1}'
  done || true
  [ -e /dev/mapper/ventoy ] && lsblk -sn -o NAME,TYPE /dev/mapper/ventoy | awk '$2=="disk"{gsub(/^[^[:alnum:]]+/,"",$1); print $1}'
  true
}
VEDETT="$(vedett_lemezek | sort -u)"
if grep -qx "$LNEV" <<<"$VEDETT"; then
  hiba "A(z) $LNEV lemezről fut a rendszer (pendrive). Ezt nem lehet törölni."
fi

MERET=$(blockdev --getsize64 "$LEMEZ")
[ "$MERET" -ge 15000000000 ] || hiba "A lemez túl kicsi ($((MERET/1000000000)) GB). Legalább 15 GB kell."
FORGO=$(cat "/sys/block/$LNEV/queue/rotational" 2>/dev/null || echo 1)
MODELL="$(lsblk -dn -o MODEL "$LEMEZ" | sed 's/ *$//')"

# melyik élő rendszerből futunk: Linux Mint (64 bit) vagy antiX (32 bit)
if [ -z "$RENDSZER" ]; then
  if grep -qw 'boot=casper' /proc/cmdline 2>/dev/null || [ -f /cdrom/casper/filesystem.squashfs ]; then RENDSZER=mint
  elif [ -d /live/boot-dev ] || [ -d /live/linux ] || [ -f /live/config/initrd.out ]; then RENDSZER=antix
  elif [ -n "$SQUASH" ] && [ "$(basename "$SQUASH")" = linuxfs ]; then RENDSZER=antix
  else RENDSZER=mint; fi
fi
case "$RENDSZER" in mint|antix) ;; *) hiba "Ismeretlen rendszer: $RENDSZER" ;; esac
CIMKE=MINT; [ "$RENDSZER" = antix ] && CIMKE=ANTIX

if [ -z "$FIRMWARE" ]; then
  if [ -d /sys/firmware/efi ]; then
    FIRMWARE=uefi
    FWBIT="$(cat /sys/firmware/efi/fw_platform_size 2>/dev/null || echo 64)"
  else
    FIRMWARE=bios
  fi
fi
if [ "$FIRMWARE" = uefi ] && [ "$FWBIT" = 32 ] && [ "$RENDSZER" = mint ]; then
  hiba "Ez a gép 32 bites UEFI-vel indul. Indítsd az antiX 32 bites rendszert a pendrive menüjéből (az tud 32 bites UEFI-re telepíteni)."
fi
case "$FIRMWARE:$FWBIT" in uefi:32) EFI_CEL=i386-efi; EFI_FAJL=BOOTIA32.EFI ;; *) EFI_CEL=x86_64-efi; EFI_FAJL=BOOTX64.EFI ;; esac

# forrás: az élő rendszer squashfs-e
if [ -z "$SQUASH" ]; then
  if [ "$RENDSZER" = antix ]; then
    for f in /live/boot-dev/antiX/linuxfs /run/live/medium/antiX/linuxfs /live/boot-dev/antix/linuxfs; do
      [ -f "$f" ] && { SQUASH="$f"; break; }
    done
    [ -z "$SQUASH" ] && SQUASH="$(find /live -maxdepth 3 -name linuxfs -type f 2>/dev/null | head -1 || true)"
  else
    for f in /cdrom/casper/filesystem.squashfs /run/live/medium/casper/filesystem.squashfs; do
      [ -f "$f" ] && { SQUASH="$f"; break; }
    done
    if [ -z "$SQUASH" ]; then
      d="$(findmnt -rn -t squashfs -o SOURCE | head -1)"
      [ -n "$d" ] && [ -b "$d" ] && SQUASH="$d"
    fi
  fi
fi
[ -n "$SQUASH" ] || hiba "Nem találom a telepítendő rendszert (filesystem.squashfs / linuxfs)."
if [ "$RENDSZER" = mint ]; then
  [ -z "$POOL" ] && for p in /cdrom/pool /run/live/medium/pool; do [ -d "$p" ] && { POOL="$p"; break; }; done
  [ -n "$POOL" ] && [ -d "$POOL" ] || hiba "Nem találom a telepítőcsomagokat (pool)."
  deb() { find "$POOL" -name "${1}_*.deb" | sort | tail -1; }
  for p in oem-config oem-config-gtk; do [ -n "$(deb $p)" ] || hiba "Hiányzik a csomag: $p"; done
  if [ "$FIRMWARE" = uefi ]; then
    for p in grub-efi-amd64 grub-efi; do [ -n "$(deb $p)" ] || hiba "Hiányzik a csomag: $p"; done
  fi
fi
for t in unsquashfs sfdisk mkfs.ext4 mkfs.vfat dd blkdiscard partprobe; do
  command -v "$t" >/dev/null || hiba "Hiányzó eszköz: $t"
done

echo "Lemez: $LEMEZ  modell: $MODELL  méret: $MERET bájt  forgó: $FORGO  indítás: $FIRMWARE"
echo "Rendszer: $RENDSZER  forrás: $SQUASH  csomagok: ${POOL:-nincs}  UEFI-bit: $FWBIT"

# a lemez partícióit le kell választani
for part in $(lsblk -ln -o NAME "$LEMEZ" | tail -n +2); do
  swapoff "/dev/$part" 2>/dev/null || true
  umount -f "/dev/$part" 2>/dev/null || true
done
if grep -q . <<<"$(lsblk -ln -o MOUNTPOINT "$LEMEZ")"; then
  hiba "A lemez egyik része használatban van. Indítsd újra a gépet a pendrive-ról, és ne nyiss meg rajta mappát."
fi

if [ -z "$CSAK_BETOLTO" ]; then
# ---------------------------------------------------------------- 1. teljes felülírás
jelez 1 0 "A lemez teljes felülírása nullákkal"
IRANDO=$MERET
if [ -n "$TESZT_WIPE_MB" ]; then IRANDO=$((TESZT_WIPE_MB*1048576)); echo "FEJLESZTŐI TESZT: csak $TESZT_WIPE_MB MiB felülírása"; fi

# SSD: előbb a gyártó saját biztonságos törlése (a tartalék cellákat is eléri), utána úgyis jön a teljes felülírás
ssd_torles() {
  set +e
  local ok=""
  case "$LNEV" in
    nvme*)
      if command -v nvme >/dev/null; then
        local ctrl="/dev/${LNEV%n[0-9]*}"
        jelez 1 0 "SSD: hardveres törlés (NVMe)"
        if nvme format "$LEMEZ" --ses=2 --force >>"$NAPLO" 2>&1 || nvme format "$LEMEZ" --ses=1 --force >>"$NAPLO" 2>&1; then
          ok="NVMe format (secure erase)"
        elif nvme sanitize "$ctrl" --sanact=2 >>"$NAPLO" 2>&1; then
          for i in $(seq 1 600); do
            grep -qiE 'sstat.*0x[0-9a-f]*[1-9]|completed' <<<"$(nvme sanitize-log "$ctrl" 2>/dev/null)" && break
            sleep 2
          done
          ok="NVMe sanitize (block erase)"
        fi
      else echo "SSD: az nvme eszköz nincs a rendszerben, hardveres törlés kihagyva"; fi ;;
    *)
      if command -v hdparm >/dev/null; then
        local hi; hi="$(hdparm -I "$LEMEZ" 2>/dev/null)"
        if grep -qE '^[[:space:]]+supported:[[:space:]]+enhanced erase|SECURITY ERASE UNIT' <<<"$hi"; then
          if grep -qE '^[[:space:]]+not[[:space:]]+frozen' <<<"$hi" && grep -qE '^[[:space:]]+not[[:space:]]+enabled' <<<"$hi"; then
            jelez 1 0 "SSD: hardveres törlés (ATA Secure Erase)"
            local mod=--security-erase
            grep -qE '^[[:space:]]+supported:[[:space:]]+enhanced erase' <<<"$hi" && mod=--security-erase-enhanced
            if hdparm --user-master u --security-set-pass rajt "$LEMEZ" >>"$NAPLO" 2>&1; then
              if hdparm --user-master u $mod rajt "$LEMEZ" >>"$NAPLO" 2>&1; then ok="ATA Secure Erase ($mod)"
              else hdparm --user-master u --security-disable rajt "$LEMEZ" >>"$NAPLO" 2>&1; echo "SSD: az ATA Secure Erase nem sikerült, a jelszó törölve"; fi
            fi
          else echo "SSD: a lemez zárolt (frozen) állapotú, az ATA Secure Erase nem indítható; marad a TRIM és a felülírás"; fi
        else echo "SSD: az ATA Secure Erase nem támogatott"; fi
      fi ;;
  esac
  if [ -z "$ok" ]; then
    if blkdiscard -s -f "$LEMEZ" >>"$NAPLO" 2>&1; then ok="biztonságos TRIM (blkdiscard -s)"
    elif blkdiscard -f "$LEMEZ" >>"$NAPLO" 2>&1; then ok="TRIM (blkdiscard)"; fi
  fi
  set -e
  if [ -n "$ok" ]; then SSD_TORLES="$ok"; echo "SSD hardveres törlés: $ok"; else SSD_TORLES="nem volt elérhető (csak felülírás)"; echo "SSD hardveres törlés: nem volt elérhető"; fi
}
SSD_TORLES="nem SSD"; NYELV_ALLAPOT="nincs adat"
case "$LNEV" in nvme*) command -v nvme >/dev/null || { nd="$(pendrive_mappa mint22 || true)"; [ -n "$nd" ] && dpkg -i "$nd"/nvme-cli_*.deb >>"$NAPLO" 2>&1 || true; } ;; esac
if [ "$FORGO" = 0 ] && [ -z "$TESZT_WIPE_MB" ]; then ssd_torles; fi
KEZD=$(date +%s)
ERRTRAP="$(trap -p ERR)"; trap - ERR   # a csővezeték (pipefail) hibája itt ne dobja el a valódi hibaüzenetet
set +e
dd if=/dev/zero of="$LEMEZ" bs=4M iflag=count_bytes count="$IRANDO" oflag=direct status=progress 2>&1 \
  | stdbuf -oL tr '\r' '\n' | while read -r sor; do
      b="${sor%% bytes*}"
      case "$b" in ''|*[!0-9]*) [ -n "$sor" ] && echo "dd: $sor"; continue ;; esac
      pct=$(( b * 100 / IRANDO ))
      eltelt=$(( $(date +%s) - KEZD )); [ $eltelt -lt 1 ] && eltelt=1
      seb=$(( b / eltelt ))
      hatra=0; [ $seb -gt 0 ] && hatra=$(( (IRANDO - b) / seb ))
      jelez 1 "$pct" "Felülírás: $((b/1000000000)) / $((IRANDO/1000000000)) GB, $((seb/1000000)) MB/s, hátra kb. $((hatra/60)) perc"
    done
rc=${PIPESTATUS[0]}
set -e
eval "$ERRTRAP"
[ "$rc" = 0 ] || hiba "Írási hiba a lemezen (dd kód: $rc, részletek: $NAPLO). A lemez valószínűleg hibás: ne add tovább így, cseréld ki."
sync
jelez 1 100 "A felülírás kész ($(( ($(date +%s)-KEZD)/60 )) perc)"

# ---------------------------------------------------------------- 2. minta-visszaolvasás
jelez 2 0 "Ellenőrzés: visszaolvasás mintákból"
nulla() { # $1 = kezdő MiB, $2 = MiB-ok száma
  [ "$(dd if="$LEMEZ" bs=1M skip="$1" count="$2" iflag=direct 2>/dev/null | tr -d '\0' | head -c1 | wc -c)" = 0 ]
}
OSSZ_MIB=$((IRANDO/1048576))
nulla 0 64 || hiba "Az ellenőrzés nem-nulla adatot talált a lemez elején. A lemez hibás lehet."
[ $OSSZ_MIB -gt 128 ] && { nulla $((OSSZ_MIB-64)) 64 || hiba "Az ellenőrzés nem-nulla adatot talált a lemez végén."; }
for i in $(seq 1 64); do
  [ $OSSZ_MIB -gt 130 ] || break
  off=$(( 64 + ( (RANDOM*32768 + RANDOM) % (OSSZ_MIB-130) ) ))
  nulla "$off" 1 || hiba "Az ellenőrzés nem-nulla adatot talált ($off MiB-nál). A lemez hibás lehet."
  jelez 2 $((i*100/64)) "Ellenőrzés: $i / 64 minta rendben"
done
if [ "$FORGO" = 0 ]; then
  echo "SSD: a felszabadítás (TRIM) jelzése a vezérlőnek"
  blkdiscard -f "$LEMEZ" 2>/dev/null || echo "A TRIM nem támogatott, kihagyva."
fi
jelez 2 100 "Az ellenőrzés rendben"

# ---------------------------------------------------------------- 3. particionálás és formázás
jelez 3 0 "Particionálás és formázás"
case "$LNEV" in *[0-9]) PFX="${LEMEZ}p" ;; *) PFX="$LEMEZ" ;; esac
if [ "$FIRMWARE" = uefi ]; then
  printf 'label: gpt\n,512MiB,U\n,,L\n' | sfdisk -q --wipe always "$LEMEZ"
  ESP="${PFX}1"; GYOKER="${PFX}2"
elif [ "$MERET" -lt 2000000000000 ]; then
  printf 'label: dos\n,,L,*\n' | sfdisk -q --wipe always "$LEMEZ"
  ESP=""; GYOKER="${PFX}1"
else
  printf 'label: gpt\n,1MiB,21686148-6449-6E6F-744E-656564454649\n,,L\n' | sfdisk -q --wipe always "$LEMEZ"
  ESP=""; GYOKER="${PFX}2"
fi
partprobe "$LEMEZ" 2>/dev/null || blockdev --rereadpt "$LEMEZ" 2>/dev/null || true
udevadm settle 2>/dev/null || true
for i in $(seq 1 20); do [ -b "$GYOKER" ] && break; sleep 0.5; done
[ -b "$GYOKER" ] || hiba "Az új partíció nem jelent meg ($GYOKER)."
[ -n "$ESP" ] && mkfs.vfat -F 32 -n EFI "$ESP" >/dev/null
mkfs.ext4 -F -q -L "$CIMKE" "$GYOKER"
jelez 3 100 "A lemez előkészítve"

# ---------------------------------------------------------------- 4. rendszer másolása
jelez 4 0 "A rendszer másolása"
mkdir -p "$CEL"
mount "$GYOKER" "$CEL"
if [ -n "$ESP" ]; then mkdir -p "$CEL/boot/efi"; mount "$ESP" "$CEL/boot/efi"; fi
set +e
unsquashfs -f -percentage -d "$CEL" "$SQUASH" 2>>"$NAPLO" | while read -r p; do
  case "$p" in ''|*[!0-9]*) continue ;; esac
  jelez 4 "$p" "A rendszer másolása: $p%"
done
rc=${PIPESTATUS[0]}
set -e
[ "$rc" = 0 ] || hiba "A rendszer másolása nem sikerült (unsquashfs: $rc). A pendrive vagy a lemez hibás lehet."
if [ "$RENDSZER" = antix ]; then
  ls "$CEL"/boot/vmlinuz-* >/dev/null 2>&1 || hiba "A másolt rendszerből hiányzik a kernel."
else
  [ -e "$CEL/boot/vmlinuz" ] || hiba "A másolt rendszerből hiányzik a kernel."
fi
jelez 4 100 "A rendszer a lemezen"

# ---------------------------------------------------------------- 5. beállítás
jelez 5 0 "Beállítás: magyar nyelv, időzóna, OEM első indítás"
chroot_elo

U_GYOKER=$(blkid -s UUID -o value "$GYOKER")
RAM_MIB=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)
SWAP_MIB=$(( RAM_MIB < 2048 ? 2048 : (RAM_MIB > 4096 ? 4096 : RAM_MIB) ))
{
  echo "# Második rajt $VERZIO"
  echo "UUID=$U_GYOKER  /  ext4  errors=remount-ro  0  1"
  [ -n "$ESP" ] && echo "UUID=$(blkid -s UUID -o value "$ESP")  /boot/efi  vfat  umask=0077  0  1"
  echo "/swapfile  none  swap  sw  0  0"
} > "$CEL/etc/fstab"
dd if=/dev/zero of="$CEL/swapfile" bs=1M count="$SWAP_MIB" status=none
chmod 600 "$CEL/swapfile"; mkswap -q "$CEL/swapfile" >/dev/null
jelez 5 10 "Lapozófájl kész ($SWAP_MIB MiB)"

echo "masodik-rajt" > "$CEL/etc/hostname"
printf '127.0.0.1\tlocalhost\n127.0.1.1\tmasodik-rajt\n::1\tip6-localhost ip6-loopback\n' > "$CEL/etc/hosts"
if [ "$RENDSZER" = mint ]; then
  : > "$CEL/etc/machine-id"
  rm -f "$CEL/var/lib/dbus/machine-id"
fi

# magyar nyelv, billentyűzet, időzóna
if [ "$RENDSZER" = antix ]; then
  # az antiX 70+ nyelvet generálna, ami régi gépen percekig tart: csak a kettő kell
  printf 'en_US.UTF-8 UTF-8\nhu_HU.UTF-8 UTF-8\n' > "$CEL/etc/locale.gen"
else
  sed -i 's/^# *hu_HU.UTF-8 UTF-8/hu_HU.UTF-8 UTF-8/' "$CEL/etc/locale.gen" 2>/dev/null || true
  grep -q '^hu_HU.UTF-8' "$CEL/etc/locale.gen" 2>/dev/null || echo 'hu_HU.UTF-8 UTF-8' >> "$CEL/etc/locale.gen"
fi
ch locale-gen >/dev/null 2>&1 || echo "Figyelmeztetés: locale-gen nem futott le"
printf 'LANG=hu_HU.UTF-8\nLANGUAGE=hu:en\n' > "$CEL/etc/default/locale"
cat > "$CEL/etc/default/keyboard" <<'EOF'
XKBMODEL="pc105"
XKBLAYOUT="hu"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF
ln -sf /usr/share/zoneinfo/Europe/Budapest "$CEL/etc/localtime"
echo "Europe/Budapest" > "$CEL/etc/timezone"
jelez 5 25 "Magyar nyelv és időzóna beállítva"

if [ "$RENDSZER" = mint ]; then
# élő rendszerhez tartozó, felesleges csomagok eltávolítása (az OEM-hez kellők maradnak)
MANIFEST_REMOVE="$(dirname "$SQUASH")/filesystem.manifest-remove"
if [ -f "$MANIFEST_REMOVE" ]; then
  TOROLNI=$(grep -E '^(language-pack-|firefox-locale-|thunderbird-locale-|libreoffice-(help|l10n)-|hunspell-|hyphen-|mythes-|w(brazilian|british|french|italian|ngerman|ogerman|portuguese|spanish|swiss)$|mint-live-session$|boot-repair$|boot-sav|pastebinit$)' "$MANIFEST_REMOVE" | grep -vE -- '-hu($|-)' | sed 's/:.*//' | tr '\n' ' ')
  if [ -n "$TOROLNI" ]; then
    # shellcheck disable=SC2086
    ch apt-get -y -q purge $TOROLNI >>"$NAPLO" 2>&1 || echo "Figyelmeztetés: néhány élő csomag nem távolítható el (nem végzetes)"
  fi
fi
ch systemctl mask ubiquity.service >/dev/null 2>&1 || true
rm -f "$CEL/etc/systemd/system/graphical.target.wants/ubiquity.service"
jelez 5 45 "Élő rendszer elemei eltávolítva"

# OEM: az első indításkor az új tulajdonos adja meg a nevét, a jelszavát és a nyelvet
mkdir -p "$CEL/tmp/rajt-deb"
cp "$(deb oem-config)" "$(deb oem-config-gtk)" "$CEL/tmp/rajt-deb/"
ch sh -c 'dpkg -i /tmp/rajt-deb/*.deb' >>"$NAPLO" 2>&1 || hiba "Az OEM-beállító nem települt."
if ! grep -q '^oem:' "$CEL/etc/passwd"; then
  ch useradd -u 29999 -m -s /bin/bash -c "OEM" oem
fi
ch passwd -l oem >/dev/null
ch debconf-set-selections <<'EOF'
oem-config oem-config/enable boolean true
oem-config oem-config/remove boolean true
oem-config oem-config/reboot boolean false
debian-installer debian-installer/locale string hu_HU.UTF-8
debian-installer debian-installer/language string hu
localechooser localechooser/languagelist select hu
keyboard-configuration keyboard-configuration/layoutcode string hu
keyboard-configuration keyboard-configuration/xkb-keymap select hu
tzdata time/zone string Europe/Budapest
ubiquity time/zone string Europe/Budapest
EOF
ch oem-config-prepare --quiet >>"$NAPLO" 2>&1 || hiba "Az OEM első indítás beállítása nem sikerült."
jelez 5 70 "Első indításkor az új tulajdonos állítja be a fiókját"

# magyar nyelvi csomagok a pendrive-ról (internet nélkül)
ND="$(pendrive_mappa mint22 || true)"
if [ -n "$ND" ] && ls "$ND"/language-pack-hu-base_*.deb >/dev/null 2>&1; then
  mkdir -p "$CEL/tmp/rajt-nyelv"
  cp "$ND"/language-pack-*.deb "$ND"/hunspell-hu_*.deb "$ND"/hyphen-hu_*.deb "$ND"/libreoffice-l10n-hu_*.deb "$CEL/tmp/rajt-nyelv/" 2>/dev/null || true
  if ch sh -c 'dpkg -i /tmp/rajt-nyelv/*.deb' >>"$NAPLO" 2>&1; then
    echo "Magyar nyelvi csomagok telepítve a pendrive-ról"
    NYELV_ALLAPOT="magyar csomagok telepítve (offline)"
  else
    echo "Figyelmeztetés: a magyar nyelvi csomagok telepítése hibát jelzett"
    NYELV_ALLAPOT="magyar csomagok: hiba, internettel pótolható"
  fi
  rm -rf "$CEL/tmp/rajt-nyelv"
else
  echo "Figyelmeztetés: a pendrive Nyelv/mint22 mappája nem található, a magyar csomagok kimaradnak"
  NYELV_ALLAPOT="magyar csomagok nem voltak elérhetők"
fi
ch locale-gen >/dev/null 2>&1 || true
jelez 5 80 "Magyar nyelvi csomagok"

# multimédia-kodekek és magyar nyelvű böngésző/levelező a pendrive Nyelv/mint22 mappájából (internet nélkül).
# Ezek nagyok, ezért nem az indítócsomagban vannak (az a gép memóriájába töltődik), hanem csak a pendrive-on.
offline_telepit() { # $1: mappa a pendrive-on, $2: rövid név; 0 = telepítve, 2 = nincs ilyen mappa, más = hiba
  local mp="$1" nev="$2" t="$CEL/tmp/rajt-$2" p rc=0
  ls "$mp"/*.deb >/dev/null 2>&1 || return 2
  mkdir -p "$t"; cp "$mp"/*.deb "$t/"
  # amit a csomagok lecserélnek (pl. libavcodec60 -> libavcodec-extra60): a dpkg az ütközést nem oldja fel
  if [ -f "$mp/ELTAVOLIT" ]; then
    while read -r p; do
      [ -n "$p" ] && ch dpkg --remove --force-depends "$p" >>"$NAPLO" 2>&1 || true
    done < "$mp/ELTAVOLIT"
  fi
  ch sh -c "dpkg -i /tmp/rajt-$nev/*.deb" >>"$NAPLO" 2>&1 || rc=1
  if [ "$rc" != 0 ] && ls "$mp/../vissza/"*.deb >/dev/null 2>&1; then  # hiba: az eltávolított csomag régi verziója vissza
    mkdir -p "$CEL/tmp/rajt-vissza"; cp "$mp/../vissza/"*.deb "$CEL/tmp/rajt-vissza/"
    ch sh -c 'dpkg -i /tmp/rajt-vissza/*.deb' >>"$NAPLO" 2>&1 || true
    rm -rf "$CEL/tmp/rajt-vissza"
  fi
  rm -rf "$t"
  return $rc
}
KODEK_ALLAPOT="nem voltak elérhetők a pendrive-on"; BONGESZO_ALLAPOT="nem voltak elérhetők a pendrive-on"
KD="$(pendrive_mappa mint22 pendrive || true)"
if [ -n "$KD" ] && [ -d "$KD/kodek" ]; then
  jelez 5 82 "Multimédia-kodekek telepítése a pendrive-ról"
  if offline_telepit "$KD/kodek" kodek; then
    echo "Multimédia-kodekek telepítve a pendrive-ról"; KODEK_ALLAPOT="telepítve (offline)"
  else
    echo "Figyelmeztetés: a kodekek telepítése nem sikerült (nem végzetes)"; KODEK_ALLAPOT="hiba, internettel pótolható"
  fi
fi
if [ -n "$KD" ] && [ -d "$KD/bongeszo" ]; then
  jelez 5 86 "Firefox és Thunderbird magyar nyelvvel"
  # a többi nyelv csomagját (a purge-ból esetleg kimaradtat) le kell venni, különben a Firefox/Thunderbird frissítése megakad rajtuk
  LOC="$(ch dpkg-query -W -f='${Package}\n' 'firefox-locale-*' 'thunderbird-locale-*' 2>/dev/null | grep -v -e '-hu$' || true)"
  # shellcheck disable=SC2086
  [ -z "$LOC" ] || ch dpkg --purge $LOC >>"$NAPLO" 2>&1 || true
  if offline_telepit "$KD/bongeszo" bongeszo; then
    echo "Firefox és Thunderbird magyar nyelvvel telepítve a pendrive-ról"; BONGESZO_ALLAPOT="telepítve (offline)"
  else
    echo "Figyelmeztetés: a Firefox/Thunderbird magyar csomagja nem települt (nem végzetes)"; BONGESZO_ALLAPOT="hiba, internettel pótolható"
  fi
fi

# Broadcom Wi-Fi (sok 2008–2014 körüli laptopban van): a Mint ISO saját csomagtárából (pool) tesszük fel a meghajtót.
# A dkms, a gcc és a kernelfejlécek már a telepített rendszerben vannak, ezért internet nélkül lefordul.
broadcom_wifi() {
  local d id
  for d in /sys/bus/pci/devices/*; do
    [ "$(cat "$d/vendor" 2>/dev/null)" = 0x14e4 ] || continue
    id="$(cat "$d/device" 2>/dev/null)"
    case "$id" in
      0x4311|0x4312|0x4313|0x4315|0x4328|0x4329|0x432a|0x432b|0x432c|0x432d|0x4331|0x4353|0x4357|0x4358|0x4359|0x4365|0x43a0|0x43b1) return 0 ;;
    esac
  done
  return 1
}
WIFI_ALLAPOT="nincs Broadcom Wi-Fi a gépben"
if broadcom_wifi; then
  WIFI_ALLAPOT="Broadcom Wi-Fi: a meghajtó nem települt (kábeles internettel az Illesztőprogram-kezelőből pótolható)"
  if [ -n "$(deb broadcom-sta-dkms)" ] && [ -n "$(deb bcmwl-kernel-source)" ]; then
    jelez 5 88 "Broadcom Wi-Fi meghajtó"
    mkdir -p "$CEL/tmp/rajt-bcm"
    cp "$(deb broadcom-sta-dkms)" "$(deb bcmwl-kernel-source)" "$CEL/tmp/rajt-bcm/"
    KVER="$(ls "$CEL/lib/modules" 2>/dev/null | sort -V | tail -1)"
    if ch sh -c 'dpkg -i /tmp/rajt-bcm/broadcom-sta-dkms_*.deb /tmp/rajt-bcm/bcmwl-kernel-source_*.deb' >>"$NAPLO" 2>&1 \
       && { [ -z "$KVER" ] || ch dkms autoinstall -k "$KVER" >>"$NAPLO" 2>&1; } \
       && { [ -z "$KVER" ] || ch depmod -a "$KVER" >>"$NAPLO" 2>&1; }; then
      echo "Broadcom Wi-Fi meghajtó telepítve a Mint csomagtárából"; WIFI_ALLAPOT="Broadcom Wi-Fi meghajtó telepítve (offline)"
    else
      echo "Figyelmeztetés: a Broadcom Wi-Fi meghajtó nem települt (nem végzetes)"
    fi
    rm -rf "$CEL/tmp/rajt-bcm"
  fi
fi
printf 'kodek=%s\nbongeszo=%s\nwifi=%s\n' "$KODEK_ALLAPOT" "$BONGESZO_ALLAPOT" "$WIFI_ALLAPOT" > /tmp/masodik-rajt-allapot.txt
else
# antiX: az élő rendszer elemeinek eltávolítása az antiX saját szkriptjével
if [ -x /usr/sbin/live-to-installed ]; then
  /usr/sbin/live-to-installed "$CEL" >>"$NAPLO" 2>&1 || echo "Figyelmeztetés: live-to-installed hibát jelzett"
elif [ -x "$CEL/usr/sbin/live-to-installed" ]; then
  "$CEL/usr/sbin/live-to-installed" "$CEL" >>"$NAPLO" 2>&1 || echo "Figyelmeztetés: live-to-installed hibát jelzett"
fi
jelez 5 45 "Élő rendszer elemei eltávolítva"

# OEM: az első indításkor az új tulajdonos adja meg a nevét, a jelszavát
mkdir -p "$CEL/opt/masodik-rajt"
OOBE_FORRAS="$ITT"
cp "$OOBE_FORRAS/oem_elso_indulas.py" "$CEL/opt/masodik-rajt/oem_elso_indulas.py" || hiba "Hiányzik az OEM első indítás programja."
chmod 755 "$CEL/opt/masodik-rajt/oem_elso_indulas.py"
cp "$OOBE_FORRAS/oem_inditas.sh" "$CEL/opt/masodik-rajt/oem_inditas.sh"
chmod 755 "$CEL/opt/masodik-rajt/oem_inditas.sh"
touch "$CEL/etc/masodik-rajt-oem"
# az rc.local minden init-változatban lefut (runit, sysvinit); az OEM ablak a bejelentkező képernyő fölé nyílik
if [ ! -f "$CEL/etc/rc.local" ]; then printf '#!/bin/sh -e\nexit 0\n' > "$CEL/etc/rc.local"; fi
sed -i '/masodik-rajt/d' "$CEL/etc/rc.local"
sed -i 's#^exit 0#[ -e /etc/masodik-rajt-oem ] \&\& (/opt/masodik-rajt/oem_inditas.sh >/var/log/masodik-rajt-oem.log 2>\&1 \&) \# masodik-rajt\nexit 0#' "$CEL/etc/rc.local"
chmod 755 "$CEL/etc/rc.local"
grep -q masodik-rajt "$CEL/etc/rc.local" || hiba "Az OEM első indítás nem állítható be (rc.local)."
# az antiX alapértelmezett runit indítója nem az /etc/rc.local-t, hanem az /etc/runit/rc-local/*.start fájlokat futtatja
mkdir -p "$CEL/etc/runit/rc-local"
printf '#!/bin/sh\n[ -e /etc/masodik-rajt-oem ] && (/opt/masodik-rajt/oem_inditas.sh >/var/log/masodik-rajt-oem.log 2>&1 &)\nexit 0\n' > "$CEL/etc/runit/rc-local/masodik-rajt.start"
chmod 755 "$CEL/etc/runit/rc-local/masodik-rajt.start"
jelez 5 70 "Első indításkor az új tulajdonos állítja be a fiókját"
fi

# Segéd: kész válaszok mindig; helyi AI-modell csak 64 bites Mintre, legalább 2 GB memóriával
SEGED_ALLAPOT="nincs"
if [ -f "$ITT/seged/app.html" ]; then
  SD="$CEL/opt/masodik-rajt-seged"; mkdir -p "$SD"
  cp -r "$ITT/seged/." "$SD/"; chmod -R a+rX "$SD"; chmod 755 "$SD/seged.py"
  SEGED_ALLAPOT="kész válaszok"
  if [ "$RENDSZER" = mint ] && [ "$RAM_MIB" -ge 1900 ]; then
    MN=Qwen3-0.6B-Q8_0.gguf; [ "$RAM_MIB" -ge 3800 ] && MN=Qwen3-1.7B-Q4_K_M.gguf
    GY="$(pendrive_gyoker || true)"
    if [ -n "$GY" ] && [ -f "$GY/AI/$MN" ]; then
      SZABAD_MB=$(( $(df --output=avail -k "$CEL" | tail -1) / 1024 ))
      if [ "$SZABAD_MB" -gt 4000 ] && cp "$GY/AI/$MN" "$SD/$MN.resz" && mv "$SD/$MN.resz" "$SD/$MN"; then
        chmod 644 "$SD/$MN"; SEGED_ALLAPOT="kész válaszok + helyi AI ($MN)"
      else rm -f "$SD/$MN.resz"; echo "Figyelmeztetés: a segéd AI-modellje nem másolható (szabad hely: $SZABAD_MB MB)"; fi
    else echo "Figyelmeztetés: a pendrive AI mappája nem érhető el, a segéd csak kész válaszokkal települ"; fi
  fi
  printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Segéd – kérdezz a gépről' \
    'Comment=Kész válaszok a gép használatáról, helyi AI-jal (internet nélkül)' \
    'Exec=/usr/bin/python3 -I -B /opt/masodik-rajt-seged/seged.py' 'Icon=help-browser' 'Terminal=false' \
    'Categories=Utility;Documentation;' > "$CEL/usr/share/applications/masodik-rajt-seged.desktop"
  chmod 644 "$CEL/usr/share/applications/masodik-rajt-seged.desktop"
  if [ "$RENDSZER" = antix ] && [ -x "$CEL/usr/bin/desktop-menu" ]; then ch desktop-menu --write-out-global >>"$NAPLO" 2>&1 || true; fi
  echo "Segéd: $SEGED_ALLAPOT"
fi
jelez 5 90 "Segéd: $SEGED_ALLAPOT"

ch update-initramfs -u -k all >>"$NAPLO" 2>&1 || hiba "Az initramfs frissítése nem sikerült."
jelez 5 100 "Beállítás kész"

else
  # javító mód: a meglévő Második rajt telepítés partícióit csatoljuk
  jelez 3 0 "Meglévő telepítés keresése"
  GYOKER="$(lsblk -lnpo NAME,LABEL "$LEMEZ" | awk '$2=="MINT" || $2=="ANTIX"{print $1; exit}')"
  ESP="$(lsblk -lnpo NAME,LABEL "$LEMEZ" | awk '$2=="EFI"{print $1; exit}')"
  [ -n "$GYOKER" ] || hiba "Ezen a lemezen nincs Második rajt telepítés (MINT vagy ANTIX címkéjű partíció)."
  if [ "$FIRMWARE" = uefi ] && [ -z "$ESP" ]; then hiba "A lemezen nincs EFI partíció, BIOS-os indításra készült."; fi
  mkdir -p "$CEL"; mount "$GYOKER" "$CEL"
  if [ "$FIRMWARE" = uefi ]; then mkdir -p "$CEL/boot/efi"; mount "$ESP" "$CEL/boot/efi"; else ESP=""; fi
  U_GYOKER=$(blkid -s UUID -o value "$GYOKER")
  chroot_elo
  mkdir -p "$CEL/tmp/rajt-deb"
  jelez 3 100 "Meglévő telepítés csatolva"
fi

# ---------------------------------------------------------------- 6. rendszerbetöltő
jelez 6 0 "Rendszerbetöltő telepítése ($FIRMWARE)"
if [ "$RENDSZER" = antix ]; then
  if [ "$FIRMWARE" = uefi ]; then
    NVRAM=""; [ -n "$(ls -A "$CEL/sys/firmware/efi/efivars/" 2>/dev/null)" ] || NVRAM="--no-nvram"
    ch grub-install --target="$EFI_CEL" --efi-directory=/boot/efi --removable --recheck $NVRAM >>"$NAPLO" 2>&1 \
      || hiba "A rendszerbetöltő (UEFI, $EFI_CEL) telepítése nem sikerült."
    [ -e "$CEL/boot/efi/EFI/BOOT/$EFI_FAJL" ] || hiba "Hiányzik az UEFI-betöltő ($EFI_FAJL)."
  else
    ch grub-install --target=i386-pc --recheck "$LEMEZ" >>"$NAPLO" 2>&1 \
      || hiba "A rendszerbetöltő (BIOS) telepítése nem sikerült."
  fi
elif [ "$FIRMWARE" = uefi ]; then
  # grub-pc helyett grub-efi-amd64 (a kettő ütközik); a shim és az aláírt grub már a rendszerben van
  cp "$(deb grub-efi-amd64)" "$(deb grub-efi)" "$CEL/tmp/rajt-deb/"
  GRUBPC="$(ch dpkg-query -W -f='${Status}' grub-pc 2>/dev/null || true)"
  if grep -q installed <<<"$GRUBPC"; then
    ch dpkg --purge --force-depends grub-gfxpayload-lists grub-pc >>"$NAPLO" 2>&1 || true
  fi
  ch sh -c 'dpkg -i /tmp/rajt-deb/grub-efi-amd64_*.deb /tmp/rajt-deb/grub-efi_*.deb' >>"$NAPLO" 2>&1 \
    || echo "Figyelmeztetés: a grub-efi csomag telepítése hibát jelzett (a betöltőt ettől függetlenül telepítem)"
  NVRAM=""
  if [ -z "$(ls -A "$CEL/sys/firmware/efi/efivars/" 2>/dev/null)" ]; then NVRAM="--no-nvram"; fi
  ch grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=ubuntu \
      --uefi-secure-boot --recheck $NVRAM >>"$NAPLO" 2>&1 \
    || hiba "A rendszerbetöltő (UEFI) telepítése nem sikerült."
  # tartalék betöltő a szabványos helyen: a régi vagy hibás UEFI-k ezt indítják, ha elfelejtik a bejegyzést
  E="$CEL/boot/efi/EFI"
  mkdir -p "$E/BOOT"
  if [ -e "$E/ubuntu/shimx64.efi" ]; then
    cp "$E/ubuntu/shimx64.efi" "$E/BOOT/BOOTX64.EFI"
    cp "$E/ubuntu/grubx64.efi" "$E/BOOT/grubx64.efi"
    [ -e "$E/ubuntu/mmx64.efi" ] && cp "$E/ubuntu/mmx64.efi" "$E/BOOT/mmx64.efi"
  else
    cp "$E/ubuntu/grubx64.efi" "$E/BOOT/BOOTX64.EFI"
  fi
  [ -e "$E/BOOT/BOOTX64.EFI" ] || hiba "Hiányzik a tartalék UEFI-betöltő."
  [ -e "$E/ubuntu/grub.cfg" ] || hiba "Hiányzik az EFI grub.cfg."
else
  # a grub-efi és shim csomagok maradnak: az OEM-beállító (ubiquity) függ tőlük, BIOS-os gépen nem zavarnak
  ch grub-install --target=i386-pc --recheck "$LEMEZ" >>"$NAPLO" 2>&1 \
    || hiba "A rendszerbetöltő (BIOS) telepítése nem sikerült."
  ID="$(find /dev/disk/by-id -lname "*/$LNEV" 2>/dev/null | grep -v -- '-part' | sort | head -1 || true)"
  if [ -n "$ID" ]; then echo "grub-pc grub-pc/install_devices multiselect $ID" | ch debconf-set-selections; fi
fi
jelez 6 60 "Rendszerbetöltő a helyén"
# a lemez üres, más rendszer nincs rajta; az os-prober a pendrive-ot is felvenné a menübe
if grep -q '^#\?GRUB_DISABLE_OS_PROBER' "$CEL/etc/default/grub"; then
  sed -i 's/^#\?GRUB_DISABLE_OS_PROBER=.*/GRUB_DISABLE_OS_PROBER=true/' "$CEL/etc/default/grub"
else
  echo 'GRUB_DISABLE_OS_PROBER=true' >> "$CEL/etc/default/grub"
fi
ch update-grub >>"$NAPLO" 2>&1 || hiba "A rendszerbetöltő menüje nem készült el."
[ -s "$CEL/boot/grub/grub.cfg" ] || hiba "Hiányzik a grub.cfg."
# biztosíték: ha a grub eszköznévvel hivatkozna a gyökérre, UUID-ra cseréljük (a lemeznév másik gépen eltérhet)
if grep -q "root=$GYOKER " "$CEL/boot/grub/grub.cfg"; then
  sed -i "s#root=$GYOKER #root=UUID=$U_GYOKER #g" "$CEL/boot/grub/grub.cfg"
  echo 'GRUB_DEVICE_UUID_KENYSZER: a grub.cfg UUID-ra javítva'
fi
jelez 6 100 "Rendszerbetöltő kész"

# ---------------------------------------------------------------- 7. zárás
jelez 7 0 "Zárás és ellenőrzés"
# a telepítő-lemezre ("cdrom:") mutató apt-forrás a telepítés után már nem létezik, hibát okozna
sed -i '/^[[:space:]]*deb.*cdrom:/d' "$CEL/etc/apt/sources.list" "$CEL"/etc/apt/sources.list.d/*.list 2>/dev/null || true
rm -rf "$CEL/tmp/rajt-deb"
mkdir -p "$CEL/var/log/installer"
if [ -n "$CSAK_BETOLTO" ]; then
  echo "Második rajt $VERZIO – rendszerbetöltő javítása: $(date '+%Y-%m-%d %H:%M'), indítás: $FIRMWARE" >> "$CEL/var/log/installer/masodik-rajt-javitas.txt"
else
{
  echo "Második rajt $VERZIO – telepítés: $(date '+%Y-%m-%d %H:%M')"
  echo "Rendszer: $RENDSZER $(cat /cdrom/.disk/info 2>/dev/null || cat /etc/antix-version 2>/dev/null || echo)"
  echo "SSD hardveres törlés: $SSD_TORLES"
  echo "Nyelv: $NYELV_ALLAPOT"
  echo "Kodekek: ${KODEK_ALLAPOT:-nincs adat}"
  echo "Firefox/Thunderbird magyar: ${BONGESZO_ALLAPOT:-nincs adat}"
  echo "Wi-Fi: ${WIFI_ALLAPOT:-nincs adat}"
  echo "Segéd: ${SEGED_ALLAPOT:-nincs}"
  echo "Lemez: $MODELL, $((MERET/1000000000)) GB, $( [ "$FORGO" = 1 ] && echo HDD || echo SSD )"
  echo "Felülírás: teljes, nullákkal; ellenőrzés: 64 véletlen minta + eleje és vége"
  echo "Indítás: $FIRMWARE"
} > "$CEL/var/log/installer/masodik-rajt.txt"
fi
cp "$NAPLO" "$CEL/var/log/installer/masodik-rajt-naplo.log" 2>/dev/null || true
sync
takarit
e2fsck -fn "$GYOKER" >>"$NAPLO" 2>&1 || hiba "A fájlrendszer-ellenőrzés hibát jelzett."
jelez 7 100 "KÉSZ"
echo "=== Kész: $(date '+%H:%M:%S') ==="
