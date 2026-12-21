#!/usr/bin/env python3
"""The same plan for PRs and local checks. Unknown inputs compile every target."""
from functools import lru_cache
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ALL = {"kit", "iOS", "tvOS", "visionOS", "macOS"}
BASE = {"PieceSpecsTests", "ProtocolTests", "TimedThrowTests", "DesignTests", "ChipsTests",
        "GuestBackyardGamesTests", "RewardRecoveryTests", "BadgeBoardTests", "ServedBadgesTests",
        "WatchBadgesTests", "EmotesTests", "EmoteSoundsTests", "EmoteSoundTests", "ConformanceTests",
        "WordsContractTests"}
SCREENS = {"YourGamesCard": "YourGamesTests", "HowToCard": "HowToThrowTests",
           "MatchCards": "SceneTilesTests", "PickAScene": "SceneTilesTests",
           "BackyardLobby": "BackyardTests", "HomeShell": "HomeAccountChipTests",
           "YouTab": "ProfileRowsTests", "YouParts": "ProfileRowsTests",
           "YourPitches": "PitchCardPageTests", "YourPitchesPage": "PitchCardPageTests",
           "Locker": "ProfileRowsTests", "LobbySheets": "LobbyTests",
           "YourGames": "YourGamesTests", "ProfileRows": "ProfileRowsTests",
           "GiftCard": "GiftCardTests", "PitchLobby": "LobbyTests", "HowToThrow": "HowToThrowTests",
           "SceneTiles": "SceneTilesTests", "Backyard": "BackyardTests"}


# Fixtures whose readers are known: the renderer's
# snapshot scenes, loaded only through RendererTests' and SceneTests' own private
# fixture() and url(). Any other fixture selects its whole test target, since a fixture
# can be read through a helper or a path built at run time (drivingEngine()'s
# drive.lua), which no text search finds for sure.
SNAPSHOTS = {"grass", "sand", "snow", "mid-match", "plan"}
FIXTURE_READERS = {f"ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/{name}{suffix}":
                   {"RendererTests", "SceneTests"}
                   for name in SNAPSHOTS for suffix in (".json", "-ios.png")}


FIXTURE_READERS["ThrowingWoodKit/Tests/KubbPitchTests/Fixtures/pitch-transition.json"] = {"TwoEnginesTests"}


def readers(path):
    """The suites that read a changed fixture: its known readers, else (None) its whole
    target. A changed snapshot once selected all of KubbRendererTests, past the kit
    job's 10 minutes, and ConformanceTests stalled beside it."""
    return FIXTURE_READERS.get(path)


# Source names alone miss suites testing several collaborators. A new
# source without a known reader runs its module, including renamed suites.
READERS = {
    "PitchRenderer": {"RendererTests", "SceneTests"},
    "PitchController": {"PitchTests", "PitchClientTests", "TwoEnginesTests", "SlicedPitchTests"},
    "OnlinePitch": {"OnlineTests", "OnlineFlightTests", "WatcherCatchUpTests", "WatcherMidMatchTests"},
    "PitchSession": {"OnlineGamesTests", "SoloTests", "SoloReplayTests", "TwoEnginesSoloTests"},
    "AccountStore": {"AccountTests", "AppleAccountTests"},
}
MODULES = {"KubbEngineTests", "KubbPitchTests", "KubbRendererTests"}
# Full simulation runs can occupy the main actor beyond these suites' real
# deadlines. Run them once first, then run the complement on the same build.
CLOCKED = {"ConformanceTests", "PitchEmotesTests", "OneDeviceTests"}


@lru_cache(maxsize=1)
def declared():
    found = {}
    for target in MODULES:
        folder = Path("ThrowingWoodKit/Tests") / target
        found[target] = {name for file in folder.rglob("*.swift")
                         for name in re.findall(r"\b(?:class|struct|enum)\s+(\w+Tests)\b", file.read_text())}
    return found


def source_suites(path):
    module = path.split("/")[2] + "Tests"
    if module not in MODULES:
        return {"KubbEngineTests"} if module in ("CLuaTests", "CMuslTests") else MODULES
    if module == "KubbEngineTests":
        return {module}
    stem = Path(path).stem
    if stem in READERS:
        return READERS[stem]
    candidate = stem + "Tests"
    return {candidate} if candidate in declared()[module] else {module}


