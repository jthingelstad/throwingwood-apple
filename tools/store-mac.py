#!/usr/bin/env python3
"""The App Store's Mac pictures (docs/store/PICTURES.md): tools/store-mac.py <scenes> <folder> [name ...]

Runs the check app that scripts/mac-build.sh --check built, once for each picture, with a home
folder of its own, so no real match or account on this Mac is read or changed. Every service is
a port nothing listens on. It opens windows: run it when nobody is using the Mac."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

if len(sys.argv) < 3:
    sys.exit(__doc__)
scenes, out, only = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), sys.argv[3:]
app = Path(__file__).resolve().parents[1] / "build/mac/Build/Products/Debug-maccatalyst/ThrowingWood.app"
out.mkdir(parents=True, exist_ok=True)
MODES = {"baseball": ("baseball", "baseball"), "power": ("power", "power"), "race": ("speed", "kingrace"),
         "many": ("speed", "many"), "baseball-run": ("baseball", "baseball"), "power-bomb": ("power", "power"),
         "race-run": ("speed", "kingrace"), "many-run": ("speed", "many")}
failed = []
for name in ["home"] + sorted(f.stem for f in scenes.glob("*.json")):
    if only and name not in only:
        continue
    with tempfile.TemporaryDirectory() as home:
        env = {k: v for k, v in os.environ.items()
               if k not in ("PITCH_SERVER_URL", "PITCH_API_URL", "REELS_URL", "GAME_URL")}
        env.update(CFFIXED_USER_HOME=home, HOME=home, SOCIAL="accounts", API_DEV_PORT="1", PITCH_DEV_PORT="1",
                   REELS_DEV_PORT="1", TW_MAC_SMOKE=str(out), TW_MAC_STORE=name)
        card, mode = MODES.get(name, (None, None))
        kept = Path(home) / "Library/Application Support" / (f"solo-modes/{mode}.json" if mode else "solo-match.json")
        if name != "home":
            kept.parent.mkdir(parents=True)
            shutil.copyfile(scenes / (name + ".json"), kept)
        if card:
            env.update(TW_MAC_STORE_CARD=card, TW_MAC_STORE_MODE=mode)
        elif name == "park":
            env.update(TW_MAC_STORE_THROW="1")
        try:
            subprocess.run([app / "Contents/MacOS/ThrowingWood", "-pitch.finishedGame", "YES", "-pitch.handTaught",
                            "YES", "-pitch.throwsMade", "9", "-AppleLanguages", "(en)"], env=env, timeout=90, check=True)
            print(name, flush=True)
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
            failed.append(name)
            print(name, "failed:", error, flush=True)
if failed:
    sys.exit("Not made: " + ", ".join(failed))
