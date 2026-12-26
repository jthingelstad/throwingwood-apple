#!/usr/bin/env python3
"""Reuse only a complete local suite of these exact files with these developer tools.

A result belongs to the files (the commit's tree), not the commit: a rebase merge gives the
same files a new commit. So the suite can run on a pull request while CI does, from a
worktree at its commit, and the release from main reuses it.

    python3 scripts/check-release.py "$(git rev-parse HEAD)" [--fresh | --log]
"""
import fcntl
import hashlib
import json
from pathlib import Path
import subprocess
import sys


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def identity(sha):
    if output("git", "rev-parse", "HEAD") != sha or output("git", "status", "--porcelain"):
        sys.exit("Release checkout changed")
    return dict(tree=output("git", "rev-parse", sha + "^{tree}"), xcode=output("xcodebuild", "-version"),
                tools=output("xcode-select", "-p"), sdks=output("xcodebuild", "-showsdks"),
                engine=output("git", "rev-parse", "HEAD:ThrowingWoodKit/Sources/KubbEngine/Engine"),
                swift=output("xcrun", "swift", "--version"))


def verify(sha, root, force=False):
    root.mkdir(parents=True, exist_ok=True)
    with (root / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        key = identity(sha)
        record, log = root / "passed.json", root / "suite.log"
        if record.exists() and log.exists() and not force:
            try:
                if json.loads(record.read_text()) == dict(key, log=hashlib.sha256(log.read_bytes()).hexdigest()):
                    print("Reusing successful suite for " + sha, flush=True)
                    return log
            except ValueError:
                pass
        record.unlink(missing_ok=True)
        with log.open("wb") as stream:
            with subprocess.Popen(["scripts/local-check.sh", sha], stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT) as child:
                for line in child.stdout:
                    stream.write(line)
                    sys.stdout.buffer.write(line)
                if child.wait():
                    sys.exit("Release suite failed")
        if identity(sha) != key:
            sys.exit("Release inputs changed")
        record.write_text(json.dumps(dict(key, log=hashlib.sha256(log.read_bytes()).hexdigest()), indent=2))
        return log


def shared(sha):
    """One place for every worktree: beside the main checkout's .git."""
    home = Path(output("git", "rev-parse", "--path-format=absolute", "--git-common-dir")).parent
    return home / "build/testflight/shared" / output("git", "rev-parse", sha + "^{tree}")


if __name__ == "__main__":
    commit = sys.argv[1]
    if "--log" in sys.argv[2:]:
        print(shared(commit) / "suite.log")
    else:
        verify(commit, shared(commit), "--fresh" in sys.argv[2:])
