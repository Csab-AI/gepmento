#!/bin/sh
# Második rajt – az OEM első indítás ablaka: a bejelentkező képernyőt (slimski) leállítja, a 7. konzolon saját X-kiszolgálón
# futtatja az ablakot, majd visszaindítja a bejelentkező képernyőt.
mkdir /run/masodik-rajt-oem.lock 2>/dev/null || exit 0
for i in $(seq 1 180); do
  [ -S /tmp/.X11-unix/X0 ] && break
  sleep 1
done
sleep 3
sv stop slimski >/dev/null 2>&1
sleep 3
/usr/bin/xinit /usr/bin/python3 /opt/masodik-rajt/oem_elso_indulas.py -- :1 vt7 -nolisten tcp
sleep 1
sv start slimski >/dev/null 2>&1
