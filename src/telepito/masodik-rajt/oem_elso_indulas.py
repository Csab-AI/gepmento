#!/usr/bin/env python3
# Második rajt – első indítás (OEM) az antiX-en: az új tulajdonos itt adja meg a nevét és a jelszavát.
# Az init-szkript (rajt-oobe) indítja X alatt, még a bejelentkező képernyő előtt.
# --teszt: nem módosít semmit, csak megjeleníti az ablakot.
import os, re, subprocess, sys

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk, Gdk, GLib

TESZT = "--teszt" in sys.argv
MARKER = "/etc/masodik-rajt-oem"


def sh(*args, **kw):
    if TESZT:
        print("TESZT:", " ".join(args))
        return 0
    return subprocess.call(list(args), **kw)


def felhasznalo_letrehoz(nev, login, jelszo, gepnev):
    # a demó fiók csoportjait átvesszük (hang, hálózat, sudo stb.)
    csoportok = []
    try:
        out = subprocess.check_output(["id", "-nG", "demo"], text=True).split()
        csoportok = [g for g in out if g != "demo"]
    except Exception:
        csoportok = ["audio", "video", "plugdev", "netdev", "cdrom"]
    letezo = set()
    try:
        letezo = {l.split(":")[0] for l in open("/etc/group")}
    except Exception:
        pass
    csoportok = [g for g in csoportok if g in letezo]
    cmd = ["useradd", "-m", "-s", "/bin/bash", "-c", nev or login]
    if csoportok:
        cmd += ["-G", ",".join(csoportok)]
    cmd.append(login)
    if sh(*cmd) != 0:
        return "A felhasználó létrehozása nem sikerült."
    if not TESZT:
        p = subprocess.run(["chpasswd"], input=f"{login}:{jelszo}\n", text=True)
        if p.returncode != 0:
            return "A jelszó beállítása nem sikerült."
        # a gép neve
        with open("/etc/hostname", "w") as f:
            f.write(gepnev + "\n")
        try:
            hosts = open("/etc/hosts").read()
            hosts = re.sub(r"127\.0\.1\.1\s+\S+", f"127.0.1.1\t{gepnev}", hosts)
            open("/etc/hosts", "w").write(hosts)
        except Exception:
            pass
        subprocess.call(["hostname", gepnev])
    # a gyári demó fiók törlése, a root zárolása
    sh("userdel", "-r", "demo")
    sh("passwd", "-l", "root")
    # az első indítás vége: többé ne fusson
    if not TESZT:
        try:
            os.remove(MARKER)
        except OSError:
            pass
        try:
            os.remove("/etc/runit/rc-local/masodik-rajt.start")
        except OSError:
            pass
        try:
            sor = [l for l in open("/etc/rc.local") if "masodik-rajt" not in l]
            open("/etc/rc.local", "w").write("".join(sor))
        except OSError:
            pass
    return None


class Ablak(Gtk.Window):
    def __init__(self):
        super().__init__(title="Második rajt – első indítás")
        scr = Gdk.Screen.get_default()
        self.set_default_size(scr.get_width(), scr.get_height())
        self.move(0, 0)
        self.set_decorated(False)
        self.set_keep_above(True)
        self.set_border_width(60)
        self.connect("delete-event", lambda *a: True)  # nem zárható be kész beállítás nélkül
        css = Gtk.CssProvider()
        css.load_from_data(b"window{background:#f4f6f8} .cim{font-size:20pt;font-weight:bold}"
                           b" .hiba{color:#b00020} entry{min-height:30px}")
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css,
                                                 Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self.add(box)
        c = Gtk.Label(label="Üdvözlünk!", xalign=0)
        c.get_style_context().add_class("cim")
        box.pack_start(c, False, False, 0)
        t = Gtk.Label(label="Ez a gép felújítva, tisztán indul. Add meg, kié lesz, és hogyan lépjen be.",
                      xalign=0)
        t.set_line_wrap(True)
        box.pack_start(t, False, False, 6)

        self.nev = self._mezo(box, "A te neved (pl. Kovács Anna)")
        self.login = self._mezo(box, "Belépési név (kisbetű, szám, pl. anna)")
        self.jelszo = self._mezo(box, "Jelszó", True)
        self.jelszo2 = self._mezo(box, "Jelszó még egyszer", True)
        self.gep = self._mezo(box, "A gép neve (pl. anna-laptop)")
        self.gep.set_text("laptop")
        self.nev.connect("changed", self._javasol)

        self.uzenet = Gtk.Label(label="", xalign=0)
        self.uzenet.get_style_context().add_class("hiba")
        self.uzenet.set_line_wrap(True)
        box.pack_start(self.uzenet, False, False, 4)
        self.gomb = Gtk.Button(label="Kész, indulhat")
        self.gomb.connect("clicked", self.kesz)
        box.pack_end(self.gomb, False, False, 0)
        self.show_all()

    def _mezo(self, box, cim, jelszo=False):
        l = Gtk.Label(label=cim, xalign=0)
        box.pack_start(l, False, False, 0)
        e = Gtk.Entry()
        if jelszo:
            e.set_visibility(False)
        box.pack_start(e, False, False, 0)
        return e

    def _javasol(self, *a):
        if self.login.get_text():
            return
        n = self.nev.get_text().strip().split(" ")[0].lower()
        for a_, b_ in zip("áéíóöőúüű", "aeiooouuu"):
            n = n.replace(a_, b_)
        self.login.set_placeholder_text(re.sub(r"[^a-z0-9]", "", n))

    def kesz(self, *a):
        nev = self.nev.get_text().strip()
        login = self.login.get_text().strip() or (self.login.get_placeholder_text() or "")
        j1, j2 = self.jelszo.get_text(), self.jelszo2.get_text()
        gep = re.sub(r"[^a-z0-9-]", "", self.gep.get_text().strip().lower()) or "laptop"
        if not re.match(r"^[a-z][a-z0-9_-]{0,30}$", login):
            self.uzenet.set_text("A belépési név kisbetűvel kezdődjön, és csak kisbetűt, számot, - vagy _ jelet tartalmazzon.")
            return
        if login in ("root", "demo"):
            self.uzenet.set_text("Ezt a nevet nem használhatod, válassz másikat.")
            return
        if not j1:
            self.uzenet.set_text("A jelszó nem lehet üres.")
            return
        if j1 != j2:
            self.uzenet.set_text("A két jelszó nem egyezik.")
            return
        self.gomb.set_sensitive(False)
        self.uzenet.set_text("Beállítás…")
        GLib.idle_add(self._vegrehajt, nev, login, j1, gep)

    def _vegrehajt(self, nev, login, jelszo, gep):
        hiba = felhasznalo_letrehoz(nev, login, jelszo, gep)
        if hiba:
            self.uzenet.set_text(hiba)
            self.gomb.set_sensitive(True)
        else:
            Gtk.main_quit()
        return False


if __name__ == "__main__":
    if not TESZT and os.geteuid() != 0:
        sys.exit("Rendszergazdaként kell futtatni.")
    sh("setxkbmap", "hu")
    w = Ablak()
    w.show_all()
    w.fullscreen()
    Gtk.main()
