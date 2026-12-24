import importlib.util
from pathlib import Path
import tempfile
from unittest.mock import patch
from ci import plan, workflow, ALL, FIXTURE_READERS
from smoke_device import destination

available = {
    "com.apple.CoreSimulator.SimRuntime.tvOS-26-2": [{"name": "Apple TV 4K", "udid": "old"}],
    "com.apple.CoreSimulator.SimRuntime.tvOS-26-10": [
        {"name": "Apple TV 4K (3rd generation)", "udid": "tv"},
        {"name": "Apple TV 4K (3rd generation) (at 1080p)", "udid": "hd"},
        {"name": "Apple TV 4K (4th generation)", "udid": "missing", "isAvailable": False}],
}
assert destination("tvOS", available) == "tv"
try:
    destination("tvOS", {})
except ValueError:
    pass
else:
    raise AssertionError("missing simulators must not silently skip the smoke test")
assert plan([], broad=True)["smoke"]
assert plan([".github/workflows/test.yml"])["smoke"]
assert plan(["scripts/smoke_device.py"])["smoke"]
assert not plan(["ThrowingWood/GameView.swift"])["smoke"]
for path in ("ThrowingWoodTV/X.swift", "ThrowingWoodTVUITests/StartTests.swift",
             "PitchDisplay/DisplayHome.swift"):
    assert plan([path])["smoke"], path
assert not plan(["ThrowingWoodKit/Sources/KubbPitch/Emotes.swift"])["smoke"]

assert plan(["docs/test.md"])["targets"] == []
assert plan(["ThrowingWoodTV/X.swift"])["targets"] == ["tvOS"]
assert "visionOS" not in ALL
assert "ThrowingWoodVision" not in Path("ThrowingWood.xcodeproj/project.pbxproj").read_text()
assert not Path("ThrowingWood.xcodeproj/xcshareddata/xcschemes/ThrowingWoodVision.xcscheme").exists()
assert "visionOS" not in plan([], broad=True)["targets"]
assert set(plan(["PitchDisplay/view.swift"])["targets"]) == {"iOS", "tvOS", "macOS"}
assert plan(["ThrowingWood/GameView.swift"])["targets"] == ["iOS", "macOS"]
assert plan(["ThrowingWoodUITests/YourGamesTests.swift"])["targets"] == ["iOS"]
assert plan(["scripts/mac-build.sh", "ThrowingWood/MacSmoke.swift"])["targets"] == ["macOS"]
assert plan(["scripts/mac-menu-check.swift", "ThrowingWood/MacCommands.swift",
             "ThrowingWood/MacControls.swift", "ThrowingWood/MacController.swift"])["targets"] == ["macOS"]
for names in ([], ["config"], ["docs/test.md", "build.yml"]):
    assert set(plan(names)["targets"]) == ALL
assert plan(["ThrowingWoodUITests/YourGamesTests.swift"])["ui"] == ["YourGamesTests"]
assert plan(["ThrowingWoodUITests/Deleted.swift"])["ui"] == ["*"]
assert "WordsContractTests" in plan(["ThrowingWoodKit/Tests/KubbPitchTests/Fixtures/words.json"])["suites"]
assert "PitchGamesTests" in plan(["ThrowingWoodKit/Tests/KubbPitchTests/PitchGamesTests.swift"])["suites"]
# a changed snapshot fixture selects its two readers, not all of KubbRendererTests
snap = plan(["ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/plan-ios.png"])["suites"].split("|")
assert {"RendererTests", "SceneTests"} <= set(snap) and "KubbRendererTests" not in snap
for path in FIXTURE_READERS:
    assert Path(path).is_file(), path  # the table names fixtures that exist
for suite in ("RendererTests", "SceneTests"):
    assert Path(f"ThrowingWoodKit/Tests/KubbRendererTests/{suite}.swift").is_file()
