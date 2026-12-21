"""Fail before export if the native account button cannot use Sign in with Apple."""
from pathlib import Path
import plistlib
import subprocess
import sys


KEY = "com.apple.developer.applesignin"


def check(platform, app, read=subprocess.check_output):
    if platform not in ("iOS", "macOS"):
        raise ValueError("Expected iOS or Mac Catalyst")
    mac = platform == "macOS"
    root = app / "Contents" if mac else app
    info = plistlib.loads((root / "Info.plist").read_bytes())
    if info.get("CFBundleIdentifier") != "com.throwingwood.app" or info.get("TWAppleSignIn") != "YES":
        raise ValueError("Sign in with Apple is missing from the archived app configuration")
    profile = root / ("embedded.provisionprofile" if mac else "embedded.mobileprovision")
    entitlements = plistlib.loads(read(["security", "cms", "-D", "-i", str(profile)]))["Entitlements"]
    if entitlements.get(KEY) != ["Default"]:
        raise ValueError("The archive profile does not allow Sign in with Apple")
    for arch in (["arm64", "x86_64"] if mac else ["arm64"]):
        signed = plistlib.loads(read(["codesign", "-d", "--arch", arch, "--entitlements", "-",
                                      "--xml", str(app)], stderr=subprocess.DEVNULL))
        if signed.get(KEY) != ["Default"]:
            raise ValueError(f"Missing Sign in with Apple entitlement on {arch}")


if __name__ == "__main__":
    check(sys.argv[1], Path(sys.argv[2]))
