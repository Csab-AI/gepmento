# Második rajt – antiX 9-es töréspont: az élő rendszer gyökere kész, az init még nem indult.
# A telepítő felület bemásolása és az automatikus indítás beállítása. (POSIX sh)
if [ -d /masodik-rajt ] && [ -n "$NEW_ROOT" ] && [ -d "$NEW_ROOT/etc" ]; then
    mkdir -p "$NEW_ROOT/opt/masodik-rajt" "$NEW_ROOT/usr/share/applications" "$NEW_ROOT/etc/sudoers.d"
    cp -a /masodik-rajt/. "$NEW_ROOT/opt/masodik-rajt/"
    chmod 0755 "$NEW_ROOT/opt/masodik-rajt/rajt-telepit.sh" "$NEW_ROOT/opt/masodik-rajt/rajt_gui.py" 2>/dev/null
    # az élő felhasználó rendszergazdai joga a telepítőhöz (csak az élő munkamenetben él)
    printf '%s\n' 'demo ALL=(ALL) NOPASSWD: ALL' > "$NEW_ROOT/etc/sudoers.d/masodik-rajt"
    chmod 0440 "$NEW_ROOT/etc/sudoers.d/masodik-rajt"
    sed 's/ --autostart//' /masodik-rajt/masodik-rajt.desktop > "$NEW_ROOT/usr/share/applications/masodik-rajt.desktop"
    for f in "$NEW_ROOT"/home/*/.desktop-session/startup "$NEW_ROOT"/etc/skel/.desktop-session/startup; do
        [ -f "$f" ] || continue
        grep -q masodik-rajt "$f" && continue
        printf '\n# Második rajt\n(sleep 6; /usr/bin/python3 -I -B /opt/masodik-rajt/rajt_gui.py --autostart) &\n' >> "$f"
    done
fi