# any other fixture keeps its whole target (helpers and built paths read them too)
assert "KubbRendererTests" in plan(["ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/solo/advantage.json"])["suites"].split("|")
assert "KubbEngineTests" in plan(["ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/drive.lua"])["suites"].split("|")
# the kit job anchors the names: a bare "RendererTests" is a regex that also matches
# SceneRendererTests and all of KubbRendererTests (#362's kit job ran past its 10 minutes)
import re
kit = Path(".github/workflows/test.yml").read_text()
assert '--filter "$SWIFT_FILTER"' in kit
from ci import MODULES, declared, readers_of, screens, tag, tagged
BASE = tag("everyChange")
# The lists live in the test files now: tags on the suites, ci-reads and ci-screens comments.
assert {"ProtocolTests", "ConformanceTests", "WordsContractTests", "PieceSpecsTests"} <= BASE
assert {"SlicedPitchTests", "BestOfTests", "OnlineTests", "WatcherCatchUpTests"} <= tag("fullMatch")
assert readers_of()["PitchRenderer"] == {"RendererTests", "SceneTests"}  # the suite below the comment, not its file
assert screens()["HomeShell"] == {"HomeAccountChipTests", "RewardMomentsTests"}
for module in MODULES:
    used = {t for t in ("everyChange", "fullMatch")
            if any(f"(.tags(" in x.read_text() and f".{t}" in x.read_text() for x in Path("ThrowingWoodKit/Tests", module).rglob("*Tests.swift"))}
    declared_tags = Path("ThrowingWoodKit/Tests", module, "CITags.swift").read_text()
    assert all(f"static var {t}: Self" in declared_tags for t in used), module
for module in ("KubbPitch", "KubbRenderer"):
    for file in Path("ThrowingWoodKit/Sources", module).rglob("*.swift"):
        names = set(plan([str(file)])["suites"].split("|"))
        assert names & (MODULES | set.union(*declared().values()) - BASE) or file.stem+"Tests" in BASE, file
        assert readers_of().get(file.stem, set()) <= names
assert "KubbRendererTests" in plan(["ThrowingWoodKit/Sources/KubbRenderer/Renamed.swift"])["suites"]
assert "RendererTests" in plan(["ThrowingWoodKit/Sources/KubbRenderer/PitchRenderer.swift"])["suites"].split("|")
assert MODULES <= set(plan([], broad=True)["suites"].split("|"))
# One pass: nothing in the kit waits on the host's time any more (KitClock), so no suite
# needs a pass of its own.
assert "clocked" not in tagged() and not {"clock_filter", "full_filter"} & set(plan([], broad=True))
assert kit.count('--filter "$SWIFT_FILTER"') == 1 and "CLOCK_FILTER" not in kit and "FULL_FILTER" not in kit
assert workflow(plan([], broad=True))["iphone"] == "split"
anchored = re.compile(plan(["ThrowingWoodKit/Tests/KubbRendererTests/RendererTests.swift",
                            "ThrowingWoodKit/Sources/KubbEngine/Engine.swift"])["swift_filter"])
assert anchored.search("KubbRendererTests.RendererTests/plan()")
assert anchored.search("KubbEngineTests.GoldenTests/replays()")
assert not anchored.search("KubbRendererTests.SceneRendererTests/day()")
assert not anchored.search("KubbRendererTests.PitchGroundTests/beach()")

for screen, suite in (("YourGamesCard", "YourGames"), ("HowToCard", "HowToThrow"),
                      ("MatchCards", "SceneTiles"), ("YourPitches", "PitchCardPage"),
                      ("PushAlerts", "RewardMoments"), ("BackyardLobby", "Backyard"),
                      ("YouTab", "ProfileRows")):
    path = "ThrowingWood/" + screen + ".swift"
    assert Path(path).is_file() and Path("ThrowingWoodUITests/" + suite + "Tests.swift").is_file()
    assert plan([path])["ui"] == [suite + "Tests"]
assert plan(["ThrowingWood/HomeShell.swift"])["ui"] == ["HomeAccountChipTests", "RewardMomentsTests"]

