#!/usr/bin/env python3
"""A stand-in STRIDE console that speaks CONTRACT.md, for testing the app's
wifi path on a Mac before the Kotlin side exists.

    python3 tools/mock_console.py            # advertise and serve on :8765
    python3 tools/mock_console.py --port 9000 --walks 2

It announces itself with Bonjour (macOS's dns-sd), so the app finds it with no
address typed. Pairing is open from the start; Allow is "tapped" two seconds
after the phone confirms. Walks are made up and marked "Mock console", so
don't sync it to a real phone's Health unless you mean to.

Standard library only.
"""
import argparse
import json
import random
import re
import signal
import subprocess
import sys
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CONSOLE_ID = "mock-console"
MODEL = "Mock console"
STATE = {
    "pairing": None,      # {"id", "code", "confirmed_at", "expires"}
    "tokens": set(),
    "walks": {},          # id -> detail
    "profile": None,
    "routes": [],
}
LOCK = threading.Lock()


def make_walk(name, days_ago, blocks, pause_at_s=None):
    start = time.time() - days_ago * 86400 - 3600
    rows, events = [], []
    t = d = climb = 0.0
    hr = 95.0
    active = 0
    for i, (minutes, grade, kph) in enumerate(blocks):
        events.append({"tS": t, "type": "segment", "label": f"Block {i + 1}"})
        for _ in range(int(minutes * 60)):
            if pause_at_s is not None and active == pause_at_s:
                events.append({"tS": t, "type": "pause"})
                t += 40
                events.append({"tS": t, "type": "resume"})
            step = kph / 3.6
            d += step
            climb += step * max(grade, 0) / 100
            hr += ((90 + grade * 4 + (kph - 4.5) * 9) - hr) * 0.02 + random.uniform(-0.5, 0.5)
            rows.append([t, round(d, 1), kph, grade, round(hr)])
            t += 1
            active += 1
    hrs = [r[4] for r in rows]
    summary = {
        "id": str(uuid.uuid4()), "personId": "p1",
        "startedAtMs": int(start * 1000), "endedAtMs": int((start + t) * 1000),
        "activeS": active, "distanceM": round(d), "climbM": round(climb),
        "boardKcal": round(active / 60 * 6), "avgHr": round(sum(hrs) / len(hrs)), "maxHr": max(hrs),
        "plan": name, "machine": MODEL,
    }
    return {"summary": summary, "events": events,
            "trace": {"columns": ["tS", "distanceM", "speedKph", "gradePct", "hrBpm"], "rows": rows}}


SHAPES = [
    ("Mock hill", 0, [(3, 2, 5.0), (5, 8, 4.8), (3, 3, 5.5)], 200),
    ("Mock flat", 1, [(10, 1, 5.4)], None),
    ("Mock intervals", 3, [(2, 1, 5.0), (1, 1, 7.6), (2, 1, 4.8), (1, 1, 7.6), (2, 0, 4.6)], None),
]


