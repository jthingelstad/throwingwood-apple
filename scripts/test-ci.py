import importlib.util
from pathlib import Path
import tempfile
from unittest.mock import patch
from ci import plan, screen_tests, workflow, ALL, LINTER, RELEASE_ONLY, SCREEN_TOOLS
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
assert not plan(["ThrowingWood/GameView.swift"])["smoke"]
for path in ("ThrowingWoodTV/X.swift", "ThrowingWoodTVUITests/StartTests.swift",
             "PitchDisplay/DisplayHome.swift"):
    assert plan([path])["smoke"], path
assert not plan(["ThrowingWoodKit/Sources/KubbPitch/Emotes.swift"])["smoke"]

assert plan(["docs/test.md"])["targets"] == []
assert plan(["ThrowingWoodTV/X.swift"])["targets"] == ["kit", "tvOS"]
assert "visionOS" not in ALL
assert "ThrowingWoodVision" not in Path("ThrowingWood.xcodeproj/project.pbxproj").read_text()
assert not Path("ThrowingWood.xcodeproj/xcshareddata/xcschemes/ThrowingWoodVision.xcscheme").exists()
assert "visionOS" not in plan([], broad=True)["targets"]
assert set(plan(["PitchDisplay/view.swift"])["targets"]) == {"iOS", "tvOS", "macOS"}
assert plan(["ThrowingWood/GameView.swift"])["targets"] == ["iOS", "kit", "macOS"]
assert plan(["ThrowingWoodUITests/YourGamesTests.swift"])["targets"] == ["iOS"]
assert plan(["scripts/mac-build.sh", "ThrowingWood/MacSmoke.swift"])["targets"] == ["kit", "macOS"]
assert plan(["scripts/mac-menu-check.swift", "ThrowingWood/MacCommands.swift",
             "ThrowingWood/MacControls.swift", "ThrowingWood/MacController.swift"])["targets"] == ["kit", "macOS"]
for names in ([], ["config"], ["docs/test.md", "build.yml"]):
    assert set(plan(names)["targets"]) == ALL
assert plan(["ThrowingWoodUITests/YourGamesTests.swift"])["ui"] == ["YourGamesTests"]
assert plan(["ThrowingWoodUITests/Deleted.swift"])["ui"] == ["*"]
assert "WordsContractTests" in plan(["ThrowingWoodKit/Tests/KubbPitchTests/Fixtures/words.json"])["suites"]
assert "PitchGamesTests" in plan(["ThrowingWoodKit/Tests/KubbPitchTests/PitchGamesTests.swift"])["suites"]
# a changed snapshot fixture selects its two readers, not all of KubbRendererTests
snap = plan(["ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/plan-ios.png"])["suites"].split("|")
assert {"RendererTests", "SceneTests"} <= set(snap) and "KubbRendererTests" not in snap
for suite in ("RendererTests", "SceneTests"):
    assert Path(f"ThrowingWoodKit/Tests/KubbRendererTests/{suite}.swift").is_file()
# any other fixture keeps its whole target (helpers and built paths read them too)
assert "KubbRendererTests" in plan(["ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/solo/advantage.json"])["suites"].split("|")
assert "KubbEngineTests" in plan(["ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/drive.lua"])["suites"].split("|")
# the kit job anchors the names: a bare "RendererTests" is a regex that also matches
# SceneRendererTests and all of KubbRendererTests (#362's kit job ran past its 10 minutes)
import re
kit = Path(".github/workflows/test.yml").read_text()
from ci import MODULES, declared, readers_of, screens, tag
BASE = tag("everyChange")
# The lists live in the test files now: tags on the suites, ci-reads and ci-screens comments.
assert {"ProtocolTests", "ConformanceTests", "WordsContractTests", "PieceSpecsTests"} <= BASE
assert {"SlicedPitchTests", "BestOfTests", "OnlineTests", "WatcherCatchUpTests"} <= tag("fullMatch")
# Nothing here lists what a test file says of itself: a new `ci-reads` or `ci-screens`
# line is right by itself, and must not fail a pull request until this file is edited too
# (it did, 2026-12-24).
assert {"RendererTests", "SceneTests"} <= readers_of()["PitchRenderer"]  # the suite below the comment, not its file
with tempfile.TemporaryDirectory() as temp:
    from ci import annotated
    Path(temp, "OneTests.swift").write_text("// ci-screens: Home\nclass OneTests {}\nclass OtherTests {}\n")
    Path(temp, "TwoTests.swift").write_text("class ZeroTests {}\n// ci-screens: Home Away\nclass TwoTests {}\n")
    assert annotated(temp, "screens", whole_file=True) == {
        "Home": {"OneTests", "OtherTests", "ZeroTests", "TwoTests"}, "Away": {"ZeroTests", "TwoTests"}}
    assert annotated(temp, "screens", whole_file=False) == {"Home": {"OneTests", "TwoTests"}, "Away": {"TwoTests"}}
