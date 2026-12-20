#!/usr/bin/env python3
"""The same plan for PRs and local checks. Unknown inputs compile every target."""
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


def readers(path):
    """The suites that read a changed fixture: its known readers, else (None) its whole
    target. A changed snapshot once selected all of KubbRendererTests, past the kit
    job's 10 minutes, and ConformanceTests stalled beside it."""
    return FIXTURE_READERS.get(path)


def plan(paths):
    targets, suites, ui = set(), set(BASE), set()
    docs = bool(paths)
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
        elif path == "scripts/iphone-ui.sh":
            targets.add("iOS")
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
                if path.startswith(("ThrowingWoodKit/Sources/CLua/", "ThrowingWoodKit/Sources/CMusl/",
                                    "ThrowingWoodKit/Sources/KubbEngine/")):
                    suites.add("KubbEngineTests")
                if re.fullmatch(r"\w+", stem):
                    suites.add(stem + "Tests")
                for name, suite in SCREENS.items():
                    if name in stem:
                        ui.add(suite)
    return dict(docs=docs, targets=sorted(targets), suites="|".join(sorted(suites)),
                ui=sorted(ui))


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
    return dict(other=[t for t in targets if t != "iOS"],
                iphone="none" if "iOS" not in targets else ("build", "test", "split")[len(groups)],
                groups=[dict(number=i, flags=g) for i, g in enumerate(groups, 1)])


if __name__ == "__main__":
    files = subprocess.check_output(["git", "diff", "--name-only", "--no-renames", "-z",
                                     *sys.argv[1:]]).decode().split("\0")
    result = plan([p for p in files if p])
    print(json.dumps(result))
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a") as out:
            for k, v in {**result, **workflow(result)}.items():
                print(k + "=" + (v if isinstance(v, str) else json.dumps(v)), file=out)
