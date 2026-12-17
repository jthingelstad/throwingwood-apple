"""Build the offline Backyard and practice candidate, or play it on iOS Simulator."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DERIVED = ROOT / "build/field-preview"
IDENTIFIER = "com.throwingwood.app.fieldpractice"
APP = DERIVED / "Build/Products/Debug-iphonesimulator/ThrowingWood.app"


def stage(engine, dest):
    """Use the web bundle's exact sources, never a stale file beside them."""
    manifest = (engine / "engine.json").read_bytes()
    spec = json.loads(manifest)
    bundle = (engine / "sources.json").read_bytes()
    if spec["name"] != "kubb-engine" or not spec["version"].startswith("3.2."):
        raise ValueError("Expected a Kubb Engine 3.2 candidate")
    if hashlib.sha256(bundle).hexdigest() != spec["bundle"]["sha256"]:
        raise ValueError("Engine bundle and manifest disagree")
    sources = json.loads(bundle)
    if {name + ".lua" for name in sources} != set(spec["files"]):
        raise ValueError("Unexpected engine file list")
    for name, source in sources.items():
        path = dest / (name + ".lua")
        data = source.encode("utf-8")
        if not path.resolve().is_relative_to(dest) or hashlib.sha256(data).hexdigest() != spec["files"][name + ".lua"]:
            raise ValueError(f"Invalid engine source: {name}")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    (dest / "engine.json").write_bytes(manifest)
    return spec["bundle"]["sha256"]


def app_info():
    info = plistlib.loads((APP / "Info.plist").read_bytes())
    if info["CFBundleIdentifier"] != IDENTIFIER or info["DTPlatformName"] != "iphonesimulator":
        raise ValueError("Expected the isolated iOS Simulator candidate")
    return info


def build(engine):
    DERIVED.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DERIVED) as tmp:
        folder = Path(tmp) / "FieldPractice"
        digest = stage(engine, folder)
        subprocess.run(
            ["swift", "test", "--jobs", "2", "--filter", "developmentPieceProfile"],
            cwd=ROOT / "ThrowingWoodKit", check=True,
            env={**os.environ, "KUBB_DEVELOPMENT_ENGINE": str(folder), "KUBB_FIELD_PRACTICE": "1"},
        )
        subprocess.run([
            "xcodebuild", "-project", "ThrowingWood.xcodeproj", "-scheme", "ThrowingWood",
            "-configuration", "Debug", "-destination", "generic/platform=iOS Simulator",
            "-derivedDataPath", str(DERIVED), "-jobs", "2", "CODE_SIGNING_ALLOWED=NO",
            "OTHER_SWIFT_FLAGS=$(inherited) -DKUBB_FIELD_PREVIEW",
            f"PRODUCT_BUNDLE_IDENTIFIER={IDENTIFIER}", "build",
        ], cwd=ROOT, check=True)
        info = app_info()
        target = APP / folder.name
        if target.exists():
            shutil.rmtree(target)
        folder.rename(target)
        info.update(TWFieldDigest=digest, CFBundleDisplayName="Kubb RC")
        (APP / "Info.plist").write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
        verify_candidate()
        print(f"Offline candidate {digest}\n{APP}")


def simulator(family):
    devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "-j"]))["devices"]
    active = sum(d["state"] != "Shutdown" for group in devices.values() for d in group)
    choices = [
        (d["state"] == "Booted", tuple(map(int, runtime.split(".iOS-")[1].split("-"))), d["udid"])
        for runtime, group in devices.items() if ".iOS-" in runtime
        for d in group if d.get("isAvailable") and d["name"].startswith(family)
        and d["state"] in ("Booted", "Shutdown")
    ]
    if not choices:
        raise SystemExit(f"No available {family} simulator")
    booted, _, udid = max(choices)
    if not booted and active >= 2:
        raise SystemExit("Two simulators are already active. Close one before opening another.")
    return udid, booted


def verify_candidate():
    info = app_info()
    folder = APP / "FieldPractice"
    manifest = json.loads((folder / "engine.json").read_bytes())
    if info.get("TWFieldDigest") != manifest["bundle"]["sha256"]:
        raise ValueError("Rebuild the candidate before playing")
    sources = {}
    for name, expected in manifest["files"].items():
        path = folder / name
        if not name.endswith(".lua") or not path.resolve().is_relative_to(folder.resolve()):
            raise ValueError(f"Unexpected file {name}")
        data = path.read_bytes()
        if hashlib.sha256(data).hexdigest() != expected:
            raise ValueError(f"Rebuild the candidate to restore {name}")
        sources[name[:-4]] = data.decode("utf-8")
    # The development manifest lists files in the order of the web bundle.
    bundle = json.dumps(sources, separators=(",", ":"), ensure_ascii=False).encode()
    if hashlib.sha256(bundle).hexdigest() != info["TWFieldDigest"]:
        raise ValueError("Staged sources differ from the tested engine")
    return info["TWFieldDigest"]


def play(family):
    digest = verify_candidate()
    udid, booted = simulator(family)
    simctl = ["xcrun", "simctl"]
    try:
        subprocess.run([*simctl, "bootstatus", udid, "-b"], check=True)
        subprocess.run([*simctl, "install", udid, str(APP)], check=True)
        subprocess.run([*simctl, "launch", udid, IDENTIFIER], check=True)
        developer = Path(subprocess.check_output(["xcode-select", "-p"], text=True).strip())
        hub = developer.parent / "Applications/DeviceHub.app"
        if hub.is_dir():
            subprocess.run(["open", "-a", str(hub), f"devices://device/open?id={udid}"], check=True)
        else:
            subprocess.run(["open", "-a", "Simulator", "--args", "-CurrentDeviceUDID", udid], check=True)
        print(f"Offline candidate {digest[:12]} on {udid}")
    except BaseException:
        if not booted:
            subprocess.run([*simctl, "shutdown", udid])
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("engine", nargs="?", type=Path, help="output of node tools/development.mjs --field")
    mode.add_argument("--play", choices=("iPhone", "iPad"), help="open the existing candidate on Simulator")
    args = parser.parse_args()
    if args.play:
        play(args.play)
    else:
        build(args.engine)


if __name__ == "__main__":
    main()
