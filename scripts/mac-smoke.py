#!/usr/bin/env python3
"""Exercise the compiled Mac app on a logged-in desktop. No provisioned services."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import threading

root = Path(__file__).resolve().parents[1] / "build/mac"
app = root / "Build/Products/Debug-maccatalyst/ThrowingWood.app"
output = root / "screens"
output.mkdir(parents=True, exist_ok=True)
calls = []
email = "player" + "@example.invalid"
account = {"id": "fixture", "email": email, "card": {"name": "Tall Pine", "king": "snow"}}


class Local(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        self.respond(self.path == "/api/account" and self.authenticated())

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        if self.path in ("/api/account/start", "/api/account/verify"):
            fields = json.loads(body)
            ok = fields.get("email") == email
            if self.path.endswith("/verify"):
                ok = ok and fields.get("code") == "123456" and "/api/account/start" in calls
            self.respond(ok)
        else:
            self.respond(self.path == "/api/account/signout" and self.authenticated())

    def authenticated(self):
        return self.headers.get("Cookie") == "tw_session=fixture.local"

    def respond(self, ok):
        if ok:
            calls.append(self.path)
        self.send_response(200 if ok else 404)
        self.send_header("Content-Type", "application/json")
        if ok and self.path.endswith("/verify"):
            self.send_header("Set-Cookie", "tw_session=fixture.local; HttpOnly; Path=/")
        self.end_headers()
        self.wfile.write(json.dumps({"account": account} if ok else {}).encode())


class Loopback(ThreadingHTTPServer):
    # No reverse DNS lookup of the host name on startup.
    def server_bind(self):
        from socketserver import TCPServer
        TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address


with Loopback(("127.0.0.1", 0), Local) as server:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    env = os.environ.copy()
    for name in ("PITCH_SERVER_URL", "PITCH_API_URL", "REELS_URL", "GAME_URL"):
        env.pop(name, None)
    env.update(SOCIAL="accounts,pitches,badges,chips,emotes", TW_MAC_SMOKE=str(output),
               API_DEV_PORT=str(server.server_port), REELS_DEV_PORT=str(server.server_port))
    subprocess.run([app / "Contents/MacOS/ThrowingWood"], env=env, timeout=40, check=True)
    server.shutdown()
if calls != ["/api/account/" + path for path in ("start", "verify")] + ["/api/account", "/api/account/signout"]:
    raise SystemExit("Account round trip incomplete: " + str(calls))
print("Mac home, email login, profile, sign-out, practice throw and menu passed.", output)
