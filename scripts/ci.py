#!/usr/bin/env python3
"""The same plan for PRs and local checks. Unknown inputs compile every target."""
from functools import lru_cache
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ALL = {"kit", "iOS", "tvOS", "macOS"}
TESTS = Path("ThrowingWoodKit/Tests")
# A suite's tags, read from its @Suite(.tags(...)) (each test target's CITags.swift):
# everyChange runs on every kit change; fullMatch marks the whole matches through the
# pitch layers, the slowest part of the kit.
SUITE_TAGS = re.compile(r"@Suite\(((?:[^()]|\((?:[^()]|\([^()]*\))*\))*)\)"
                        r"(?:\s+@\w+(?:\([^()]*\))?)*\s+(?:final\s+)?(?:struct|class|enum)\s+(\w+Tests)\b")


@lru_cache(maxsize=1)
def tagged():
    found = {}
    for file in TESTS.rglob("*.swift"):
        for args, name in SUITE_TAGS.findall(file.read_text()):
            for group in re.findall(r"\.tags\(([^)]*)\)", args):
                for tag in re.findall(r"\.(\w+)", group):
                    found.setdefault(tag, set()).add(name)
    return found


def tag(name):
    return tagged().get(name, set())


def annotated(folder, key, whole_file):
    """`// ci-<key>: A B` in a test file: changes to the app or kit files A and B run the
    suites the file declares (whole_file), or else the first suite declared below it."""
    found = {}
    for file in Path(folder).rglob("*.swift"):
        text = file.read_text()
        declared_here = r"\b(?:class|struct|enum)\s+(\w+Tests)\b"
        for line in re.finditer(rf"(?m)^// ci-{key}: (.+)$", text):
            if whole_file:
                suites = set(re.findall(declared_here, text))
            else:
                after = re.search(declared_here, text[line.end():])
                if not after:
                    raise ValueError(f"{file}: no suite after // ci-{key}")
                suites = {after[1]}
            for name in line[1].split():
                found.setdefault(name, set()).update(suites)
    return found


@lru_cache(maxsize=1)
def screens():
    """App files (by stem) and the UI suites that cover them."""
    return annotated("ThrowingWoodUITests", "screens", whole_file=True)


# Fixtures whose readers are known: the renderer's
# snapshot scenes, loaded only through RendererTests' and SceneTests' own private
# fixture() and url(). Any other fixture selects its whole test target, since a fixture
# can be read through a helper or a path built at run time (drivingEngine()'s
# drive.lua), which no text search finds for sure.
SNAPSHOTS = {"grass", "sand", "snow", "mid-match", "plan"}
FIXTURE_READERS = {f"ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/{name}{suffix}":
                   {"RendererTests", "SceneTests"}
                   for name in SNAPSHOTS for suffix in (".json", "-ios.png")}


FIXTURE_READERS.update({f"ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/upgrade/{version}/{name}": {"UpgradeTests"}
                        for version in ("3.2", "3.3")
                        for name in ("defaults.plist", "solo-match.json", "solo-match-trail.jsonl", "solo-match-finished.json")})


def readers(path):
    """The suites that read a changed fixture: its known readers, else (None) its whole
    target. A changed snapshot once selected all of KubbRendererTests, past the kit
    job's 10 minutes, and ConformanceTests stalled beside it."""
    return FIXTURE_READERS.get(path)


# Source names alone miss suites testing several collaborators: a reader's file names
# the sources it covers with `// ci-reads:`. A new source without a known reader runs
# its module, including renamed suites.
@lru_cache(maxsize=1)
def readers_of():
    return annotated(TESTS, "reads", whole_file=False)


MODULES = {"KubbEngineTests", "KubbPitchTests", "KubbRendererTests"}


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
        return {"KubbEngineTests"} if module in ("CLuaTests", "CMuslTests", "CKubbPhysicsTests") else MODULES
    if module == "KubbEngineTests":
        return {module}
    stem = Path(path).stem
    if stem in readers_of():
        return readers_of()[stem]
    candidate = stem + "Tests"
    return {candidate} if candidate in declared()[module] else {module}


# Folders outside the kit whose files some kit suites read as text (SettingsScopesTests lists
# every text field in ThrowingWood/). Found in the test files, so a new reader needs no list.
APP_FOLDERS = ("ThrowingWood", "ThrowingWoodTV", "PitchDisplay", "ThrowingWoodUITests", "ThrowingWoodTVUITests")


@lru_cache(maxsize=1)
def app_readers():
    """Each app folder, the kit suites that read its files and the paths they name there. A kit
    test reaches a file outside its bundle only from its own #filePath, and names the folder in a
    string: alone (any file there may be read) or with the path of the one it reads."""
    found = {folder: {} for folder in APP_FOLDERS}
    for file in TESTS.rglob("*.swift"):
        text = file.read_text()
        if "#filePath" not in text:
            continue
        suites = set(re.findall(r"\b(?:class|struct|enum)\s+(\w+Tests)\b", text))
        for folder in APP_FOLDERS:
            named = re.findall(rf'["/]({folder}(?:/[^"\\\n]*)?)["\\]', text)
            if not named and re.search(rf'["/]{folder}["/]', text):
                named = [folder]
            if named:
                # a helper with no suite of its own may serve any suite of its target
                for suite in suites or {file.relative_to(TESTS).parts[0]}:
                    found[folder].setdefault(suite, set()).update(named)
    return found