# The phone is built once, outside the other Swift targets. A helper change
# covers every test, even a suite the grouping policy has never heard of.
assert workflow(plan(["README.md"]))["iphone"] == "none"
assert workflow(plan(["ThrowingWood/GameView.swift"]))["iphone"] == "build"
# The Mac build keeps a runner of its own, beside the kit's.
assert workflow(plan([]))["other"] == ["kit", "macOS", "tvOS"]
assert workflow(plan(["scripts/mac-build.sh"]))["other"] == ["macOS"]
assert workflow(plan(["ThrowingWood/GameView.swift"]))["other"] == ["macOS"]
assert workflow(plan(["ThrowingWoodTV/X.swift"]))["other"] == ["tvOS"]
# A selection that takes in a whole test module and costs more than a runner's share runs
# on up to four kit runners, each a disjoint list of suites, together the whole selection,
# packed by cost; a smaller one keeps one runner.
from ci import kit_shards, costs, SHARD_SECONDS
broad = workflow(plan([], broad=True))
kits = [t for t in broad["other"] if t.startswith("kit")]
assert kits == ["kit:1", "kit:2", "kit:3", "kit:4"] and broad["other"][4:] == ["macOS", "tvOS"], broad["other"]
assert broad["vendor_part"] in kits and workflow(plan([]))["vendor_part"] == "kit"
every_suite = set.union(*declared().values())
def runs(filter_):
    rx = re.compile(filter_)
    return {n for m, names in declared().items() for n in names if rx.search(f"{m}.{n}/x()")}
parts = [runs(broad["kit_filters"][k]) for k in kits]
assert set.union(*parts) == every_suite and sum(map(len, parts)) == len(every_suite)
from ci import VENDOR_SECONDS
loads = sorted(sum(costs().get(n, 1) for n in p) + VENDOR_SECONDS * (k == broad["vendor_part"])
               for k, p in zip(kits, parts))
assert loads[-1] - loads[0] < 60, loads  # balanced: GoldenTests alone is about 120
assert set(costs()) <= every_suite, set(costs()) - every_suite  # no cost for a suite that is gone
assert workflow(plan([]))["kit_filters"] == {"kit": plan([])["swift_filter"]} and not kit_shards(BASE)
pitch_module = plan(["ThrowingWoodKit/Tests/KubbPitchTests/CITags.swift"])
assert workflow(pitch_module)["kit_filters"] == {"kit": pitch_module["swift_filter"]}
assert "$KIT_FILTERS" in kit and "kit*)" in kit
# The sync rollback test runs only for what it exercises.
assert plan([], broad=True)["vendor"] and plan([])["vendor"]
for path in ("scripts/vendor-engine.sh", "scripts/test-vendor-engine.sh", "ThrowingWoodKit/Package.swift",
             "ThrowingWoodKit/Sources/KubbEngine/Engine/version.lua",
             "ThrowingWoodKit/Sources/KubbEngine/Engines/3.2/version.lua",
             "ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/hashes.json"):
    assert plan([path])["vendor"] and "kit" in plan([path])["targets"], path
for path in ("ThrowingWood/GameView.swift", "ThrowingWoodKit/Sources/KubbPitch/Emotes.swift", "docs/x.md"):
    assert not plan([path])["vendor"], path
assert Path("ThrowingWoodKit/Sources/KubbEngine/Engine/version.lua").is_file()
assert Path("ThrowingWoodKit/Sources/KubbEngine/Engines/3.2").is_dir()
assert "VENDOR: ${{ needs.changes.outputs.vendor }}" in kit and "\n  fast:" not in kit
assert workflow(plan(["scripts/iphone-ui.sh"]))["iphone"] == "split"
assert workflow(plan(["scripts/wait-for-job.sh"]))["iphone"] == "split"
device_change = plan(["scripts/smoke_device.py"])
assert set(device_change["targets"]) == ALL and device_change["smoke"] and workflow(device_change)["iphone"] == "split"
# The simulators boot while the apps build; the smoke tests run the build they made.
assert "nohup xcrun simctl boot" in kit and "test-without-building -xctestrun" in kit
assert "scripts/wait-for-job.sh" in kit and "actions: read" in kit
phones = {"com.apple.CoreSimulator.SimRuntime.iOS-27-2": [
    {"name": "iPhone 17 Pro", "udid": "pro"}, {"name": "iPhone 17", "udid": "phone"},
    {"name": "iPad Pro 13-inch (M5)", "udid": "ipad"}],
    "com.apple.CoreSimulator.SimRuntime.iOS-26-2": [{"name": "iPhone 17", "udid": "older"}]}
assert destination("iOS", phones) == "phone"  # the exact name, not iPhone 17 Pro
assert destination("iPadOS", phones) == "ipad"
assert workflow(plan(["ThrowingWoodUITests/ElementWait.swift"]))["iphone"] == "split"

