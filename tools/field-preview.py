"""Build the local five-Kubb practice pitch for iOS Simulator. No install."""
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


def stage(engine, dest):
    """Use the web bundle's exact sources, never a stale file beside them."""
    manifest = (engine / "engine.json").read_bytes()
    spec = json.loads(manifest)
    bundle = (engine / "sources.json").read_bytes()
    if spec["name"] != "kubb-engine" or hashlib.sha256(bundle).hexdigest() != spec["bundle"]["sha256"]:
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path, help="output of node tools/development.mjs --field")
    args = parser.parse_args()
    DERIVED.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DERIVED) as tmp:
        folder = Path(tmp) / "FieldPractice"
        digest = stage(args.engine, folder)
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
        app = DERIVED / "Build/Products/Debug-iphonesimulator/ThrowingWood.app"
        info = plistlib.loads((app / "Info.plist").read_bytes())
        if info["CFBundleIdentifier"] != IDENTIFIER or info["DTPlatformName"] != "iphonesimulator":
            raise ValueError("Expected the isolated field practice simulator product")
        target = app / folder.name
        if target.exists():
            shutil.rmtree(target)
        folder.rename(target)
        print(f"Field practice {digest}\n{app}")


if __name__ == "__main__":
    main()
