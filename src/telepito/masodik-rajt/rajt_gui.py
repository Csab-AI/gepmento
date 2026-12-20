#!/usr/bin/python3
# Második rajt – telepítő felület (Linux Mint élő rendszer, GTK3)
# A pendrive-ról indított Mint asztalán magától megnyílik.
# "Csak kipróbálom": bezárul. "Telepítés": felmérés → lemez → megerősítés → teljes felülírás és telepítés.
import shutil
import json, os, subprocess, sys, time
from pathlib import Path
import gi
gi.require_version('Gtk', '3.0')
from gi.repository import Gtk, GLib, Gdk, Pango

VERZIO = '1.0'
ITT = Path(__file__).resolve().parent
MOTOR = ITT / 'rajt-telepit.sh'
LEPESEK = ['Előellenőrzés', 'Teljes felülírás', 'Ellenőrzés', 'Particionálás és formázás',
           'Rendszer másolása', 'Beállítás (magyar, OEM)', 'Rendszerbetöltő', 'Zárás']


def olvas(p, alap=''):
    try:
        return Path(p).read_text(errors='replace').strip()
    except OSError:
        return alap


# ------------------------------------------------------------------ felmérés
def mint_fut():
    return 'boot=casper' in olvas('/proc/cmdline') or Path('/cdrom/casper').is_dir()


def antix_fut():
    return not mint_fut() and (Path('/live/boot-dev').is_dir() or Path('/live/linux').exists()
                                                           or Path('/etc/antix-version').exists())


