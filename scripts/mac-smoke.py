#!/usr/bin/env python3
"""Exercise the compiled Mac app on a logged-in desktop. No provisioned services."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import plistlib
from pathlib import Path
import subprocess
import threading

root = Path(__file__).resolve().parents[1] / "build/mac"
app = root / "Build/Products/Debug-maccatalyst/ThrowingWood.app"
output = root / "screens"
output.mkdir(parents=True, exist_ok=True)
# This bundle exists only in the isolated Mac check app. A Release archive has
# neither this helper nor the code to load it.
bundle = app / "Contents/PlugIns/MacMenuCheck.bundle/Contents"
(bundle / "MacOS").mkdir(parents=True, exist_ok=True)
(bundle / "Info.plist").write_bytes(plistlib.dumps(dict(CFBundleExecutable="MacMenuCheck",
    CFBundleIdentifier="com.throwingwood.app.mac-check.menu", CFBundlePackageType="BNDL",
    NSPrincipalClass="MacMenuCheck")))
subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-module-name", "MacMenuCheck",
                "-emit-object", "scripts/mac-menu-check.swift", "-o", root / "menu.o"], check=True)
subprocess.run(["xcrun", "swiftc", "-Xlinker", "-bundle", root / "menu.o",
                "-o", bundle / "MacOS/MacMenuCheck"], check=True)
subprocess.run(["codesign", "--force", "--deep", "-s", "-", app], check=True)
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
    for move in ("1", "0"):
        subprocess.run([app / "Contents/MacOS/ThrowingWood"], env=dict(env, TW_MAC_MOVE=move),
                       timeout=55, check=True)
    server.shutdown()
if calls != ["/api/account/" + path for path in ("start", "verify")] + ["/api/account", "/api/account/signout"]:
    raise SystemExit("Account round trip incomplete: " + str(calls))
print("Mac shortcuts, window restore, controller, email login, profile, sign-out, practice throw and menu passed.", output)
