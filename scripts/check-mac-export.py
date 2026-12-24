"""Fail before upload if the exported Mac app is not signed as the App Store needs it.

    python3 scripts/check-mac-export.py <ThrowingWood.app from the exported package>

The archive is signed for development (development push, get-task-allow). The export
signs it again for the App Store, so its own signature and profile are checked here.
"""
from pathlib import Path
import plistlib
import subprocess
import sys


APP = "com.throwingwood.app"
SIGN_IN = "com.apple.developer.applesignin"
PUSH = ("aps-environment", "com.apple.developer.aps-environment")
STORE = ("Authority=Apple Distribution", "Authority=3rd Party Mac Developer Application")
ENTITLEMENTS = Path(__file__).resolve().parents[1] / "Config/ThrowingWoodMac-Apple.entitlements"


def check(app, read=subprocess.check_output):
    declared = plistlib.loads(ENTITLEMENTS.read_bytes())
    profile = plistlib.loads(read(["security", "cms", "-D", "-i",
                                   str(app / "Contents/embedded.provisionprofile")]))
    if profile.get("ProvisionedDevices") or profile.get("ProvisionsAllDevices"):
        raise ValueError("The Mac profile is for named devices, not the App Store")
    if profile["Entitlements"].get(SIGN_IN) != ["Default"]:
        raise ValueError("The store profile does not allow Sign in with Apple")
    for arch in ("arm64", "x86_64"):
        about = read(["codesign", "-dvv", "--arch", arch, str(app)], stderr=subprocess.STDOUT).decode()
        if not any(line.startswith(STORE) for line in about.splitlines()):
            raise ValueError(f"Not signed for App Store distribution on {arch}")
        signed = plistlib.loads(read(["codesign", "-d", "--arch", arch, "--entitlements", "-",
                                      "--xml", str(app)], stderr=subprocess.DEVNULL))
        identifier = signed.get("com.apple.application-identifier") or signed.get("application-identifier") or ""
        if identifier.partition(".")[2] != APP:
            raise ValueError(f"Wrong application identifier on {arch}")
        if signed.get("get-task-allow") or signed.get("com.apple.security.get-task-allow"):
            raise ValueError(f"The exported Mac app still allows debugging on {arch}")
        push = [signed[key] for key in PUSH if key in signed]
        if not push or set(push) != {"production"}:
            raise ValueError(f"The exported Mac app does not use production push on {arch}")
        for key, value in declared.items():
            if key not in PUSH and signed.get(key) != value:
                raise ValueError(f"The exported Mac app lacks {key} on {arch}")


if __name__ == "__main__":
    try:
        check(Path(sys.argv[1]))
    except ValueError as error:
        sys.exit(str(error))
    print("The exported Mac app is signed for the App Store")