for module in MODULES:
    used = {t for t in ("everyChange", "fullMatch")
            if any("(.tags(" in x.read_text() and f".{t}" in x.read_text() for x in Path("ThrowingWoodKit/Tests", module).rglob("*Tests.swift"))}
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
anchored = re.compile(plan(["ThrowingWoodKit/Tests/KubbRendererTests/RendererTests.swift",
                            "ThrowingWoodKit/Sources/KubbEngine/Engine.swift"])["swift_filter"])
assert anchored.search("KubbRendererTests.RendererTests/plan()")
assert anchored.search("KubbEngineTests.GoldenTests/replays()")
assert not anchored.search("KubbRendererTests.SceneRendererTests/day()")
assert not anchored.search("KubbRendererTests.PitchGroundTests/beach()")

covered = {s: suites for s, suites in screens().items() if Path(f"ThrowingWood/{s}.swift").is_file()}
assert covered
for screen, suites in covered.items():
    assert plan([f"ThrowingWood/{screen}.swift"])["ui"] == sorted(suites)

# An app file runs the kit suites that read the app's source. #481 changed two text fields, its
# plan left out SettingsScopesTests, which lists them, and integration/4 broke (2026-12-24).
from ci import APP_FOLDERS, TESTS, app_readers
for path in ("ThrowingWood/MakePitch.swift", "ThrowingWood/MacCommands.swift", "ThrowingWood/Assets.xcassets/x.png"):
    chosen = plan([path])
    assert "kit" in chosen["targets"] and "SettingsScopesTests" in chosen["suites"].split("|"), path
assert "PrivacyManifestTests" in plan(["ThrowingWoodTV/X.swift"])["suites"].split("|")
# Every test file that leaves its bundle and names an app folder is found, whatever its suites.
for file in TESTS.rglob("*.swift"):
    text = file.read_text()
    if "#filePath" in text and re.search(r"\.\./\.\./\.\./ThrowingWood[\"/\\]", text):
        assert set(re.findall(r"\bstruct\s+(\w+Tests)\b", text)) <= app_readers()["ThrowingWood"].keys(), file
for folder in APP_FOLDERS:
    assert Path(folder).is_dir(), folder
# A test that names one file there is chosen by that file alone (OnlineReplayTests reads a UI
# test's fixture; a changed UI test is no reason to run the kit).
fixture = plan(["ThrowingWoodUITests/Fixtures/online-replay.json"])
assert "kit" in fixture["targets"] and "OnlineReplayTests" in fixture["suites"].split("|")

# A name no suite declares any more runs every kit suite and warns; it fails nothing.
with patch("ci.readers_of", return_value={"Emotes": {"GoneTests"}}):
    assert MODULES <= set(plan(["ThrowingWoodKit/Sources/KubbPitch/Emotes.swift"])["suites"].split("|"))

def runners(paths, broad=False):
    return workflow(plan(paths, broad))
def names(jobs):
    return [m["name"] for m in jobs["mac"]]