names = sorted(p.stem for p in Path("ThrowingWoodUITests").glob("*Tests.swift"))
from ci import LONG_UI
assert LONG_UI <= set(names)  # a renamed suite is renamed there too
for chosen in (sorted(LONG_UI), sorted(LONG_UI | {"HomeAccountChipTests", "SettingsTextTests"}), names):
    parts = [{f.split("/")[1] for f in g["flags"]} for g in workflow({"targets": ["iOS"], "ui": chosen})["groups"]]
    assert len(parts) == 2 and all(len(part & LONG_UI) in (1, 2) for part in parts)  # never all on one runner
universe = set(names) | {"NewTests"}
for size in range(1, len(names) + 1):
    chosen = names[:size]
    for request in (chosen, ["*", *chosen]):
        full = "*" in request
        jobs = workflow({"targets": ["iOS"], "ui": request})
        assert jobs["iphone"] == ("split" if full or size >= 5 or len(LONG_UI & set(chosen)) > 1 else "test")
        groups = []
        for group in jobs["groups"]:
            flags = group["flags"]
            suites = {f.split("/")[1] for f in flags}
            kind, = {f.split("/")[0] for f in flags}
            assert kind in {"-only-testing:ThrowingWoodUITests", "-skip-testing:ThrowingWoodUITests"}
            groups.append(universe - suites if kind.startswith("-skip") else suites)
        assert all(groups) and len(groups) <= 2
        assert set.union(*groups) == (universe if full else set(chosen))
        assert sum(map(len, groups)) == len(set.union(*groups))

spec = importlib.util.spec_from_file_location("release", "scripts/check-release.py")
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)
with tempfile.TemporaryDirectory() as temp, patch.object(release, "identity", return_value={"tool":"one"}) as identity, \
     patch.object(release.subprocess, "Popen") as run:
    proc = run.return_value.__enter__.return_value
    proc.stdout, proc.wait.return_value = [b"passed\n"], 0
    root = Path(temp)
    release.verify("a", root)
    release.verify("a", root)
    assert run.call_count == 1
    identity.return_value = {"tool":"two"}
    release.verify("a", root)
    assert run.call_count == 2
    proc.wait.return_value = 1
    try:
        release.verify("a", root, True)
    except SystemExit:
        assert not (root / "passed.json").exists()
    else:
        raise AssertionError("failed suite was reused")

# Verify the pre-export gate without creating an archive or using signing credentials.
import plistlib
spec = importlib.util.spec_from_file_location("signin", "scripts/check-apple-signin.py")
signin = importlib.util.module_from_spec(spec)
spec.loader.exec_module(signin)

def check_signin_inputs(platform):
    with tempfile.TemporaryDirectory() as tmp:
        app = Path(tmp) / "Game.app"
        root = app / "Contents" if platform == "macOS" else app
        root.mkdir(parents=True)
        info = root / "Info.plist"
        correct = {"CFBundleIdentifier": "com.throwingwood.app", "TWAppleSignIn": "YES"}
        profile = "embedded.provisionprofile" if platform == "macOS" else "embedded.mobileprovision"
        archs = ["arm64", "x86_64"] if platform == "macOS" else ["arm64"]
        seen = []

        def read(args, **kwargs):
            if args[0] == "security":
                assert args[-1] == str(root / profile)
                seen.append("profile")
                return plistlib.dumps({"Entitlements": {} if missing == "profile" else allowed})
            assert args[0] == "codesign" and args[-1] == str(app)
            arch = args[args.index("--arch") + 1]
            seen.append(arch)
            return plistlib.dumps({} if missing == arch else allowed)

        allowed = {signin.KEY: ["Default"]}
        for missing in [None, "info", "profile", *archs]:
            seen.clear()
            info.write_bytes(plistlib.dumps({**correct, "TWAppleSignIn": "NO"} if missing == "info" else correct))
            try:
                signin.check(platform, app, read)
            except ValueError:
                assert missing is not None
            else:
                assert missing is None and seen == ["profile", *archs]

for platform in ["iOS", "macOS"]:
    check_signin_inputs(platform)

