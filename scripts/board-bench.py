#!/usr/bin/env python3
"""What drawing the pitch costs, measured while the real Mac app plays itself.

    scripts/board-bench.py build [--from <checkout>]
    scripts/board-bench.py run [--label c-engine] [--seconds 20] [--runs 3] [--window] [--only still,flight]
    scripts/board-bench.py table <results.json> [<results.json> ...]

`build` makes a Release build of the Mac app with the benchmark's hooks (DEBUG defined,
optimised as a shipped build is). `run` plays each game in turn and writes the middle run of
each to build/board-bench/<label>.json. A phone draws on its main thread in an upright window,
so that is what runs unless `--window` asks for the Mac's own large one. `--env NAME=VALUE`
is given to the app. No server is asked for anything: every address is a closed port here.
docs/RENDER.md "What the pitch costs" says what the numbers do and do not say about a phone.
"""
from __future__ import annotations

import argparse
import json
import os
import platform
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUNDLE = "com.throwingwood.app.bench"
# what is played: the app's TW_BENCH, its scene, whether the throw button presses itself
GAMES = {
    "still": ("still", "day", False),
    "still-night": ("still", "night", False),
    "aim": ("aim", "day", False),
    "flight": ("flight", "day", True),
    "game": ("game", "day", True),
    "many": ("many", "day", True),
}
COLUMNS = [
    ("draws", "draws/s", "{:.0f}"), ("cpu", "CPU ms/s", "{:.0f}"), ("main", "main ms/s", "{:.0f}"),
    ("cpuFrame", "CPU ms/draw", "{:.2f}"), ("mainFrame", "main ms/draw", "{:.2f}"),
    ("drawFrame", "draw call ms", "{:.2f}"), ("gpu", "GPU ms/s", "{:.0f}"),
    ("server", "WindowServer CPU ms/s", "{:.0f}"), ("serverGPU", "WindowServer GPU ms/s", "{:.0f}"),
    ("watts", "CPU W", "{:.2f}"), ("memory", "MB", "{:.0f}"), ("megapixels", "MP", "{:.2f}"),
]


def product(checkout: Path) -> Path:
    return checkout / "build/board-bench/dd/Build/Products/Release-maccatalyst/ThrowingWood.app"


def build(checkout: Path) -> None:
    subprocess.run(
        ["xcodebuild", "-quiet", "-project", "ThrowingWood.xcodeproj", "-scheme", "ThrowingWoodMac",
         "-configuration", "Release", "-derivedDataPath", "build/board-bench/dd",
         "-destination", f"platform=macOS,variant=Mac Catalyst,arch={platform.machine()}",
         "CODE_SIGNING_ALLOWED=NO", f"PRODUCT_BUNDLE_IDENTIFIER={BUNDLE}", "COMPILER_INDEX_STORE_ENABLE=NO",
         "SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG", "ONLY_ACTIVE_ARCH=YES", "build"],
        cwd=checkout, check=True)
    print(product(checkout))


def gpu(pid: int) -> float:
    """Seconds of GPU time the driver has counted for a process."""
    text = subprocess.run(["ioreg", "-r", "-c", "AGXDeviceUserClient", "-l", "-w0"],
                          capture_output=True, text=True, check=True).stdout
    total = 0
    for client in text.split("+-o AGXDeviceUserClient")[1:]:
        if re.search(rf'"IOUserClientCreator" = "pid {pid},', client):
            total += sum(map(int, re.findall(r'"accumulatedGPUTime"=(\d+)', client)))
    return total / 1e9


def cpu(pid: int) -> float:
    text = subprocess.run(["ps", "-o", "time=", "-p", str(pid)], capture_output=True, text=True, check=True).stdout
    seconds = 0.0
    for part in text.strip().split(":"):
        seconds = seconds * 60 + float(part)
    return seconds


