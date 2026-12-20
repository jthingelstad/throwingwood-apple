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


def readers(path):
    """The suites in a fixture's test target that load it by name: a test file that
    names "plan" reads Fixtures/plan.json and plan-ios.png. Whole target when none
    does (a changed fixture once selected all of KubbRendererTests, past the kit
    job's 10 minutes)."""
    parts = Path(path).parts
    target = Path(*parts[:3])
    folder = "/".join(parts[3:-1])  # Fixtures, or Fixtures/solo
    stem = Path(path).name.split(".")[0]
    names = [stem]
    while "-" in names[-1]:
        names.append(names[-1].rsplit("-", 1)[0])
    # by its bare name ("plan"), by its path ("Fixtures/solo/advantage"), or, for a
    # fixture in a folder of its own, by that folder (a name passed in a variable)
    marks = [f'"{name}"' for name in names] + [f"{folder}/{name}" for name in names]
    if folder != "Fixtures":
        marks.append(f'"{folder}"')
    found = set()
    for source in sorted(target.rglob("*.swift")):
        text = source.read_text()
        if any(mark in text for mark in marks):
            found.update(re.findall(r"\b(?:class|struct|enum|extension)\s+(\w+Tests)\b", text))
    return found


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
