#!/bin/bash
# Run the whole kit in CI's three passes on one build (scripts/ci.py, tags in each test
# target's CITags.swift): the clocked suites first, whose live deadlines expire while
# long simulations hold the main actor; then every other suite but whole matches; then
# the whole matches. Each pass runs under scripts/test-watch.sh (WATCH_SECONDS).
#
#   scripts/kit-passes.sh [swift test options...]   e.g. -c release -Xswiftc -enable-testing
set -euo pipefail
cd "$(dirname "$0")/.."
read -r clock full < <(python3 -B -c '
import sys; sys.path.insert(0, "scripts"); import ci
p = ci.plan([], broad=True); print(p["clock_filter"], p["full_filter"])')
[[ -n $clock && -n $full ]] || { echo "kit-passes: the planner gave no filters" >&2; exit 1; }
again=(--skip-build)
for a in "$@"; do [[ $a == --skip-build ]] && again=(); done
scripts/test-watch.sh swift test "$@" --filter "$clock"
scripts/test-watch.sh swift test ${again[@]+"${again[@]}"} "$@" --skip "$clock" --skip "$full"
scripts/test-watch.sh swift test ${again[@]+"${again[@]}"} "$@" --filter "$full"