def reading(path):
    """The kit suites that may read this app file."""
    return {suite for suite, named in app_readers().get(path.split("/")[0], {}).items()
            if path.startswith(tuple(named))}


# Scripts no build or test on a pull request's Macs runs. scripts/test-ci.py, on Linux,
# checks the release ones.
RELEASE_ONLY = {"scripts/" + name for name in (
    "asc.swift", "check-apple-signin.py", "check-mac-export.py", "check-release.py", "local-check.sh",
    "release-status.sh", "screen-words.py", "testflight.sh", "test-watch.sh")}
# The linters' own files: the `checks` job runs them, on Linux.
LINTER = (".swiftlint.yml", ".swiftlint-baseline.json", "ruff.toml", "scripts/lint.sh", "scripts/lint-tools.sh")
# What plays the screen tests on a Mac (docs/AGENT-REFERENCE.md "Continuous integration").
SCREEN_TOOLS = ("scripts/smoke_device.py", "scripts/ui-lane.sh", "scripts/ui_record.py")
DISPLAY_APPS = ("ThrowingWoodTV/", "ThrowingWoodTVUITests/", "PitchDisplay/")


def anchored(names):
    return rf"(^|\.)({'|'.join(sorted(names))})(\.|/)"


# Each suite's seconds alone on a Mac (`swift test --no-parallel`, 2026-12-24; its
# "Suite X passed after" line). A suite not listed costs 1; one that is gone is ignored.
COSTS = Path(__file__).with_name("kit-costs.json")
# Most of the kit's tests queue for one process's main actor, so one `swift test` leaves
# most of a runner idle: a runner plays its suites in LANES processes side by side
# (scripts/kit-tests.sh).
LANES = 3
RUNNER_SECONDS = 300  # a kit runner's share of those seconds, over its lanes
KIT_RUNNERS_MAX = 3  # the account has five macOS runners for every job
VENDOR_SECONDS = 90  # the sync rollback test, a lane's work on one kit runner


@lru_cache(maxsize=1)
def costs():
    return json.loads(COSTS.read_text())


def packed(cost, count):
    """The items of `cost` in `count` disjoint sets: heaviest first, each into the
    lightest so far."""
    bins = [[0, []] for _ in range(count)]
    for name in sorted(cost, key=lambda n: (-cost[n], n)):
        least = min(bins, key=lambda b: b[0])
        least[0] += cost[name]
        least[1].append(name)
    return [names for _, names in bins if names]