assert runners(["README.md"]) == dict(mac=[], screens=False)
assert names(runners(["ThrowingWood/GameView.swift"])) == ["kit", "iOS and macOS"]
assert names(runners(["scripts/mac-build.sh"])) == ["macOS"]
assert names(runners(["ThrowingWoodTV/X.swift"])) == ["kit", "tvOS"]
assert names(runners(["PitchDisplay/view.swift"])) == ["iOS", "macOS and tvOS"]
assert names(runners([])) == ["kit", "iOS", "macOS and tvOS"]
# Release scripts reach no pull request's Mac; this file checks them on Linux.
for path in RELEASE_ONLY:
    assert Path(path).is_file() and names(runners([path])) == [] and not plan([path])["docs"], path
    assert path not in kit, path
# The linters run on Linux.
for path in LINTER:
    assert Path(path).is_file() and names(runners([path])) == [] and not plan([path])["docs"], path

# Every kit suite of a selection runs once: on one runner, in one lane.
import ci
every_suite = set.union(*declared().values())
def runs(filter_):
    rx = re.compile(filter_)
    return {n for m, suites in declared().items() for n in suites if rx.search(f"{m}.{n}/x()")}
def lanes(jobs):
    return [runs(lane) for m in jobs["mac"] if m["kit"] for lane in m["kit"]["lanes"]]
broad = runners([], broad=True)
parts = lanes(broad)
assert set.union(*parts) == every_suite and sum(map(len, parts)) == len(every_suite)
assert 1 < len([m for m in broad["mac"] if m["kit"]]) <= ci.KIT_RUNNERS_MAX
for module in MODULES:
    parts = lanes(runners([f"ThrowingWoodKit/Tests/{module}/CITags.swift"]))
    assert set.union(*parts) == declared()[module] | BASE and sum(map(len, parts)) == len(set.union(*parts))
assert set.union(*lanes(runners([]))) == BASE
# A whole module's tests outside any suite run too, once; until 2026-12-24 a selection split
# across runners left them out.
def times(jobs, test):
    return sum(bool(re.search(lane, test)) for m in jobs["mac"] if m["kit"] for lane in m["kit"]["lanes"])
assert times(broad, "KubbPitchTests.alone()/File.swift:1:2") == times(broad, "KubbEngineTests.alone()") == 1
assert times(broad, "KubbPitchTests.PinTests/alone()/File.swift:1:2") == 1
assert times(runners(["ThrowingWoodKit/Tests/KubbPitchTests/CITags.swift"]), "KubbEngineTests.alone()") == 0

# The sync rollback test runs on one kit runner, only for what it exercises.
def rollbacks(paths, broad=False):
    return sum(m["kit"]["vendor"] for m in runners(paths, broad)["mac"] if m["kit"])
assert rollbacks([], broad=True) == rollbacks([]) == 1
for path in ("scripts/vendor-engine.sh", "scripts/test-vendor-engine.sh", "ThrowingWoodKit/Package.swift",
             "ThrowingWoodKit/Sources/KubbEngine/Engine/version.lua",
             "ThrowingWoodKit/Sources/KubbEngine/Engines/3.2/version.lua",
             "ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/hashes.json"):
    assert rollbacks([path]) == 1, path
for path in ("ThrowingWood/GameView.swift", "ThrowingWoodKit/Sources/KubbPitch/Emotes.swift", "docs/x.md"):
    assert rollbacks([path]) == 0, path

phones = {"com.apple.CoreSimulator.SimRuntime.iOS-27-2": [
    {"name": "iPhone 17 Pro", "udid": "pro"}, {"name": "iPhone 17", "udid": "phone"},
    {"name": "iPad Pro 13-inch (M5)", "udid": "ipad"}],
    "com.apple.CoreSimulator.SimRuntime.iOS-26-2": [{"name": "iPhone 17", "udid": "older"}]}
assert destination("iOS", phones) == "phone"  # the exact name, not iPhone 17 Pro
assert destination("iPadOS", phones) == "ipad"

# The screen tests: none on a pull request's Macs, all of what a change selects in
# scripts/ui-lane.sh changed, and the workflow says so.
for words in ("simctl", "ui-lane", "test-without-building"):
    assert words not in "\n".join(l for l in kit.splitlines() if "::notice::" not in l and not l.startswith("#")), words
