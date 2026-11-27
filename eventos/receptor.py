#!/usr/bin/env python3
"""Receptor de prueba del «Event Channel» de Android Remote Control MCP.

Recibe los eventos que el móvil envía por HTTP (POST /event) y deja pasar solo las
notificaciones de una aplicación y un remitente concretos. De lo que descarta no guarda
el contenido, solo que llegó: por aquí pasan mensajes privados de otras personas.

Uso:  python3 receptor.py [--app com.whatsapp] [--remitente mamá] [--puerto 9090]
"""
import argparse, json, re, sys, time, unicodedata
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

p = argparse.ArgumentParser()
p.add_argument("--app", default="com.whatsapp")
p.add_argument("--remitente", default="mamá")
p.add_argument("--puerto", type=int, default=9090)
p.add_argument("--salida", default="eventos-aceptados.jsonl")
a = p.parse_args()

def plano(s):
    """Minúsculas y sin tildes, para que «Mamá», «mama» y «MAMÁ» coincidan."""
    s = unicodedata.normalize("NFD", (s or "").lower())
    return "".join(c for c in s if unicodedata.category(c) != "Mn")

REMITENTE = plano(a.remitente)
token_visto = None

def log(msg):
    print(time.strftime("%H:%M:%S"), msg, flush=True)

class H(BaseHTTPRequestHandler):
    def log_message(self, *_): pass
    def _resp(self, codigo, cuerpo):
        b = json.dumps(cuerpo).encode()
        self.send_response(codigo); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        self._resp(200, {"status": "ok"}) if self.path == "/health" else self._resp(404, {"error": "not found"})
    def do_POST(self):
        global token_visto
        if self.path != "/event": return self._resp(404, {"error": "not found"})
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Bearer ") or len(auth) < 15: log("RECHAZADO: sin token"); return self._resp(401, {"error": "unauthorized"})
        # El primer token que llega se fija; cualquier otro se rechaza.
        if token_visto is None: token_visto = auth; log("token del móvil fijado")
        elif auth != token_visto: log("RECHAZADO: token distinto"); return self._resp(401, {"error": "unauthorized"})
        try: ev = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
        except Exception: return self._resp(400, {"error": "invalid body"})
        d = ev.get("data") or {}
        tipo, app, titulo = ev.get("type"), d.get("packageName"), d.get("title") or ""
        if tipo != "notification": log(f"descartado: evento de tipo {tipo}")
        elif app != a.app: log(f"descartado: notificación de otra app ({app})")
        elif d.get("eventType") not in ("posted", "added", None) and "remov" in str(d.get("eventType")): log("descartado: notificación retirada")
        elif not re.search(r"\b" + re.escape(REMITENTE) + r"\b", plano(titulo)): log(f"descartado: {a.app}, otro remitente")
        else:
            log(f"ACEPTADO [{d.get('eventType')}] {titulo}: {d.get('text')}")
            with open(a.salida, "a") as f: f.write(json.dumps(ev, ensure_ascii=False) + "\n")
        self._resp(200, {"status": "ok"})

log(f"escuchando en 127.0.0.1:{a.puerto} · app={a.app} · remitente={a.remitente}")
ThreadingHTTPServer(("127.0.0.1", a.puerto), H).serve_forever()