def kit_runners(suites, vendor=False):
    """A selection's kit runners. Each is its lanes' test filters and whether it runs the
    sync rollback test; together the lanes are exactly the selection, no suite twice."""
    module = {name: target for target, names in declared().items() for name in names}
    chosen = {n: costs().get(n, 1) for n in module if n in suites or module[n] in suites}
    whole = suites & MODULES
    if not whole:
        chosen = {n: costs().get(n, 1) for n in suites}
    if vendor:
        chosen[""] = VENDOR_SECONDS
    count = min(KIT_RUNNERS_MAX, max(1, -(-sum(chosen.values()) // RUNNER_SECONDS)))
    runners = []
    for names in packed(chosen, count):
        rollback = "" in names
        lanes = packed({n: chosen[n] for n in names if n}, LANES)
        runners.append(dict(lanes=[anchored(lane) for lane in lanes], vendor=rollback))
    if whole:
        # A module's tests outside any suite, which no suite's name selects:
        # "KubbPitchTests.name()", where a suite's is "KubbPitchTests.Suite/name()".
        runners[-1]["lanes"][-1] += rf"|^({'|'.join(sorted(whole))})\.[^./]+\("
    return runners


def plan(paths, broad=False):
    targets, suites, ui = set(), set(tag("everyChange")), set()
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
        if readers_here := reading(path):
            targets.add("kit")
            suites.update(readers_here)
        if path in ("ThrowingWood/MacSmoke.swift", "Config/ThrowingWoodMac.entitlements",
                    "ThrowingWood.xcodeproj/xcshareddata/xcschemes/ThrowingWoodMac.xcscheme",
                    "scripts/mac-build.sh", "scripts/mac-smoke.py", "scripts/mac-menu-check.swift",
                    "ThrowingWood/MacCommands.swift", "ThrowingWood/MacControls.swift",
                    "ThrowingWood/MacController.swift"):
            targets.add("macOS")
        elif path in SCREEN_TOOLS:
            ui.add("*")
        elif path.startswith(("ThrowingWood/", "ThrowingWoodUITests/")):
            if path.startswith("ThrowingWood/"):
                targets.add("macOS")
            targets.add("iOS")
            if path.startswith("ThrowingWoodUITests/"):
                # Test helpers and deleted files can affect any suite.
                ui.add(stem if re.fullmatch(r"\w+Tests", stem) and Path(path).is_file() else "*")
            elif stem in screens():
                ui.update(screens()[stem])
        elif path.startswith(("ThrowingWoodTV/", "ThrowingWoodTVUITests/")):
            targets.add("tvOS")
        elif path.startswith("PitchDisplay/"):
            targets.update(("iOS", "tvOS", "macOS"))
        elif path.startswith("ThrowingWoodKit/Tests/"):
            targets.add("kit")
            if path.endswith(".swift") and Path(path).is_file():
                names = re.findall(r"\b(?:class|struct|enum|extension)\s+(\w+Tests)\b", Path(path).read_text())
                suites.update(names or [path.split("/")[2]])
            elif "/Fixtures/conformance/" not in path and not path.endswith("/Fixtures/words.json"):
                suites.update(readers(path) or [path.split("/")[2]])
        elif path.startswith(("docs/", "tools/")) or path in RELEASE_ONLY or path in LINTER or path in (
                "scripts/vendor-engine.sh", "scripts/test-vendor-engine.sh"):
            continue
        else:
            targets.update(ALL)
            if path.startswith("ThrowingWoodKit/Sources/"):
                suites.update(source_suites(path))
                covering = [suites for name, suites in screens().items() if name in stem]
                # What draws a game but is named by no screen test: the suites that name the
                # module, which show a game of each mode.
                if not covering and path.endswith(".swift"):
                    covering = [screens().get(path.split("/")[2], set())]
                ui.update(*covering)
    if vendor(paths, broad):
        targets.add("kit")  # the sync rollback test runs in the kit job
    unknown = suites - MODULES - set.union(*declared().values())
    if unknown:
        # A comment or tag that names a suite that is gone: run more, never fail.
        print("::warning::No Swift suite declared for " + ", ".join(sorted(unknown))
              + ": every kit suite runs", file=sys.stderr)
        suites = (suites - unknown) | MODULES
    names = "|".join(sorted(suites))
    # A TV app change plays the TV's start screen (the release suite plays all its tests).
    smoke = broad or any(p.startswith(DISPLAY_APPS + SCREEN_TOOLS) for p in paths)
    return dict(docs=docs, targets=sorted(targets), suites=names, smoke=smoke, vendor=vendor(paths, broad),
                swift_filter=anchored(suites), kit_runners=kit_runners(suites, vendor(paths, broad)),
                ui=sorted(ui))


# The sync rollback test (about 100 s) runs only when what it exercises changes.
VENDOR = ("scripts/vendor-engine.sh", "scripts/test-vendor-engine.sh", ".github/workflows/test.yml",
          "ThrowingWoodKit/Package.swift", "ThrowingWoodKit/Sources/KubbEngine/Engine/",
          "ThrowingWoodKit/Sources/KubbEngine/Engines/", "ThrowingWoodKit/Sources/KubbEngine/Supported.swift",
          "ThrowingWoodKit/Sources/CKubbPhysics/native/", "ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/")


def vendor(paths, broad=False):
    return broad or not paths or any(p.startswith(VENDOR) for p in paths)


def screen_tests(selection):
    """What scripts/ui-lane.sh changed plays on a Mac before a merge: a list of (target,
    xcodebuild flags). No flags is the whole bundle."""
    lanes = []
    ui = selection["ui"]
    if ui:
        lanes.append(("iOS", [] if "*" in ui else [f"-only-testing:ThrowingWoodUITests/{s}" for s in ui]))
    if selection["smoke"]:
        lanes.append(("tvOS", ["-only-testing:ThrowingWoodTVUITests/StartTests"]))
    return lanes


def workflow(selection):
    targets = selection["targets"]
    mac = []
    if "kit" in targets:
        kit = selection["kit_runners"]
        mac += [dict(name="kit" if len(kit) == 1 else f"kit {n}", kit=runner, apps="")
                for n, runner in enumerate(kit, 1)]
    # The apps share a runner, since each starts from the base branch's saved build. All
    # three together mean the kit or a build setting changed: more to compile, two runners.
    apps = [t for t in ("iOS", "macOS", "tvOS") if t in targets]
    for share in [apps[:1], apps[1:]] if len(apps) == 3 else [apps]:
        if share:
            mac.append(dict(name=" and ".join(share), kit=None, apps=" ".join(share)))
    return dict(mac=mac, screens=bool(screen_tests(selection)))


if __name__ == "__main__":
    files = subprocess.check_output(["git", "diff", "--name-only", "--no-renames", "-z",
                                     *sys.argv[1:]]).decode().split("\0")
    result = plan([p for p in files if p], broad=os.environ.get("BROAD") == "true")
    print(json.dumps(result))
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a") as out:
            for k, v in {**result, **workflow(result)}.items():
                print(k + "=" + (v if isinstance(v, str) else json.dumps(v)), file=out)
