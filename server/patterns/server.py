#!/usr/bin/env python3
"""Saku pattern server — berbagi "format notifikasi → uang masuk/keluar".

Hanya menyimpan BENTUK notifikasi yang sudah disensor di HP (nominal → <rp>, nama/angka → <nama>),
tidak pernah teks asli, nominal, nama, atau OTP. Server menolak bentuk yang masih berisi angka.

Endpoint (semua butuh header  Authorization: Bearer <SAKU_API_KEY>):
  POST /v1/votes      {"device": "<uuid>", "votes": [{"shape": "...", "direction": "income|expense"}]}
  POST /v1/forget     {"device": "<uuid>", "shapes": ["..."]}  → hapus jawaban perangkat itu
  GET  /v1/patterns   → format yang disepakati ≥ SAKU_MIN_DEVICES perangkat (≥ 80% setuju)
  GET  /v1/mine?device=<uuid> → jawaban perangkat itu sendiri (pulihkan setelah pasang ulang)
  GET  /health        → "ok" (tanpa kunci)

Hanya pustaka standar Python 3. Jalankan:  SAKU_API_KEY=... python3 server.py
"""
from __future__ import annotations

import hmac
import json
import os
import re
import sqlite3
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HOST = os.environ.get("SAKU_HOST", "127.0.0.1")
PORT = int(os.environ.get("SAKU_PORT", "8787"))
DB_PATH = os.environ.get("SAKU_DB", os.path.join(os.path.dirname(os.path.abspath(__file__)), "patterns.db"))
API_KEY = os.environ.get("SAKU_API_KEY", "")
MIN_DEVICES = int(os.environ.get("SAKU_MIN_DEVICES", "2"))
AGREEMENT = 0.8
MAX_BODY = 64 * 1024
MAX_SHAPE = 400
MAX_VOTES_PER_REQUEST = 300
RATE_PER_MINUTE = 60

DEVICE_RE = re.compile(r"^[0-9A-Fa-f-]{36}$")


def valid_shape(shape: object) -> bool:
    if not isinstance(shape, str) or not (3 <= len(shape) <= MAX_SHAPE):
        return False
    # Diawali id penyedia dari app, mis. "bca | …", "gopayLater | …".
    if not re.fullmatch(r"[A-Za-z]{2,20} \| .+", shape):
        return False
    # Jaga privasi: bentuk yang sah tidak berisi angka (nominal/OTP/rekening sudah diganti penanda di HP).
    if re.search(r"\d", shape):
        return False
    return True


class Store:
    def __init__(self, path: str):
        self.lock = threading.Lock()
        self.db = sqlite3.connect(path, check_same_thread=False)
        self.db.execute("""CREATE TABLE IF NOT EXISTS votes (
            device TEXT NOT NULL, shape TEXT NOT NULL, direction TEXT NOT NULL,
            updated_at REAL NOT NULL, PRIMARY KEY (device, shape))""")
        self.db.commit()

    def vote(self, device: str, votes: list[tuple[str, str]]) -> int:
        now = time.time()
        with self.lock:
            self.db.executemany(
                "INSERT INTO votes(device, shape, direction, updated_at) VALUES (?,?,?,?) "
                "ON CONFLICT(device, shape) DO UPDATE SET direction=excluded.direction, updated_at=excluded.updated_at",
                [(device, s, d, now) for s, d in votes])
            self.db.commit()
        return len(votes)

    def forget(self, device: str, shapes: list[str]) -> int:
        with self.lock:
            cur = self.db.executemany("DELETE FROM votes WHERE device=? AND shape=?", [(device, s) for s in shapes])
            self.db.commit()
        return cur.rowcount

    def consensus(self, min_devices: int = MIN_DEVICES) -> list[dict]:
        with self.lock:
            rows = self.db.execute(
                "SELECT shape, SUM(direction='income'), SUM(direction='expense'), MAX(updated_at) "
                "FROM votes GROUP BY shape").fetchall()
        out = []
        for shape, inc, exp, updated in rows:
            total = inc + exp
            top, n = ("income", inc) if inc >= exp else ("expense", exp)
            if n >= min_devices and n / total >= AGREEMENT:
                out.append({"shape": shape, "direction": top, "devices": n, "updatedAt": updated})
        return out

    def mine(self, device: str) -> list[dict]:
        with self.lock:
            rows = self.db.execute("SELECT shape, direction, updated_at FROM votes WHERE device=?",
                                   (device,)).fetchall()
        return [{"shape": s, "direction": d, "updatedAt": u} for s, d, u in rows]


