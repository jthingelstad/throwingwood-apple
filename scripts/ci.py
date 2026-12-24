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
FIXTURE_READERS["ThrowingWoodKit/Tests/KubbPitchTests/Fixtures/pitch-transition.json"] = {"TwoEnginesTests"}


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
        return {"KubbEngineTests"} if module in ("CLuaTests", "CMuslTests") else MODULES
    if module == "KubbEngineTests":
        return {module}
    stem = Path(path).stem
    if stem in readers_of():
        return readers_of()[stem]
    candidate = stem + "Tests"
    return {candidate} if candidate in declared()[module] else {module}


DISPLAY_APPS = ("ThrowingWoodTV/", "ThrowingWoodTVUITests/", "PitchDisplay/")


def anchored(names):
    return rf"(^|\.)({'|'.join(sorted(names))})(\.|/)"


# Each suite's seconds on a CI runner: its serial time on a Mac (`swift test --no-parallel
# --xunit-output`, 2026-12-21) times its module's CI factor (engine 0.74, pitch 1.5,
# renderer 2.0, measured from the kit runners' own times). A suite not listed costs 1.
COSTS = Path(__file__).with_name("kit-costs.json")
SHARD_SECONDS = 240  # a runner's share: with its ~2 minutes of set-up and build, under five
SHARDS_MAX = 4  # kit runners at most: the account has five macOS runners for every job
VENDOR_SECONDS = 120  # the sync rollback test, packed like a suite onto one kit runner


@lru_cache(maxsize=1)
def costs():
    return json.loads(COSTS.read_text())


def kit_shards(suites, vendor=False):
    """A selection that takes in a whole test module (the broad run, a test helper's change)
    and costs more than one runner's share runs on up to four runners at once: its suites
    (and the sync rollback test, when it runs) packed heaviest first into the runner with
    the least so far, each runner its own disjoint list. Anything else stays on one runner
    (an empty list). Each part is (filter, runs the rollback test)."""
    if not suites & MODULES:
        return []
    module = {name: target for target, names in declared().items() for name in names}
    chosen = sorted((n for n in module if n in suites or module[n] in suites),
                    key=lambda n: (-costs().get(n, 1), n))
    cost = {n: costs().get(n, 1) for n in chosen}
    if vendor:
        cost[None] = VENDOR_SECONDS
    total = sum(cost.values())
    count = min(SHARDS_MAX, -(-total // SHARD_SECONDS))
    if count < 2:
        return []
    bins = [[0, set()] for _ in range(count)]
    for name in sorted(cost, key=lambda n: (-cost[n], n or "")):
        least = min(bins, key=lambda b: b[0])
        least[0] += cost[name]
        least[1].add(name)
    return [(anchored(names - {None}), None in names) for _, names in bins]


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
        elif path.startswith(("docs/", "tools/")) or path in ("scripts/vendor-engine.sh", "scripts/test-vendor-engine.sh"):
            continue
        else:
            targets.update(ALL)
            if path.startswith("ThrowingWoodKit/Sources/"):
                suites.update(source_suites(path))
                for name, covering in screens().items():
                    if name in stem:
                        ui.update(covering)
    if vendor(paths, broad):
        targets.add("kit")  # the sync rollback test runs in the kit job
    unknown = (suites | tag("fullMatch")) - MODULES - set.union(*declared().values())
    if unknown:
        raise ValueError("No Swift suite declared for " + ", ".join(sorted(unknown)))
    names = "|".join(sorted(suites))
    # A TV app change runs its smoke test: the TV app has no other UI test
    # on a pull request (the release suite runs all of them).
    smoke = broad or any(p in (".github/workflows/test.yml", "scripts/smoke_device.py")
                         or p.startswith(DISPLAY_APPS) for p in paths)
    return dict(docs=docs, targets=sorted(targets), suites=names, smoke=smoke, vendor=vendor(paths, broad),
                swift_filter=anchored(suites), kit_shards=kit_shards(suites, vendor(paths, broad)),
                ui=sorted(ui))


# The sync rollback test (about 100 s) runs only when what it exercises changes.
VENDOR = ("scripts/vendor-engine.sh", "scripts/test-vendor-engine.sh", ".github/workflows/test.yml",
          "ThrowingWoodKit/Package.swift", "ThrowingWoodKit/Sources/KubbEngine/Engine/",
          "ThrowingWoodKit/Sources/KubbEngine/Engines/", "ThrowingWoodKit/Sources/KubbEngine/Supported.swift",
          "ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/")


def vendor(paths, broad=False):
    return broad or not paths or any(p.startswith(VENDOR) for p in paths)


# The longest iPhone suites, about five minutes each on a CI runner. After a slow
# nine minute build two of them do not fit one runner's 20 minutes (#441), so together they
# are shared out as a larger run is, one on each.
LONG_UI = {"DevelopmentGameTests", "ModeLookTests", "ProfileRowsTests"}


def iphone_groups(ui):
    """Use one runner for small selections. Share one build for larger runs."""
    def only(names):
        return ["-only-testing:ThrowingWoodUITests/" + name for name in names]

    if "*" in ui:
        # Roughly half of the full suite by duration. The second runner takes
        # the complement, so new and renamed tests are always included.
        first = ["BackyardTests", "PitchCardPageTests", "ProfileRowsTests"]
        return [only(first), ["-skip-testing:ThrowingWoodUITests/" + name for name in first]]
    if len(ui) >= 5 or len(LONG_UI & set(ui)) > 1:
        ui = sorted(ui, key=lambda name: (name not in LONG_UI, name))
        return [only(ui[::2]), only(ui[1::2])]
    return [only(ui)] if ui else []


def workflow(selection):
    groups = iphone_groups(selection["ui"])
    targets = selection["targets"]
    # The Mac build has a runner of its own: on the kit's runner its two to three minutes
    # came after the kit's, and a KubbPitch change's job ran six minutes, not three.
    other = [t for t in targets if t != "iOS"]
    # Each kit runner's suites, by its part of the target ("kit", or "kit:1" and on).
    kit = {"kit": selection.get("swift_filter", "")}
    vendor_part = "kit"
    shards = selection.get("kit_shards") or []
    if shards and "kit" in other:
        i = other.index("kit")
        names = [f"kit:{n}" for n in range(1, len(shards) + 1)]
        other[i:i + 1] = names
        kit = {name: f for name, (f, _) in zip(names, shards)}
        vendor_part = next((name for name, (_, v) in zip(names, shards) if v), names[0])
    return dict(other=other, kit_filters=kit, vendor_part=vendor_part,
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
