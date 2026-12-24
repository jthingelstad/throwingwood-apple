#!/usr/bin/env python3
"""Play the screen tests this branch's changes select, and record the result on its commit.

    scripts/ui-lane.sh changed          what the changes select (scripts/ci.py)
    scripts/ui-lane.sh changed --all    the whole iPhone bundle and the TV's start screen

GitHub's Macs do not run them on a pull request. The record is the commit status
`ui-tests`: a pull request that needs it is merged only with a success on its last commit
(docs/AGENT-REFERENCE.md "Testing"). The branch must be pushed, clean and on top of its pull
request's base (main without one), so what was tested is what the base becomes.
"""
import os
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).parent))
import ci

CONTEXT = "ui-tests"


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def base():
    """The branch this one's open pull request merges into, else main."""
    found = subprocess.run(["gh", "pr", "view", "--json", "baseRefName,state", "--jq",
                            'select(.state == "OPEN") | .baseRefName'], capture_output=True, text=True)
    return "origin/" + (found.stdout.strip() or "main")


def ready(onto):
    """The commit to test, or why it cannot be tested."""
    subprocess.run(["git", "fetch", "--quiet", "origin"], check=True)
    if output("git", "status", "--porcelain"):
        sys.exit("ui-tests: commit or remove your changes first")
    sha = output("git", "rev-parse", "HEAD")
    if not output("git", "for-each-ref", "--contains=" + sha, "refs/remotes/origin/"):
        sys.exit("ui-tests: push the commit first, so the record lands on what others see")
    if output("git", "merge-base", onto, sha) != output("git", "rev-parse", onto):
        sys.exit(f"ui-tests: rebase on {onto} first; a rebase after the tests would need them again")
    return sha


def record(sha, state, words):
    repo = output("gh", "repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner")
    subprocess.run(["gh", "api", "--silent", "-X", "POST", f"repos/{repo}/statuses/{sha}",
                    "-f", "state=" + state, "-f", "context=" + CONTEXT, "-f", "description=" + words[:140]],
                   check=True)
    print(f"Recorded {CONTEXT} {state} on {sha}: {words}")


def main(args):
    if args not in ([], ["--all"]):
        sys.exit("usage: scripts/ui-lane.sh changed [--all]")
    onto = base()
    sha = ready(onto)
    paths = subprocess.check_output(["git", "diff", "--name-only", "--no-renames", "-z", onto, sha])
    paths = [p for p in paths.decode().split("\0") if p]
    lanes = ci.screen_tests(ci.plan(paths, broad=bool(args)))
    failed, played = [], []
    for target, flags in lanes:
        names = ", ".join(f.split("/")[-1] for f in flags) or "every test"
        print(f"ui-tests: {target}: {names}", flush=True)
        played.append(f"{target}: {names}")
        # One simulator at a time; the build folder stays for the next run.
        if subprocess.run(["scripts/ui-lane.sh", target, "build/ui-" + target, *flags]).returncode:
            failed.append(target)
    if output("git", "rev-parse", "HEAD") != sha or output("git", "status", "--porcelain"):
        sys.exit("ui-tests: the checkout changed during the tests; nothing recorded")
    if failed:
        record(sha, "failure", "Failed on " + " and ".join(failed))
        sys.exit(1)
    record(sha, "success", "; ".join(played) or "No screen test covers this change")


if __name__ == "__main__":
    os.chdir(Path(__file__).parent.parent)
    main(sys.argv[1:])