every = [("iOS", []), ("tvOS", ["-only-testing:ThrowingWoodTVUITests/StartTests"])]
assert screen_tests(plan([], broad=True)) == every
for path in SCREEN_TOOLS:
    assert Path(path).is_file() and screen_tests(plan([path])) == every and names(runners([path])) == [], path
assert screen_tests(plan(["ThrowingWoodUITests/ElementWait.swift"])) == every[:1]
assert screen_tests(plan(["ThrowingWoodTV/X.swift"])) == every[1:]
assert screen_tests(plan(["ThrowingWoodUITests/YourGamesTests.swift", "ThrowingWoodUITests/ModeLookTests.swift"])) == [
    ("iOS", ["-only-testing:ThrowingWoodUITests/ModeLookTests", "-only-testing:ThrowingWoodUITests/YourGamesTests"])]
for screen, suites in covered.items():
    assert screen_tests(plan([f"ThrowingWood/{screen}.swift"])) == [
        ("iOS", [f"-only-testing:ThrowingWoodUITests/{s}" for s in sorted(suites)])]
    assert runners([f"ThrowingWood/{screen}.swift"])["screens"]
assert not runners(["ThrowingWoodKit/Tests/KubbPitchTests/PitchGamesTests.swift"])["screens"]
# Drawing code that no screen test names plays the suites that show each mode; #491 repainted
# the pitch and its record said "No screen test covers this change" (2026-12-24).
looks = ["BaseballLookTests", "ModeLookTests"]
for name in ("PitchRenderer", "HandGame", "BrandNew"):
    assert plan([f"ThrowingWoodKit/Sources/KubbRenderer/{name}.swift"])["ui"] == looks, name
assert plan(["ThrowingWoodKit/Sources/KubbRenderer/BaseballCards.swift"])["ui"] == ["BaseballLookTests"]
assert plan(["ThrowingWoodKit/Sources/KubbPitch/Emotes.swift"])["ui"] == []
nightly = Path(".github/workflows/nightly.yml").read_text()
assert 'ui-lane.sh "$TARGET" "$RUNNER_TEMP/screens" "${tests[@]}"\n' in nightly and "pull_request" not in nightly
# The iPhone's two halves are one list, run by one and skipped by the other: every suite once.
modes = re.search(r"^      MODES: (.+)$", nightly, re.M)[1].split()
assert modes and all(Path(f"ThrowingWoodUITests/{suite}.swift").is_file() for suite in modes), modes
assert [nightly.count(f"target: iOS, how: {how}-testing}}") for how in ("only", "skip")] == [1, 1]

# The record goes on the tested commit: success only when every lane passed.
import ui_record
def recorded(paths, codes, moved=False):
    codes, said = list(codes), []
    class Done:
        def __init__(self, code): self.returncode = code
    def out(*args):
        return ("b" if moved else "a") if args[:2] == ("git", "rev-parse") else ""
    with patch.object(ui_record, "base", return_value="origin/main"), patch.object(ui_record, "ready", return_value="a"), patch.object(ui_record, "output", out), \
         patch.object(ui_record, "record", lambda *a: said.append(a)), \
         patch.object(ui_record.subprocess, "check_output", return_value="\0".join(paths).encode()), \
         patch.object(ui_record.subprocess, "run", lambda *a, **k: Done(codes.pop(0))):
        try:
            ui_record.main([])
        except SystemExit:
            pass
    assert not codes
    return [s[1] for s in said]
assert recorded(["ThrowingWoodTV/X.swift"], [0]) == ["success"]
assert recorded(["ThrowingWoodTV/X.swift"], [1]) == ["failure"]
assert recorded(["scripts/ui-lane.sh"], [1, 0]) == ["failure"]
assert recorded(["ThrowingWoodTV/X.swift"], [0], moved=True) == []
assert recorded(["docs/x.md"], []) == ["success"]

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