# The exported Mac app: the App Store's signature, never the archive's development one.
spec = importlib.util.spec_from_file_location("macexport", "scripts/check-mac-export.py")
mac_export = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mac_export)

def mac_export_error(arch=None, authority="Apple Distribution: Example", profile=None, changed=None):
    good = {**plistlib.loads(mac_export.ENTITLEMENTS.read_bytes()), **dict.fromkeys(mac_export.PUSH, "production"),
            "com.apple.application-identifier": "TEAM." + mac_export.APP}

    def read(args, **kwargs):
        if args[0] == "security":
            return plistlib.dumps({"Entitlements": {mac_export.SIGN_IN: ["Default"]}, **(profile or {})})
        this = args[args.index("--arch") + 1]
        if "-dvv" in args:
            return f"Identifier=x\nAuthority={authority}\nAuthority=Apple Root CA\n".encode()
        signed = {**good, **(changed or {})} if this == arch else good
        return plistlib.dumps({key: value for key, value in signed.items() if value is not None})

    try:
        mac_export.check(Path("Game.app"), read)
    except ValueError as error:
        return str(error)

assert mac_export_error() is None
assert "distribution" in mac_export_error(authority="Apple Development: Example")
assert "named devices" in mac_export_error(profile={"ProvisionedDevices": ["one"]})
assert "Sign in with Apple" in mac_export_error(profile={"Entitlements": {}})
for arch in ("arm64", "x86_64"):
    for key, value, words in [("get-task-allow", True, "debugging"), ("aps-environment", "development", "push"),
                              (mac_export.SIGN_IN, None, mac_export.SIGN_IN),
                              ("com.apple.security.app-sandbox", None, "app-sandbox"),
                              ("com.apple.application-identifier", "TEAM.other", "identifier")]:
        error = mac_export_error(arch, changed={key: value})
        assert error and words in error and error.endswith(arch), (arch, key, error)

# The release status is posted once, and a rerun restores one a failed post left missing.
import os, stat, subprocess
def release_status(existing, post_fails=False):
    with tempfile.TemporaryDirectory() as tmp:
        log = Path(tmp) / "calls"
        gh = Path(tmp) / "gh"
        gh.write_text(f"""#!/bin/bash
echo "$*" >> {log}
case "$*" in
  *"/commits/"*"/status"*) [[ -n "{existing}" ]] && echo "{existing}"; exit 0 ;;
  *"-X POST"*) exit {1 if post_fails else 0} ;;
esac
exit 3
""")
        gh.chmod(gh.stat().st_mode | stat.S_IEXEC)
        done = subprocess.run(["scripts/release-status.sh", "o/r", "a" * 40, "3.3.0", "962"],
                              env={**os.environ, "PATH": f"{tmp}:{os.environ['PATH']}"},
                              capture_output=True, text=True)
        calls = log.read_text().splitlines()
        return done.returncode, [c for c in calls if "-X POST" in c], done.stderr
code, posts, _ = release_status("success")
assert code == 0 and posts == []
for existing in ("", "failure", "pending"):
    code, posts, _ = release_status(existing)
    assert code == 0 and len(posts) == 1 and "context=release-tests" in posts[0], existing
code, posts, err = release_status("", post_fails=True)
assert code == 1 and len(posts) == 1 and "Restore the release record" in err
flight = Path("scripts/testflight.sh").read_text()
# A Mac build is internal only unless --external says otherwise, and never uploads unchecked.
assert flight.index("check-mac-export.py") < flight.rindex("xcodebuild -exportArchive")
for args in (["--mac", "--external", "--archive-only"], ["--mac", "--all"]):
    assert subprocess.run(["scripts/testflight.sh", *args], capture_output=True).returncode == 64, args
taken = flight.index("already has $platform build")
assert flight.index("scripts/release-status.sh", taken) < flight.index("exit 0", taken)
assert flight.rstrip().endswith('scripts/release-status.sh "$repo" "$sha" "$version" "$build"')
# The release suite runs the whole kit, Debug and optimized, each in one watched pass.
check = Path("scripts/local-check.sh").read_text()
assert check.count("scripts/test-watch.sh swift test") == 2 and "--filter" not in check
assert "ui-lane.sh visionOS" not in check
print("CI plan, release reuse, release status and Apple sign-in checks passed")
