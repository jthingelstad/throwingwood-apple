import importlib.util
from pathlib import Path
import tempfile
from unittest.mock import patch
from ci import plan, workflow, ALL

assert plan(["docs/test.md"])["targets"] == []
assert plan(["ThrowingWoodTV/X.swift"])["targets"] == ["tvOS"]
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
# a changed fixture selects the suites that load it by name, never its whole target
fixture = plan(["ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/plan-ios.png"])["suites"].split("|")
assert {"RendererTests", "SceneTests"} <= set(fixture) and "KubbRendererTests" not in fixture
assert "WideLayoutTests" not in fixture
# by its path too: TrustBoardTests loads "Fixtures/solo/advantage" (Codex on #370)
solo = plan(["ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/solo/advantage.json"])["suites"].split("|")
assert {"TrustBoardTests", "SliceTests", "TargetRingTests"} <= set(solo)

for screen, suite in (("YourGamesCard", "YourGames"), ("HowToCard", "HowToThrow"),
                      ("MatchCards", "SceneTiles"), ("YourPitches", "PitchCardPage"),
                      ("HomeShell", "HomeAccountChip"), ("BackyardLobby", "Backyard"),
                      ("YouTab", "ProfileRows")):
    path = "ThrowingWood/" + screen + ".swift"
    assert Path(path).is_file() and Path("ThrowingWoodUITests/" + suite + "Tests.swift").is_file()
    assert plan([path])["ui"] == [suite + "Tests"]

# The phone is built once, outside the other Swift targets. A helper change
# covers every test, even a suite the grouping policy has never heard of.
assert workflow(plan(["README.md"]))["iphone"] == "none"
assert workflow(plan(["ThrowingWood/GameView.swift"]))["iphone"] == "build"
assert set(workflow(plan([]))["other"]) == ALL - {"iOS"}
assert workflow(plan(["scripts/iphone-ui.sh"]))["iphone"] == "split"
assert workflow(plan(["ThrowingWoodUITests/ElementWait.swift"]))["iphone"] == "split"

names = sorted(p.stem for p in Path("ThrowingWoodUITests").glob("*Tests.swift"))
universe = set(names) | {"NewTests"}
for size in range(1, len(names) + 1):
    chosen = names[:size]
    for request in (chosen, ["*", *chosen]):
        full = "*" in request
        jobs = workflow({"targets": ["iOS"], "ui": request})
        assert jobs["iphone"] == ("split" if full or size >= 5 else "test")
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
print("CI plan and release reuse passed")