class RateLimiter:
    def __init__(self, per_minute: int):
        self.per_minute = per_minute
        self.hits: dict[str, list[float]] = {}
        self.lock = threading.Lock()

    def allow(self, key: str) -> bool:
        now = time.time()
        with self.lock:
            recent = [t for t in self.hits.get(key, []) if now - t < 60]
            if len(recent) >= self.per_minute:
                self.hits[key] = recent
                return False
            recent.append(now)
            self.hits[key] = recent
            return True


def make_handler(store: Store, api_key: str, limiter: RateLimiter):
    class Handler(BaseHTTPRequestHandler):
        server_version = "saku-patterns/1"

        def log_message(self, fmt, *args):  # tanpa isi permintaan di log
            pass

        def client_key(self) -> str:
            # Lewat Tailscale Funnel alamat aslinya ada di header ini.
            return self.headers.get("Tailscale-Funnel-Request") and self.headers.get("X-Forwarded-For", "") \
                or self.client_address[0]

        def send_json(self, code: int, payload) -> None:
            body = json.dumps(payload, separators=(",", ":")).encode()
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def authorized(self) -> bool:
            got = self.headers.get("Authorization", "")
            return bool(api_key) and hmac.compare_digest(got, f"Bearer {api_key}")

        def guard(self) -> bool:
            if not limiter.allow(self.client_key()):
                self.send_json(429, {"error": "terlalu banyak permintaan"})
                return False
            if not self.authorized():
                self.send_json(401, {"error": "kunci salah"})
                return False
            return True

        def do_GET(self):
            url = urlparse(self.path)
            if url.path == "/health":
                return self.send_json(200, {"ok": True})
            if not self.guard():
                return
            if url.path == "/v1/patterns":
                return self.send_json(200, {"patterns": store.consensus(), "minDevices": MIN_DEVICES})
            if url.path == "/v1/mine":
                device = parse_qs(url.query).get("device", [""])[0]
                if not DEVICE_RE.match(device):
                    return self.send_json(400, {"error": "device tidak sah"})
                return self.send_json(200, {"patterns": store.mine(device)})
            self.send_json(404, {"error": "tidak ada"})

        def do_POST(self):
            url = urlparse(self.path)
            if not self.guard():
                return
            if url.path not in ("/v1/votes", "/v1/forget"):
                return self.send_json(404, {"error": "tidak ada"})
            length = int(self.headers.get("Content-Length") or 0)
            if length <= 0 or length > MAX_BODY:
                return self.send_json(413, {"error": "isi terlalu besar"})
            try:
                data = json.loads(self.rfile.read(length))
                device = data["device"]
                if url.path == "/v1/forget":
                    shapes = data["shapes"]
                    if not isinstance(device, str) or not DEVICE_RE.match(device) or not isinstance(shapes, list) \
                            or len(shapes) > MAX_VOTES_PER_REQUEST or not all(isinstance(x, str) for x in shapes):
                        return self.send_json(400, {"error": "format salah"})
                    return self.send_json(200, {"forgotten": store.forget(device.upper(), shapes)})
                raw_votes = data["votes"]
            except (ValueError, KeyError, TypeError):
                return self.send_json(400, {"error": "format salah"})
            if not isinstance(device, str) or not DEVICE_RE.match(device) or not isinstance(raw_votes, list) \
                    or len(raw_votes) > MAX_VOTES_PER_REQUEST:
                return self.send_json(400, {"error": "format salah"})
            votes, rejected = [], 0
            for v in raw_votes:
                if isinstance(v, dict) and valid_shape(v.get("shape")) and v.get("direction") in ("income", "expense"):
                    votes.append((v["shape"], v["direction"]))
                else:
                    rejected += 1
            store.vote(device.upper(), votes)
            self.send_json(200, {"accepted": len(votes), "rejected": rejected})

    return Handler


def main() -> None:
    if len(API_KEY) < 24:
        raise SystemExit("SAKU_API_KEY wajib diisi (minimal 24 karakter).")
    store = Store(DB_PATH)
    server = ThreadingHTTPServer((HOST, PORT), make_handler(store, API_KEY, RateLimiter(RATE_PER_MINUTE)))
    print(f"saku-patterns di http://{HOST}:{PORT}  (db: {DB_PATH}, min perangkat: {MIN_DEVICES})", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