class Handler(BaseHTTPRequestHandler):
    server_version = "MockStride/1"

    def log_message(self, fmt, *args):
        sys.stderr.write("  %s %s\n" % (self.command, self.path))

    # --- helpers ---
    def reply(self, status, body=None):
        data = b"" if body is None else json.dumps(body).encode()
        self.send_response(status)
        if body is not None:
            self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def error(self, status, code, message=""):
        self.reply(status, {"error": code, "message": message})

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"null") if n else None

    def authorised(self):
        auth = self.headers.get("Authorization", "")
        ok = auth.startswith("Bearer ") and auth[7:] in STATE["tokens"]
        if not ok:
            self.error(401, "unauthorised")
        return ok

    # --- routes ---
    def do_GET(self):
        if self.path == "/v1/info":
            return self.reply(200, {"api": 1, "consoleId": CONSOLE_ID, "model": MODEL, "app": "mock",
                                    "pairing": STATE["pairing"] is not None})
        if not self.authorised():
            return
        if self.path == "/v1/live":
            return self.reply(200, {"session": "ACTIVE", "moving": True, "speedKph": 8.0,
                                    "gradePct": 2.0, "elapsedS": 600, "who": "Mock", "plan": ""})
        if self.path == "/v1/history":
            return self.reply(200, {"walks": []})
        if self.path == "/v1/walks":
            walks = sorted((w["summary"] for w in STATE["walks"].values()), key=lambda s: s["startedAtMs"])
            return self.reply(200, {"walks": walks})
        m = re.fullmatch(r"/v1/walks/([0-9a-f-]+)", self.path)
        if m and m.group(1) in STATE["walks"]:
            return self.reply(200, STATE["walks"][m.group(1)])
        self.error(404, "not_found")

    def do_POST(self):
        if self.path == "/v1/pair":
            req = self.body() or {}
            code = "%06d" % random.randint(0, 999999)
            STATE["pairing"] = {"id": str(uuid.uuid4()), "code": code, "confirmed_at": None,
                                "expires": time.time() + 120}
            print(f"\n>>> {req.get('phoneName', 'A phone')} wants to pair. Code on the console: {code}\n")
            return self.reply(200, {"pairingId": STATE["pairing"]["id"], "personId": "p1",
                                    "personName": "Walker", "code": code, "expiresInS": 120})
        m = re.fullmatch(r"/v1/pair/([0-9a-f-]+)/confirm", self.path)
        if m:
            p = STATE["pairing"]
            if not p or p["id"] != m.group(1) or time.time() > p["expires"]:
                return self.error(410, "expired")
            if p["confirmed_at"] is None:
                p["confirmed_at"] = time.time()
            if time.time() - p["confirmed_at"] < 2:
                return self.reply(200, {"status": "waiting"})
            token = uuid.uuid4().hex
            STATE["tokens"].add(token)
            STATE["pairing"] = None
            print(">>> Allowed on the console. Paired.")
            return self.reply(200, {"status": "paired", "token": token})
        if not self.authorised():
            return
        if self.path == "/v1/cue":
            print(f">>> coach, from the phone: {(self.body() or {}).get('line')}")
            return self.reply(200, {"accepted": True, "voiced": False})
        m = re.fullmatch(r"/v1/walks/([0-9a-f-]+)/saved", self.path)
        if m:
            body = self.body() or {}
            STATE["walks"].pop(m.group(1), None)
            print(f">>> walk {m.group(1)[:8]} saved (health id {body.get('healthId')})")
            return self.reply(204)
        self.error(404, "not_found")

    def do_PUT(self):
        if not self.authorised():
            return
        if self.path == "/v1/profile":
            STATE["profile"] = self.body()
            print(f">>> profile: {STATE['profile']}")
            return self.reply(204)
        if self.path == "/v1/routes":
            STATE["routes"] = (self.body() or {}).get("routes", [])
            print(f">>> routes: {[r['name'] for r in STATE['routes']]}")
            return self.reply(204)
        self.error(404, "not_found")

    def do_DELETE(self):
        if self.path == "/v1/pair":
            auth = self.headers.get("Authorization", "")
            STATE["tokens"].discard(auth[7:])
            print(">>> phone unpaired itself")
            return self.reply(204)
        self.error(404, "not_found")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--walks", type=int, default=len(SHAPES))
    args = ap.parse_args()
    for shape in SHAPES[: args.walks]:
        w = make_walk(*shape)
        STATE["walks"][w["summary"]["id"]] = w
    advert = subprocess.Popen(["dns-sd", "-R", MODEL, "_stride._tcp", "local", str(args.port),
                               "api=1", f"id={CONSOLE_ID}", f"model={MODEL}"],
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # A plain kill skips `finally`, which would leave the Bonjour advert running
    # with nothing behind it; turn SIGTERM into a normal exit.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    print(f">>> {MODEL} on port {args.port}, advertised as _stride._tcp, {len(STATE['walks'])} walks waiting")
    try:
        ThreadingHTTPServer(("0.0.0.0", args.port), Handler).serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        advert.terminate()


if __name__ == "__main__":
    main()