def play(app: Path, name: str, seconds: float, window: bool, extra: dict[str, str]) -> dict:
    mode, scene, throws = GAMES[name]
    env = {k: v for k, v in os.environ.items() if not k.endswith("_URL")}
    env.update(TW_BENCH=mode, TW_BENCH_SCENE=scene, TW_BENCH_SECONDS=str(seconds), TW_TEST_THROW="best",
               API_DEV_PORT="1", PITCH_DEV_PORT="1", REELS_DEV_PORT="1", PITCH_SERVER_URL="ws://127.0.0.1:1",
               PITCH_API_URL="http://127.0.0.1:1/api/", REELS_URL="http://127.0.0.1:1", **extra)
    if throws:
        env["TW_TEST_PLAYS"] = "0.6"
    # a game it leaves unfinished must not turn up in the real app, or in the kit's tests
    home = tempfile.mkdtemp(prefix="board-bench-")
    env["CFFIXED_USER_HOME"] = home
    if not window:
        env["TW_BENCH_PHONE"] = "1"
    server = int(subprocess.run(["pgrep", "-x", "WindowServer"], capture_output=True, text=True, check=True).stdout.split()[0])
    with subprocess.Popen(
            [app / "Contents/MacOS/ThrowingWood", "-pitch.handTaught", "YES", "-ApplePersistenceIgnoreState", "YES"],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True) as run:
        try:
            time.sleep(12)
            first = (time.time(), cpu(server), gpu(server))
            time.sleep(max(4, min(seconds, 15) - 4))
            last = (time.time(), cpu(server), gpu(server))
            out, _ = run.communicate(timeout=seconds * 13 + 90)
        finally:
            if run.poll() is None:
                run.kill()
            shutil.rmtree(home, ignore_errors=True)
    line = next((x for x in out.splitlines() if x.startswith("BENCH ")), None)
    if not line:
        raise SystemExit(f"{name}: the app measured nothing.\n{out[-800:]}")
    row = json.loads(line[6:])
    took = last[0] - first[0]
    row.update(name=name, server=(last[1] - first[1]) / took * 1000, serverGPU=(last[2] - first[2]) / took * 1000)
    return row


def table(files: list[Path]) -> None:
    loaded = [(f.stem, json.loads(f.read_text())) for f in files]
    print("| Game | Build | " + " | ".join(c[1] for c in COLUMNS) + " |")
    print("| --- " * (len(COLUMNS) + 2) + "|")
    for game in GAMES:
        for label, rows in loaded:
            if row := rows["games"].get(game):
                print(f"| {game} | {label} | " + " | ".join(f.format(row.get(k, 0)) for k, _, f in COLUMNS) + " |")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="do", required=True)
    one = sub.add_parser("build")
    one.add_argument("--from", dest="checkout", type=Path, default=ROOT)
    two = sub.add_parser("run")
    two.add_argument("--from", dest="checkout", type=Path, default=ROOT)
    two.add_argument("--label", default="now")
    two.add_argument("--seconds", type=float, default=20)
    two.add_argument("--runs", type=int, default=3)
    two.add_argument("--window", action="store_true")
    two.add_argument("--only", default=",".join(GAMES))
    two.add_argument("--env", action="append", default=[])
    three = sub.add_parser("table")
    three.add_argument("files", type=Path, nargs="+")
    args = parser.parse_args()
    if args.do == "build":
        return build(args.checkout.resolve())
    if args.do == "table":
        return table(args.files)
    app = product(args.checkout.resolve())
    if not app.exists():
        sys.exit("Build it first: scripts/board-bench.py build")
    extra = dict(e.split("=", 1) for e in args.env)
    games = {}
    for name in args.only.split(","):
        rows = [play(app, name, args.seconds, args.window, extra) for _ in range(args.runs)]
        middle = statistics.median_low(r["cpu"] for r in rows)
        games[name] = next(r for r in rows if r["cpu"] == middle)
        games[name]["cpuRuns"] = [round(r["cpu"], 1) for r in rows]
        print(name, json.dumps(games[name]), flush=True)
    folder = ROOT / "build/board-bench"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / f"{args.label}.json").write_text(json.dumps(
        {"window": args.window, "seconds": args.seconds, "env": extra, "load": os.getloadavg()[0], "games": games}, indent=1))
    table([folder / f"{args.label}.json"])


if __name__ == "__main__":
    main()
