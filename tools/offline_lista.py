#!/usr/bin/env python3
"""Gépmentő – az offline telepítendő csomagok listájának előállítása (karbantartói eszköz).

Mit csinál: a három Linux Mint ISO (Xfce, MATE, Cinnamon) csomaglistájából (casper/filesystem.manifest)
kiszámolja, mely .deb csomagok hiányoznak ahhoz, hogy
  - kodek:   a multimédia-kodekek (mint-meta-codecs), és
  - bongeszo: a Firefox és a Thunderbird magyar nyelvi csomagja (a hozzájuk illő Firefox/Thunderbird verzióval)
internet nélkül telepíthető legyen. A kimenet a tools/offline_csomagok.lista: soronként
    <sha256>  <csoport>  <url>
A tools/fetch_deps.sh ezt a listát tölti le és ellenőrzi; a build_release.sh a pendrive Nyelv/mint22/<csoport>/
mappájába teszi. Az ISO-k és a csomagforrások változnak, ezért új Mint-kiadásnál vagy havonta érdemes újrafuttatni.

Használat:  python3 tools/offline_lista.py xfce mate cinnamon   (mindegyik ISO-fájl vagy https cím)
Szükséges:  Ubuntu/Debian gép apt-get-tel, internet; xorriso (fájlhoz) vagy pycdlib+requests (https címhez).
"""
import glob
import os
import re
import subprocess
import sys
import tempfile

UB = "http://archive.ubuntu.com/ubuntu"
MINT = "http://packages.linuxmint.com"
CSOPORTOK = [
    ("kodek", ["mint-meta-codecs"]),
    ("bongeszo", ["firefox", "firefox-locale-hu", "thunderbird", "thunderbird-locale-hu"]),
]


def futtat(*a, env=None, ok=(0,)):
    r = subprocess.run(a, capture_output=True, text=True, env=env)
    if r.returncode not in ok:
        sys.exit("HIBA: %s\n%s" % (" ".join(a), r.stderr[-2000:]))
    return r.stdout


class TavoliFajl:
    """HTTP Range-kéréssel olvasott ISO (csak a szükséges részeket tölti le), pycdlib-hez"""
    def __init__(self, url):
        import requests
        self.r, self.url, self.poz = requests, url, 0
        self.meret = int(requests.head(url, allow_redirects=True, timeout=30).headers["Content-Length"])
        self.cache = {}

    def seek(self, o, w=0):
        self.poz = o if w == 0 else (self.poz + o if w == 1 else self.meret + o)
        return self.poz

    def tell(self):
        return self.poz

    def read(self, n=-1):
        n = self.meret - self.poz if n < 0 else min(n, self.meret - self.poz)
        ki = b""
        while n > 0:  # 1 MiB-os darabok, gyorsítótárral
            b = self.poz // 1048576
            if b not in self.cache:
                a = b * 1048576
                h = {"Range": "bytes=%d-%d" % (a, min(a + 1048576, self.meret) - 1)}
                self.cache[b] = self.r.get(self.url, headers=h, timeout=60).content
            d = self.cache[b][self.poz - b * 1048576:][:n]
            ki += d; n -= len(d); self.poz += len(d)
        return ki


def manifest_kiolvas(iso, ki):
    """a casper/filesystem.manifest kiolvasása ISO-fájlból vagy http(s) címről"""
    if iso.startswith("http"):
        import pycdlib
        c = pycdlib.PyCdlib()
        c.open_fp(TavoliFajl(iso))
        with open(ki, "wb") as f:
            c.get_file_from_iso_fp(f, rr_path="/casper/filesystem.manifest")
        c.close()
    else:
        futtat("xorriso", "-osirrox", "on", "-indev", iso, "-extract", "/casper/filesystem.manifest", ki)


def apt_gyoker(t):
    for d in ("etc/apt/apt.conf.d", "etc/apt/preferences.d", "etc/apt/trusted.gpg.d", "var/lib/apt/lists/partial",
              "var/cache/apt/archives/partial", "var/lib/dpkg"):
        os.makedirs(os.path.join(t, d), exist_ok=True)
    open(os.path.join(t, "var/lib/dpkg/status"), "w").close()
    with open(os.path.join(t, "etc/apt/sources.list"), "w") as f:
        for p in ("", "-updates", "-security"):
            f.write("deb [trusted=yes arch=amd64] %s noble%s main restricted universe multiverse\n" % (UB, p))
        f.write("deb [trusted=yes arch=amd64] %s zena main upstream import backport\n" % MINT)
    # a Mint-es Firefox/Thunderbird előnyben (az Ubuntu snap-átmeneti csomagja ne nyerjen)
    with open(os.path.join(t, "etc/apt/preferences.d/mint"), "w") as f:
        f.write("Package: firefox* thunderbird*\nPin: origin packages.linuxmint.com\nPin-Priority: 1001\n")
    conf = os.path.join(t, "etc/apt/apt.conf")
    with open(conf, "w") as f:
        f.write('APT::Architecture "amd64";\nAPT::Architectures { "amd64"; };\nDir "%s";\n'
                'Dir::State::status "%s/var/lib/dpkg/status";\nDebug::NoLocking "true";\n' % (t, t))
    return dict(os.environ, APT_CONFIG=conf)