def plan(paths, broad=False):
    targets, suites, ui = set(), set(BASE), set()
    docs = bool(paths)
    if broad:
        docs = False
        suites.update(MODULES)
        ui.add("*")
        targets.update(ALL)
    if not paths:
        targets.update(ALL)
    for path in paths:
        if re.fullmatch(r"([^/]+|docs/.+)\.md", path):
            continue
        docs = False
        stem = Path(path).stem
        if path in ("ThrowingWood/MacSmoke.swift", "Config/ThrowingWoodMac.entitlements",
                    "ThrowingWood.xcodeproj/xcshareddata/xcschemes/ThrowingWoodMac.xcscheme",
                    "scripts/mac-build.sh", "scripts/mac-smoke.py", "scripts/mac-menu-check.swift",
                    "ThrowingWood/MacCommands.swift", "ThrowingWood/MacControls.swift",
                    "ThrowingWood/MacController.swift"):
            targets.add("macOS")
        elif path in ("scripts/iphone-ui.sh", "scripts/wait-for-job.sh", "scripts/smoke_device.py"):
            # The two-runner UI path, and the device choice every simulator job uses.
            targets.update(ALL if path == "scripts/smoke_device.py" else {"iOS"})
            ui.add("*")
        elif path.startswith(("ThrowingWood/", "ThrowingWoodUITests/")):
            if path.startswith("ThrowingWood/"):
                targets.add("macOS")
            targets.add("iOS")
            if path.startswith("ThrowingWoodUITests/"):
                # Test helpers and deleted files can affect any suite.
                ui.add(stem if re.fullmatch(r"\w+Tests", stem) and Path(path).is_file() else "*")
            elif stem in SCREENS:
                ui.add(SCREENS[stem])
        elif path.startswith(("ThrowingWoodTV/", "ThrowingWoodTVUITests/")):
            targets.add("tvOS")
        elif path.startswith(("ThrowingWoodVision/", "ThrowingWoodVisionUITests/")):
            targets.add("visionOS")
        elif path.startswith("PitchDisplay/"):
            targets.update(("iOS", "tvOS", "macOS"))
        elif path.startswith("ThrowingWoodKit/Tests/"):
            targets.add("kit")
            if path.endswith(".swift") and Path(path).is_file():
                names = re.findall(r"\b(?:class|struct|enum|extension)\s+(\w+Tests)\b", Path(path).read_text())
                suites.update(names or [path.split("/")[2]])
            elif "/Fixtures/conformance/" not in path and not path.endswith("/Fixtures/words.json"):
                suites.update(readers(path) or [path.split("/")[2]])
        elif path.startswith(("docs/", "tools/")) or path in ("scripts/vendor-engine.sh", "scripts/test-vendor-engine.sh"):
            continue
        else:
            targets.update(ALL)
            if path.startswith("ThrowingWoodKit/Sources/"):
                suites.update(source_suites(path))
                for name, suite in SCREENS.items():
                    if name in stem:
                        ui.add(suite)
    if vendor(paths, broad):
        targets.add("kit")  # the sync rollback test runs in the kit job
    unknown = (suites | CLOCKED) - MODULES - set.union(*declared().values())
    if unknown:
        raise ValueError("No Swift suite declared for " + ", ".join(sorted(unknown)))
    names = "|".join(sorted(suites))
    smoke = broad or any(p in (".github/workflows/test.yml", "scripts/smoke_device.py") for p in paths)
    return dict(docs=docs, targets=sorted(targets), suites=names, smoke=smoke, vendor=vendor(paths, broad),
                swift_filter=rf"(^|\.)({names})(\.|/)",
                clock_filter=rf"(^|\.)({'|'.join(sorted(CLOCKED))})(\.|/)" if broad else "",
                ui=sorted(ui))


# The sync rollback test (about 100 s) runs only when what it exercises changes.
VENDOR = ("scripts/vendor-engine.sh", "scripts/test-vendor-engine.sh", ".github/workflows/test.yml",
          "ThrowingWoodKit/Package.swift", "ThrowingWoodKit/Sources/KubbEngine/Engine/",
          "ThrowingWoodKit/Sources/KubbEngine/Engines/", "ThrowingWoodKit/Sources/KubbEngine/Supported.swift",
          "ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/")


def vendor(paths, broad=False):
    return broad or not paths or any(p.startswith(VENDOR) for p in paths)


def iphone_groups(ui):
    """Use one runner for small selections. Share one build for larger runs."""
    def only(names):
        return ["-only-testing:ThrowingWoodUITests/" + name for name in names]

    if "*" in ui:
        # Roughly half of the full suite by duration. The second runner takes
        # the complement, so new and renamed tests are always included.
        first = ["BackyardTests", "PitchCardPageTests", "ProfileRowsTests"]
        return [only(first), ["-skip-testing:ThrowingWoodUITests/" + name for name in first]]
    if len(ui) >= 5:
        return [only(ui[::2]), only(ui[1::2])]
    return [only(ui)] if ui else []


def workflow(selection):
    groups = iphone_groups(selection["ui"])
    targets = selection["targets"]
    # The Mac build rides with the kit tests when both run: one macOS runner fewer.
    other = [t for t in targets if t not in ("iOS", "macOS") or (t == "macOS" and "kit" not in targets)]
    if "kit" in targets and "macOS" in targets:
        other[other.index("kit")] = "kit+macOS"
    return dict(other=other,
                iphone="none" if "iOS" not in targets else ("build", "test", "split")[len(groups)],
                groups=[dict(number=i, flags=g) for i, g in enumerate(groups, 1)])


if __name__ == "__main__":
    files = subprocess.check_output(["git", "diff", "--name-only", "--no-renames", "-z",
                                     *sys.argv[1:]]).decode().split("\0")
    result = plan([p for p in files if p], broad=os.environ.get("BROAD") == "true")
    print(json.dumps(result))
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a") as out:
            for k, v in {**result, **workflow(result)}.items():
                print(k + "=" + (v if isinstance(v, str) else json.dumps(v)), file=out)