def felmeres():
    g = {}
    cpu = olvas('/proc/cpuinfo')
    g['cpu'] = next((l.split(':', 1)[1].strip() for l in cpu.splitlines() if l.startswith('model name')), 'ismeretlen')
    flags = next((l.split(':', 1)[1].split() for l in cpu.splitlines() if l.startswith('flags')), [])
    g['x64'] = 'lm' in flags
    mem = olvas('/proc/meminfo')
    g['ram_mib'] = next((int(l.split()[1]) // 1024 for l in mem.splitlines() if l.startswith('MemTotal')), 0)
    g['uefi'] = Path('/sys/firmware/efi').is_dir()
    g['uefi32'] = olvas('/sys/firmware/efi/fw_platform_size') == '32'
    g['gep'] = ' '.join(x for x in (olvas('/sys/class/dmi/id/sys_vendor'), olvas('/sys/class/dmi/id/product_name')) if x) or 'ismeretlen gép'
    g['halozati_aram'] = any(olvas(p / 'online') == '1' for p in Path('/sys/class/power_supply').glob('*')
                             if olvas(p / 'type') == 'Mains')
    g['akku'] = any(olvas(p / 'type') == 'Battery' for p in Path('/sys/class/power_supply').glob('*'))
    de = os.environ.get('XDG_CURRENT_DESKTOP', '').upper()
    g['kiadas'] = 'Cinnamon' if 'CINNAMON' in de else 'MATE' if 'MATE' in de else 'Xfce' if 'XFCE' in de else 'Mint'
    g['antix'] = antix_fut()
    if g['antix']:
        g['kiadas'] = 'antiX'
        g['info'] = olvas('/etc/antix-version', 'antiX') or 'antiX'
    else:
        g['info'] = olvas('/cdrom/.disk/info', 'Linux Mint')
    return g


def vedett_lemezek():
    """A futó élő rendszert hordozó lemezek (Ventoy pendrive)."""
    vedett = set()
    try:
        forrasok = subprocess.run(['findmnt', '-rn', '-o', 'SOURCE'], capture_output=True, text=True).stdout.split()
        forrasok = [s.split('[')[0] for s in forrasok if s.startswith('/dev/')]
        hatter = subprocess.run(['losetup', '-n', '-O', 'BACK-FILE'], capture_output=True, text=True).stdout.split('\n')
        for f in hatter:
            f = f.strip()
            if f and os.path.exists(f):
                src = subprocess.run(['df', '--output=source', f], capture_output=True, text=True).stdout.split()[-1:]
                forrasok += src
        if os.path.exists('/dev/mapper/ventoy'):
            forrasok.append('/dev/mapper/ventoy')
        for s in set(forrasok):
            out = subprocess.run(['lsblk', '-snlo', 'NAME,TYPE', s], capture_output=True, text=True).stdout
            for sor in out.splitlines():
                r = sor.split()
                if len(r) == 2 and r[1] == 'disk':
                    vedett.add(r[0])
    except Exception:
        pass
    return vedett


def lemezek():
    out = subprocess.run(['lsblk', '-J', '-b', '-d', '-o', 'NAME,TYPE,SIZE,TRAN,RM,HOTPLUG,ROTA,MODEL,SERIAL'],
                         capture_output=True, text=True).stdout
    vedett = vedett_lemezek()
    lista = []
    for d in json.loads(out or '{"blockdevices":[]}')['blockdevices']:
        if d.get('type') != 'disk' or d['name'].startswith(('loop', 'zram', 'sr', 'ram', 'dm-')):
            continue
        meret = int(d.get('size') or 0)
        tran = (d.get('tran') or '').lower()
        kulso = tran == 'usb' or str(d.get('rm')) in ('1', 'True', 'true') or str(d.get('hotplug')) in ('1', 'True', 'true')
        tipus = 'NVMe SSD' if d['name'].startswith('nvme') else 'eMMC' if d['name'].startswith('mmcblk') else \
            ('HDD' if str(d.get('rota')) in ('1', 'True', 'true') else 'SSD')
        ok = None
        if d['name'] in vedett:
            ok = 'erről a pendrive-ról fut a rendszer'
        elif kulso:
            ok = 'külső vagy cserélhető eszköz'
        elif meret < 15_000_000_000:
            ok = 'túl kicsi (legalább 15 GB kell)'
        seb = 90e6 if tipus == 'HDD' else 250e6 if tipus in ('SSD', 'eMMC') else 800e6
        lista.append(dict(nev=d['name'], meret=meret, modell=(d.get('model') or 'ismeretlen típus').strip(),
                          sorozat=(d.get('serial') or '').strip(), tipus=tipus, tiltva=ok,
                          perc=max(1, int(meret / seb / 60))))
    return lista


def ajanlas(g):
    """(szint, szöveg) – szint: 'jo', 'figyel', 'nem'"""
    ram = g['ram_mib']
    if g.get('antix'):
        if ram < 256:
            return 'nem', 'Kevesebb mint 256 MB memória: erre a gépre már az antiX sem telepíthető értelmesen.'
        if g['x64'] and ram >= 2900:
            return 'figyel', ('Ez a gép tud Linux Mintet is futtatni, az kényelmesebb (modernebb böngésző, több program). '
                              'Ha azt szeretnéd, indítsd újra a pendrive-ról, és válaszd a Mint Xfce menüpontot. '
                              'Az antiX is telepíthető.')
        return 'jo', ('antiX 32 bites rendszer ajánlott: könnyű, a legrégebbi gépeken is elfut. '
                      f'{ram} MB memóriával használható; böngészés közben ne nyiss sok lapot.')
    if not g['x64']:
        return 'nem', 'Ez a processzor nem 64 bites, a Linux Mint nem fut rajta. Indítsd újra a pendrive-ról, és válaszd az antiX 32 bites menüpontot.'
    if g['uefi32']:
        return 'nem', ('A gép 32 bites UEFI-vel indul, a Mint ezen nem fut. Indítsd újra a pendrive-ról, '
                       'és válaszd az antiX 32 bites menüpontot.')
    if ram < 900:
        return 'nem', 'Kevesebb mint 1 GB memória: a Mint nem használható rajta. Indítsd újra a pendrive-ról, és válaszd az antiX 32 bites menüpontot.'
    if ram < 1700:
        return 'figyel', 'Kevés a memória. Az Xfce telepíthető, de lassú lesz; ha lehet, bővítsd 4 GB-ra, vagy válaszd az antiX 32 bites menüpontot.'
    if ram < 2900:
        jav = 'Xfce'
        szov = 'Linux Mint Xfce ajánlott. 2 GB memóriával használható, a böngésző lassú lehet.'
    elif ram < 7400:
        jav = 'Xfce'
        szov = 'Linux Mint Xfce ajánlott; a MATE is jól fut.'
    else:
        jav = 'Cinnamon'
        szov = 'Erős gép: a Cinnamon is jó választás; az Xfce és a MATE is fut rajta.'
    if g['kiadas'] == 'Cinnamon' and jav != 'Cinnamon':
        return 'figyel', szov + ' Most a Cinnamon fut, ami ehhez a géphez nehéz lehet. Telepítheted, de jobb, ha újraindítod, és az Xfce-t választod.'
    return 'jo', szov


def kikapcsol(mit):
    # Mint: systemctl; antiX (runit/sysvinit): poweroff/reboot rendszergazdaként
    for p in (['systemctl', mit], ['sudo', '-n', mit], ['sudo', '-n', '/sbin/' + mit]):
        if shutil.which(p[0]) or p[0].startswith('/'):
            try:
                if subprocess.run(p, timeout=20).returncode == 0:
                    return
            except Exception:
                pass


def gb(b):
    return f'{b / 1e9:.0f} GB' if b >= 1e10 else f'{b / 1e9:.1f} GB'


# ------------------------------------------------------------------ felület
CSS = b'''
window { background: #eef3ef; }
label { color: #15393d; }
#cim { font-size: 22px; font-weight: bold; }
#alcim { font-size: 15px; }
#fo, #fo label { background: #0a6351; color: white; }
#veszely, #veszely label { background: #a3261b; color: white; }
button { padding: 8px 16px; }
.doboz { background: white; border-radius: 8px; padding: 12px; }
#jo { color: #0a6351; font-weight: bold; }
#figyel { color: #8a5a00; font-weight: bold; }
#nem { color: #a3261b; font-weight: bold; }
'''


class Ablak(Gtk.Window):
    def __init__(self):
        super().__init__(title=f'Második rajt – telepítés  {VERZIO}')
        self.set_default_size(720, 560)
        self.set_position(Gtk.WindowPosition.CENTER)
        self.set_border_width(20)
        prov = Gtk.CssProvider()
        prov.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        self.lapok = Gtk.Stack(transition_type=Gtk.StackTransitionType.SLIDE_LEFT)
        self.add(self.lapok)
        self.g = felmeres()
        self.lista = []
        self.valasztott = None
        self.folyamat = None
        self.fut = False
        self.connect('delete-event', self.bezaras_kerdes)
        self.lap_udvozlo()
        self.show_all()

    # -------- segédek
    def lap(self, nev, cim, alcim=None):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        c = Gtk.Label(label=cim, xalign=0)
        c.set_name('cim')
        c.set_line_wrap(True)
        box.pack_start(c, False, False, 0)
        if alcim:
            a = Gtk.Label(label=alcim, xalign=0)
            a.set_name('alcim')
            a.set_line_wrap(True)
            box.pack_start(a, False, False, 0)
        old = self.lapok.get_child_by_name(nev)
        if old:
            self.lapok.remove(old)
        self.lapok.add_named(box, nev)
        return box

    def szoveg(self, box, t, nev=None):
        l = Gtk.Label(label=t, xalign=0)
        l.set_line_wrap(True)
        l.set_max_width_chars(80)
        if nev:
            l.set_name(nev)
        box.pack_start(l, False, False, 0)
        return l

    def gombsor(self, box, *gombok):
        sor = Gtk.Box(spacing=10)
        for felirat, fv, nev in gombok:
            b = Gtk.Button(label=felirat)
            if nev:
                b.set_name(nev)
            b.connect('clicked', lambda _b, f=fv: f())
            sor.pack_end(b, False, False, 0)
        box.pack_end(sor, False, False, 0)
        return sor

    def mutat(self, nev):
        self.lapok.show_all()
        self.lapok.set_visible_child_name(nev)

    # -------- 1. üdvözlő és felmérés
    def lap_udvozlo(self):
        g = self.g
        box = self.lap('udv', 'Második rajt', 'Kipróbálod, vagy telepíted erre a gépre?')
        keret = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        keret.get_style_context().add_class('doboz')
        for t in (f'Gép:  {g["gep"]}',
                  f'Processzor:  {g["cpu"]}  ({"64 bites" if g["x64"] else "32 bites"})',
                  f'Memória:  {g["ram_mib"] / 1024:.1f} GiB',
                  f'Indítás:  {"UEFI" if g["uefi"] else "BIOS (Legacy)"}',
                  f'Most fut:  {g["info"]} – {g["kiadas"]}'):
            self.szoveg(keret, t)
        box.pack_start(keret, False, False, 0)
        szint, szov = ajanlas(g)
        self.szoveg(box, szov, szint)
        self.szoveg(box, 'A próbához csak zárd be ezt az ablakot: a gépen semmi sem változik. '
                         'Később a menüben a „Második rajt – telepítés” pontból újra megnyithatod.')
        gombok = [('Csak kipróbálom', self.destroy, None)]
        if szint != 'nem':
            gombok.insert(0, ('Telepítés erre a gépre…', self.lap_lemez, 'fo'))
        self.gombsor(box, *gombok)
        self.mutat('udv')

    # -------- 2. lemez kiválasztása
    def lap_lemez(self):
        self.lista = lemezek()
        box = self.lap('lemez', 'Melyik lemezre kerüljön a rendszer?',
                       'A kiválasztott lemezen MINDEN adat véglegesen törlődik: a Windows, a fájlok, '
                       'a helyreállító partíciók is. Adatmentés nincs.')
        csoport = None
        valaszthato = [d for d in self.lista if not d['tiltva']]
        self.valasztott = valaszthato[0] if len(valaszthato) == 1 else None
        keret = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        keret.get_style_context().add_class('doboz')
        for d in self.lista:
            felirat = f'{d["modell"]}   ·   {gb(d["meret"])}   ·   {d["tipus"]}   ·   /dev/{d["nev"]}'
            if d['sorozat']:
                felirat += f'\nsorozatszám: {d["sorozat"]}'
            if d['tiltva']:
                felirat += f'\nnem választható: {d["tiltva"]}'
            else:
                felirat += f'\na teljes felülírás becsült ideje: kb. {d["perc"]} perc'
            rb = Gtk.RadioButton.new_with_label_from_widget(csoport, felirat)
            if csoport is None:
                csoport = rb
            rb.set_sensitive(not d['tiltva'])
            rb.set_active(d is self.valasztott)
            rb.connect('toggled', lambda b, dd=d: b.get_active() and setattr(self, 'valasztott', dd))
            keret.pack_start(rb, False, False, 0)
        if not self.lista:
            self.szoveg(keret, 'Nem látok belső lemezt.')
        if not valaszthato:
            self.szoveg(keret, 'Nincs választható belső lemez. Lehet, hogy a lemez hibás, nincs bekötve, '
                               'vagy a BIOS-ban RAID/Intel RST mód van beállítva (állítsd AHCI-ra).', 'nem')
        # ha az első rádiógomb tiltott, egy rejtett „semmi” gomb kell, hogy ne legyen alapból kijelölve
        if csoport is not None and not self.valasztott:
            semmi = Gtk.RadioButton.new_from_widget(csoport)
            semmi.set_active(True)
            semmi.set_no_show_all(True)
            keret.pack_start(semmi, False, False, 0)
        box.pack_start(keret, False, False, 0)
        if self.g['akku'] and not self.g['halozati_aram']:
            self.szoveg(box, 'A gép akkumulátorról megy. Dugd be a töltőt: a felülírás órákig tarthat.', 'figyel')
        self.gombsor(box, ('Tovább', self.lap_megerosites, 'fo'), ('Vissza', self.lap_udvozlo, None))
        self.mutat('lemez')

    # -------- 3. megerősítés
    def lap_megerosites(self):
        d = self.valasztott
        if not d:
            self.uzenet('Válassz egy lemezt.')
            return
        box = self.lap('meg', 'Utolsó megerősítés',
                       f'{d["modell"]}  ·  {gb(d["meret"])}  ·  {d["tipus"]}  ·  /dev/{d["nev"]}')
        self.szoveg(box, 'Ami ezután történik:\n'
                         f'  1.  A teljes lemez felülírása nullákkal (kb. {d["perc"]} perc), majd minták visszaolvasása.\n'
                         '  2.  Új partíciók, formázás.\n'
                         f'  3.  A most futó {"antiX" if self.g.get("antix") else "Linux Mint " + self.g["kiadas"]} telepítése, magyar nyelvvel és időzónával.\n'
                         '  4.  Az első indításkor az új tulajdonos adja meg a nevét és a jelszavát (OEM-mód).\n\n'
                         'Visszaállítás nincs. Közben a gép maradjon töltőn, a pendrive maradjon bedugva.')
        self.szoveg(box, 'Ha biztos vagy benne, írd be ide nagybetűvel: TORLES', 'nem')
        self.beiro = Gtk.Entry()
        self.beiro.set_placeholder_text('TORLES')
        box.pack_start(self.beiro, False, False, 0)
        self.gombsor(box, ('Törlés és telepítés indítása', self.indit, 'veszely'), ('Vissza', self.lap_lemez, None))
        self.mutat('meg')
        self.beiro.grab_focus()

    def uzenet(self, t, tipus=Gtk.MessageType.WARNING):
        dl = Gtk.MessageDialog(transient_for=self, modal=True, message_type=tipus, buttons=Gtk.ButtonsType.OK, text=t)
        dl.run()
        dl.destroy()

    # -------- 4. futás
    def indit(self):
        if self.beiro.get_text().strip().upper() not in ('TORLES', 'TÖRLÉS'):
            self.uzenet('A megerősítő szó nem egyezik. Írd be: TORLES')
            return
        d = self.valasztott
        box = self.lap('fut', 'Telepítés folyamatban', f'{d["modell"]}  ·  {gb(d["meret"])}')
        self.lepes_cimkek = []
        lista = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        lista.get_style_context().add_class('doboz')
        for i, n in enumerate(LEPESEK):
            l = Gtk.Label(label=f'○   {n}', xalign=0)
            lista.pack_start(l, False, False, 0)
            self.lepes_cimkek.append(l)
        box.pack_start(lista, False, False, 0)
        self.sav = Gtk.ProgressBar(show_text=True)
        box.pack_start(self.sav, False, False, 0)
        self.allapot = self.szoveg(box, 'Indulás…')
        nezo = Gtk.TextView(editable=False, cursor_visible=False, monospace=True, wrap_mode=Gtk.WrapMode.CHAR)
        self.naplo = nezo.get_buffer()
        gorg = Gtk.ScrolledWindow()
        gorg.set_min_content_height(110)
        gorg.add(nezo)
        kin = Gtk.Expander(label='Részletek')
        kin.add(gorg)
        box.pack_start(kin, True, True, 0)
        self.gombok = self.gombsor(box, ('Megszakítás', self.megszakit, None))
        self.mutat('fut')
        self.altatas_tiltas()
        parancs = ['sudo', '-n']
        if shutil.which('systemd-inhibit'):
            parancs += ['systemd-inhibit', '--what=sleep:idle:handle-lid-switch:handle-power-key',
                        '--who=Második rajt', '--why=Lemez felülírása és telepítés', '--mode=block']
        parancs += ['bash', str(MOTOR), '--lemez', f'/dev/{d["nev"]}', '--megerosites', d['nev']]
        self.folyamat = subprocess.Popen(parancs, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=1, text=True)
        self.fut = True
        self.kezd = time.time()
        GLib.io_add_watch(self.folyamat.stdout, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, self.olvas)

    def altatas_tiltas(self):
        for p in (['xset', 's', 'off'], ['xset', '-dpms']):
            try:
                subprocess.run(p, timeout=3)
            except Exception:
                pass

    def olvas(self, forras, felt):
        sor = forras.readline()
        if not sor:
            self.vege()
            return False
        sor = sor.rstrip('\n')
        if sor.startswith('@@ '):
            r = sor.split(' ', 3)
            lepes, pct, szov = r[1], r[2], r[3] if len(r) > 3 else ''
            if lepes == 'HIBA':
                self.hiba_szoveg = szov
                return True
            i = int(lepes)
            for j, l in enumerate(self.lepes_cimkek):
                jel = '●' if j < i else '◉' if j == i else '○'
                l.set_markup(('<b>' if j == i else '') + GLib.markup_escape_text(f'{jel}   {LEPESEK[j]}') +
                             ('</b>' if j == i else ''))
            self.sav.set_fraction(min(1, int(pct) / 100))
            self.sav.set_text(f'{pct}%')
            self.allapot.set_text(szov)
            if lepes == '7' and szov == 'KÉSZ':
                self.kesz = True
        else:
            self.naplo.insert(self.naplo.get_end_iter(), sor + '\n')
        return True

    def offline_szoveg(self):
        """mi települt a pendrive-ról internet nélkül (a telepítő /tmp/masodik-rajt-allapot.txt fájlja alapján)"""
        d = {}
        try:
            with open('/tmp/masodik-rajt-allapot.txt', encoding='utf-8') as f:
                for sor in f:
                    k, _, v = sor.strip().partition('=')
                    d[k] = v
        except OSError:
            pass
        wifi = ' A gépben Broadcom Wi-Fi-kártya van: a meghajtóját is telepítettük.' \
            if d.get('wifi', '').startswith('Broadcom Wi-Fi meghajtó telepítve') else ''
        kodek = d.get('kodek', '').startswith('telepítve')
        bongeszo = d.get('bongeszo', '').startswith('telepítve')
        if kodek and bongeszo:
            return ('A magyar nyelv és helyesírás, a multimédia-kodekek, valamint a Firefox és a Thunderbird magyar '
                    'nyelve a pendrive-ról települt, internet nélkül. Az első indításkor a beállító rákérdez a '
                    'multimédia-kodekekre: azokat már telepítettük, ott nem kell semmit bejelölni.' + wifi)
        szoveg = 'A magyar nyelv és helyesírás a pendrive-ról települt.'
        if kodek:
            szoveg += ' A multimédia-kodekek is felkerültek, a beállító kérdésénél nem kell bejelölni őket.'
        else:
            szoveg += ' A multimédia-kodekeket a beállító internetkapcsolattal tudja telepíteni.'
        if not bongeszo:
            szoveg += ' A böngésző és a levelező magyar nyelvi csomagja internetkapcsolattal tölthető le később.'
        return szoveg + wifi

    def vege(self):
        rc = self.folyamat.wait()
        self.fut = False
        perc = int((time.time() - self.kezd) / 60)
        if rc == 0 and getattr(self, 'kesz', False):
            box = self.lap('kesz', 'Kész!', f'A telepítés {perc} perc alatt lefutott.')
            self.szoveg(box, 'Kapcsold ki a gépet, és húzd ki a pendrive-ot. Bekapcsoláskor elindul a beállító: '
                             'az új tulajdonos ott választ nyelvet, megadja a nevét, a felhasználónevét és a jelszavát.\n\n'
                             + self.offline_szoveg() + '\n\n'
                             'Az új tulajdonosnak a menüben a „Segéd – kérdezz a gépről” pont segít a gép használatában.', 'jo')
            self.gombsor(box, ('Gép kikapcsolása', lambda: kikapcsol('poweroff'), 'fo'),
                         ('Újraindítás', lambda: kikapcsol('reboot'), None))
            self.mutat('kesz')
        else:
            box = self.lap('hiba', 'A telepítés nem fejeződött be', getattr(self, 'hiba_szoveg', f'Kilépési kód: {rc}'))
            self.szoveg(box, 'A gép a pendrive nélkül most valószínűleg nem indul. Indítsd újra a pendrive-ról, '
                             'és próbáld meg újra. Ha ugyanott akad el, a lemez vagy a pendrive lehet hibás.\n\n'
                             'Napló: /tmp/masodik-rajt-telepites.log', 'nem')
            self.gombsor(box, ('Bezárás', self.destroy, None), ('Újra az elejéről', self.lap_udvozlo, 'fo'))
            self.mutat('hiba')

    def megszakit(self):
        dl = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.QUESTION,
                               buttons=Gtk.ButtonsType.YES_NO,
                               text='Biztosan megszakítod?')
        dl.format_secondary_text('A lemez részben már törölt lehet, a gép így nem fog elindulni. '
                                 'Később újrakezdheted a telepítést.')
        r = dl.run()
        dl.destroy()
        if r == Gtk.ResponseType.YES and self.folyamat and self.folyamat.poll() is None:
            subprocess.run(['sudo', '-n', 'pkill', '-TERM', '-f', str(MOTOR)])
            subprocess.run(['sudo', '-n', 'pkill', '-TERM', '-x', 'dd'])
            subprocess.run(['sudo', '-n', 'pkill', '-TERM', '-x', 'unsquashfs'])
            self.hiba_szoveg = 'Megszakítva.'

    def bezaras_kerdes(self, *_):
        if self.fut:
            self.uzenet('A telepítés fut. Előbb a Megszakítás gombbal állítsd le.')
            return True
        return False


def main():
    # csak az élő rendszerben (pendrive-ról indítva) fut
    if not mint_fut() and not antix_fut() and '--teszt' not in sys.argv:
        print('A Második rajt telepítő csak a pendrive-ról indított élő rendszerben fut.')
        return
    if '--autostart' in sys.argv:
        time.sleep(3)
    w = Ablak()
    w.connect('destroy', Gtk.main_quit)
    Gtk.main()


if __name__ == '__main__':
    main()