def index_beolvas(t):
    """(név, verzió) -> (fájlnév, sha256, alap-url); név -> architektúra"""
    pk, arch = {}, {}
    for f in glob.glob(os.path.join(t, "var/lib/apt/lists/*_Packages")):
        alap = MINT if "linuxmint" in os.path.basename(f) else UB
        for blk in open(f, encoding="utf-8", errors="replace").read().split("\n\n"):
            m = {k: v for k, v in re.findall(r"^(Package|Version|Architecture|Filename|SHA256): (.+)$", blk, re.M)}
            if "Package" in m and "Filename" in m:
                pk[(m["Package"], m["Version"])] = (m["Filename"], m["SHA256"], alap)
                arch.setdefault(m["Package"], m["Architecture"])
    return pk, arch


def allapot_fajl(t, manifest, arch):
    out = []
    for l in open(manifest, encoding="utf-8"):
        n, v = l.rstrip("\n").split("\t")
        nev = n.split(":")[0]
        out.append("Package: %s\nStatus: install ok installed\nPriority: optional\nArchitecture: %s\nVersion: %s\n"
                   "Maintainer: x\nDescription: x\n" % (nev, arch.get(nev, "all"), v.strip()))
    open(os.path.join(t, "var/lib/dpkg/status"), "w").write("\n".join(out) + "\n")


def hianyzok(env, celok):
    """az apt szimulációja: mely csomagokat kell újonnan vagy új verzióval telepíteni"""
    o = futtat("apt-get", "-s", "install", "--no-install-recommends", *celok, env=env)
    res, le = [], []
    for l in o.splitlines():
        m = re.match(r"Inst (\S+) (?:\[(\S+)\] )?\((\S+) ", l)
        if m and m.group(2) != m.group(3):  # azonos verzió újratelepítése nem kell
            res.append((m.group(1), m.group(3)))
        m = re.match(r"Remv (\S+) \[(\S+)\]", l)  # amit az apt lecserélne (pl. libavcodec60 -> libavcodec-extra60)
        if m:
            le.append((m.group(1), m.group(2)))
    return res, le


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    isok = sys.argv[1:]
    with tempfile.TemporaryDirectory() as t:
        env = apt_gyoker(t)
        futtat("apt-get", "update", env=env)
        pk, arch = index_beolvas(t)
        kell = {g: {} for g, _ in CSOPORTOK}
        lecserelt = {}
        for iso in isok:
            man = os.path.join(t, "manifest.txt")
            manifest_kiolvas(iso, man)
            allapot_fajl(t, man, arch)
            for g, celok in CSOPORTOK:
                uj, le = hianyzok(env, celok)
                for nev, ver in uj:
                    kell[g][(nev, ver)] = 1
                for nev, ver in le:
                    lecserelt[(nev, ver)] = 1
        lattuk, sorok = set(), []
        for g, _ in CSOPORTOK:
            for (nev, ver) in sorted(kell[g]):
                if (nev, ver) in lattuk:
                    continue
                # a többi nyelv (de, es, ...) nyelvi csomagja a telepítésből szándékosan kimarad, csak a magyar kell
                if re.match(r"(firefox|thunderbird)-locale-(?!hu$)", nev):
                    continue
                lattuk.add((nev, ver))
                fn, sha, alap = pk[(nev, ver)]
                sorok.append("%s  %s  %s/%s" % (sha, g, alap, fn))
        # a lecserélt csomagokat a telepítés előtt el kell távolítani (dpkg nem old fel ütközést), hiba esetén a régi
        # verzió ("vissza") visszatehető: ezeket is a listába tesszük
        for (nev, ver) in sorted(lecserelt):
            sorok.append("-  eltavolit  %s" % nev)
            fn, sha, alap = pk[(nev, ver)]
            sorok.append("%s  vissza  %s/%s" % (sha, alap, fn))
    ki = os.path.join(os.path.dirname(os.path.abspath(__file__)), "offline_csomagok.lista")
    open(ki, "w").write("# sha256  csoport  url   (a tools/offline_lista.py állítja elő, kézzel ne szerkeszd)\n" + "\n".join(sorok) + "\n")
    print("%d csomag -> %s" % (len(sorok), ki))


main()
