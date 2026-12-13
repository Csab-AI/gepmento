#!/usr/bin/python3
"""Második rajt – Segéd a célgépen. Csak helyi (127.0.0.1) kiszolgáló, véletlen címmel; a böngészőt megnyitja,
bezáráskor (vagy ha a lap 3 percig nem jelentkezik) leáll. Csak akkor fut, ha a user elindítja."""
import json, os, platform, secrets, threading, time, webbrowser
from pathlib import Path
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = Path(__file__).resolve().parent
MODELL = next(iter(sorted(ROOT.glob('*.gguf'))), None)
TIPUSOK = {'app.html': 'text/html; charset=utf-8', 'app.js': 'text/javascript', 'valaszok.js': 'text/javascript',
           'engine.js': 'text/javascript', 'core.wasm': 'application/wasm', 'compat.wasm': 'application/wasm'}


def gep():
    mem = {l.split(':')[0]: int(l.split()[1]) / 2**20 for l in Path('/proc/meminfo').read_text().splitlines()
           if l.startswith(('MemTotal:', 'MemAvailable:'))}
    return dict(ram=round(mem.get('MemTotal', 0), 1), szabad=round(mem.get('MemAvailable', 0), 1),
                rendszer='antix' if Path('/etc/antix-version').exists() else 'mint',
                modell=('Qwen3 1.7B' if '1.7B' in MODELL.name else 'Qwen3 0.6B') if MODELL else '')


class App(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def fej(self, mime, n):
        self.send_response(200)
        for k, v in {'Cache-Control': 'no-store', 'Content-Type': mime, 'Content-Length': str(n),
                     'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp',
                     'Cross-Origin-Resource-Policy': 'same-origin', 'Referrer-Policy': 'no-referrer',
                     'X-Content-Type-Options': 'nosniff',
                     'Content-Security-Policy': "default-src 'none'; script-src 'self' 'wasm-unsafe-eval' blob:; "
                                                "style-src 'self' 'unsafe-inline'; worker-src 'self' blob:; connect-src 'self' blob:; "
                                                "img-src 'self' data:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"}.items():
            self.send_header(k, v)
        self.end_headers()

    def do_GET(self):
        s = self.server
        if self.headers.get('Host') != s.cim or not self.path.startswith(s.elotag):
            return self.send_error(404)
        s.utolso = time.time()
        nev = self.path[len(s.elotag):] or 'app.html'
        try:
            if nev == 'ping':
                self.fej('text/plain', 0); return
            if nev == 'spec':
                d = json.dumps(gep()).encode(); self.fej('application/json', len(d)); self.wfile.write(d); return
            if nev == 'stop' and self.headers.get('X-Local') == 'close':
                self.fej('text/plain', 0); threading.Thread(target=s.shutdown).start(); return
            if nev == 'modell' and MODELL:
                with MODELL.open('rb') as f:
                    self.fej('application/octet-stream', os.fstat(f.fileno()).st_size)
                    while True:
                        b = f.read(1 << 20)
                        if not b:
                            break
                        self.wfile.write(b)
                return
            if nev not in TIPUSOK:
                return self.send_error(404)
            d = (ROOT / nev).read_bytes(); self.fej(TIPUSOK[nev], len(d)); self.wfile.write(d)
        except (BrokenPipeError, ConnectionResetError):
            pass
        except FileNotFoundError:
            self.send_error(404)


def figyel(s):
    # a nyitott lap percenként jelentkezik; ha bezárták a Bezárás gomb nélkül, a kiszolgáló 3 perc múlva leáll
    while True:
        time.sleep(30)
        if time.time() - s.utolso > 180:
            s.shutdown(); return


if __name__ == '__main__':
    s = ThreadingHTTPServer(('127.0.0.1', 0), App)
    s.cim = f'127.0.0.1:{s.server_port}'; s.elotag = '/' + secrets.token_urlsafe(24) + '/'; s.utolso = time.time()
    threading.Thread(target=figyel, args=(s,), daemon=True).start()
    print(f'http://{s.cim}{s.elotag}', flush=True)
    webbrowser.open(f'http://{s.cim}{s.elotag}')
    s.serve_forever()
