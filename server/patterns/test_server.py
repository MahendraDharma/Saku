"""Tes server pola Saku:  python3 -m unittest test_server  (dari folder server/patterns)."""
import json
import os
import tempfile
import threading
import unittest
import urllib.request
import urllib.error
from http.server import ThreadingHTTPServer

import server as srv

KEY = "k" * 32
DEV_A = "11111111-1111-1111-1111-111111111111"
DEV_B = "22222222-2222-2222-2222-222222222222"
DEV_C = "33333333-3333-3333-3333-333333333333"
SHAPE = "blu | kamu berhasil mengirimkan dana! | transfer <rp> ke <nama> berhasil"


class ServerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        store = srv.Store(os.path.join(self.tmp.name, "t.db"))
        handler = srv.make_handler(store, KEY, srv.RateLimiter(1000))
        self.httpd = ThreadingHTTPServer(("127.0.0.1", 0), handler)
        self.base = f"http://127.0.0.1:{self.httpd.server_address[1]}"
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()

    def tearDown(self):
        self.httpd.shutdown()
        self.httpd.server_close()
        self.tmp.cleanup()

    def call(self, method, path, body=None, key=KEY):
        req = urllib.request.Request(self.base + path, method=method,
                                     data=json.dumps(body).encode() if body is not None else None)
        if key:
            req.add_header("Authorization", f"Bearer {key}")
        req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req) as r:
                return r.status, json.loads(r.read())
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read())

    def vote(self, device, direction, shape=SHAPE):
        return self.call("POST", "/v1/votes", {"device": device, "votes": [{"shape": shape, "direction": direction}]})

    def test_health_without_key(self):
        self.assertEqual(self.call("GET", "/health", key=None)[0], 200)

    def test_requires_key(self):
        self.assertEqual(self.call("GET", "/v1/patterns", key=None)[0], 401)
        self.assertEqual(self.call("GET", "/v1/patterns", key="salah" * 8)[0], 401)

    def test_consensus_needs_two_devices(self):
        self.vote(DEV_A, "expense")
        self.assertEqual(self.call("GET", "/v1/patterns")[1]["patterns"], [])
        self.vote(DEV_B, "expense")
        pats = self.call("GET", "/v1/patterns")[1]["patterns"]
        self.assertEqual([(p["shape"], p["direction"], p["devices"]) for p in pats], [(SHAPE, "expense", 2)])

    def test_disagreement_blocks_consensus(self):
        self.vote(DEV_A, "expense")
        self.vote(DEV_B, "expense")
        self.vote(DEV_C, "income")  # 2/3 = 67% < 80%
        self.assertEqual(self.call("GET", "/v1/patterns")[1]["patterns"], [])

    def test_same_device_latest_wins_and_mine(self):
        self.vote(DEV_A, "expense")
        self.vote(DEV_A, "income")
        mine = self.call("GET", f"/v1/mine?device={DEV_A}")[1]["patterns"]
        self.assertEqual([(p["shape"], p["direction"]) for p in mine], [(SHAPE, "income")])

    def test_forget_removes_own_vote_only(self):
        self.vote(DEV_A, "expense")
        self.vote(DEV_B, "expense")
        status, body = self.call("POST", "/v1/forget", {"device": DEV_A, "shapes": [SHAPE]})
        self.assertEqual((status, body["forgotten"]), (200, 1))
        self.assertEqual(self.call("GET", f"/v1/mine?device={DEV_A}")[1]["patterns"], [])
        self.assertEqual(len(self.call("GET", f"/v1/mine?device={DEV_B}")[1]["patterns"]), 1)

    def test_rejects_shapes_with_digits_or_bad_format(self):
        status, body = self.call("POST", "/v1/votes", {"device": DEV_A, "votes": [
            {"shape": "bca | kode otp 482913", "direction": "expense"},
            {"shape": "tanpa penyedia", "direction": "expense"},
            {"shape": SHAPE, "direction": "maybe"},
            {"shape": SHAPE, "direction": "expense"},
        ]})
        self.assertEqual((status, body["accepted"], body["rejected"]), (200, 1, 3))

    def test_rejects_bad_device(self):
        self.assertEqual(self.vote("bukan-uuid", "expense")[0], 400)

    def test_rate_limit(self):
        limiter = srv.RateLimiter(2)
        self.assertTrue(limiter.allow("x") and limiter.allow("x"))
        self.assertFalse(limiter.allow("x"))


if __name__ == "__main__":
    unittest.main()
