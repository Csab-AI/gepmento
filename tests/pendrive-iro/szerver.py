#!/usr/bin/env python3
"""Tesztszerver a pendrive-író letöltőjéhez. Útvonalak:
  /jo/<fajl>         Range-támogatással
  /norange/<fajl>    Range-kérést figyelmen kívül hagy (mindig 200 és a teljes fájl)
  /rossz/<fajl>      hibás tartalom (minden 1000. bájt elrontva)
  /szakad/<fajl>     az első kérésnél a fájl felénél megszakítja a kapcsolatot, utána rendben
  /lista             kérések naplója (JSON)
"""
import json, os, sys, threading
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler

GYOKER = sys.argv[1]
NAPLO = []
SZAKADT = set()


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        if self.path == '/lista':
            d = json.dumps(NAPLO).encode()
            self.send_response(200); self.send_header('Content-Length', str(len(d))); self.end_headers(); self.wfile.write(d); return
        mod, _, nev = self.path.lstrip('/').partition('/')
        ut = os.path.join(GYOKER, nev)
        NAPLO.append({'mod': mod, 'nev': nev, 'range': self.headers.get('Range')})
        if not os.path.isfile(ut):
            self.send_error(404); return
        adat = open(ut, 'rb').read()
        if mod == 'rossz':
            adat = bytearray(adat)
            for i in range(0, len(adat), 1000):
                adat[i] ^= 0xFF
            adat = bytes(adat)
        kezd = 0
        rng = self.headers.get('Range')
        if rng and mod != 'norange':
            kezd = int(rng.split('=')[1].split('-')[0])
            self.send_response(206)
            self.send_header('Content-Range', 'bytes %d-%d/%d' % (kezd, len(adat) - 1, len(adat)))
        else:
            self.send_response(200)
        resz = adat[kezd:]
        self.send_header('Content-Length', str(len(resz)))
        self.end_headers()
        if mod == 'szakad' and nev not in SZAKADT:
            SZAKADT.add(nev)
            self.wfile.write(resz[:len(resz) // 2]); self.wfile.flush()
            self.connection.close(); return
        self.wfile.write(resz)


srv = ThreadingHTTPServer(('127.0.0.1', int(sys.argv[2])), H)
srv.serve_forever()
