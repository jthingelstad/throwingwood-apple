import importlib.util
from pathlib import Path
import tempfile
from unittest.mock import patch
from ci import plan, ALL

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

for screen, suite in (("YourGamesCard", "YourGames"), ("HowToCard", "HowToThrow"),
                      ("MatchCards", "SceneTiles"), ("YourPitches", "PitchCardPage"),
                      ("HomeShell", "HomeAccountChip"), ("BackyardLobby", "Backyard"),
                      ("YouTab", "ProfileRows")):
    path = "ThrowingWood/" + screen + ".swift"
    assert Path(path).is_file() and Path("ThrowingWoodUITests/" + suite + "Tests.swift").is_file()
    assert plan([path])["ui"] == [suite + "Tests"]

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
