#!/bin/bash
# Run the full suite on a fresh worktree of one pushed commit.
#   scripts/local-check.sh [commit]     default HEAD
#   LOCAL_CHECK_SECONDS                whole-run timeout, default 3600
#   LOCAL_CHECK_DISPLAYS               after: the TV after the phone; required: its
#                                      failures fail the suite (else advisory)
#   LOCAL_CHECK_WORKERS                simulators for the phone lane, default 1; above 1 the TV
#                                      lane takes 2, so 3 is five simulators at once
#   WEB_CHECKOUT                       built throwingwood-web for the TV's cross-play suites
# A developer run reports to the terminal. The upload script retains the
# release log and records success on GitHub after Apple accepts the upload.
set -uo pipefail

limit=${LOCAL_CHECK_SECONDS:-3600}
workers=${LOCAL_CHECK_WORKERS:-1}
here=$(cd "$(dirname "$0")/.." && pwd)
started=$SECONDS

exec 3>&2 # the terminal, for a lane whose own output goes to its log
say() { printf '%s\n' "$*" >&2; }
die() { say "local-check: $*"; exit 2; }

[[ $workers =~ ^[1-6]$ ]] || die "LOCAL_CHECK_WORKERS is 1 to 6, not $workers"
command -v timeout >/dev/null || die "timeout (coreutils) is needed"

sha=$(git -C "$here" rev-parse --verify --quiet "${1:-HEAD}^{commit}") || die "no commit ${1:-HEAD}"
git -C "$here" fetch --quiet --prune origin || die "could not fetch origin"
[[ -n $(git -C "$here" for-each-ref --contains="$sha" --format="%(refname)" refs/remotes/origin/ 2>/dev/null) ]] ||
  die "$sha is on no branch on origin: push it first, so the status lands on what others see"
xcode=$(xcodebuild -version 2>/dev/null | tr '\n' ' ' | sed -E 's/ Build version / (/; s/ $/)/')
[[ -n $xcode ]] || die "no Xcode"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/tw-local-check.XXXXXX")
work=$tmp/throwingwood-apple
cleanup() {
  git -C "$here" worktree remove --force "$work" 2>/dev/null
  rm -rf "$tmp"
}
stop_tree() { # a lane and everything it started
  local child
  for child in $(pgrep -P "$1"); do stop_tree "$child"; done
  kill "$1" 2>/dev/null
}
interrupted() {
  local lane
  for lane in $(jobs -p); do stop_tree "$lane"; done
  wait
  cleanup
  say "local-check: interrupted"
  exit 130
}
trap interrupted INT TERM HUP

git -C "$here" worktree add --quiet --detach "$work" "$sha" || { cleanup; die "could not make a worktree of $sha"; }
say "local-check: testing $sha, $xcode, in $work"

# Four lanes run side by side, each with its own log, shown in turn when all
# are done: the Debug kit tests; the optimized kit build, its tests and the
# libm scan (its own scratch path, as SwiftPM locks one per run); the iPhone
# app with its UI tests and the iPad's (its own derived data); and the Apple TV
# app with its own. The release build
# being apart costs nothing: the libm scan is told where it is.
release=$work/ThrowingWoodKit/.build-release
lanes=$tmp/lanes
mkdir -p "$lanes"
phase() { # <lane> <name> <command...>; a lane stops at its first failure
  local lane=$1 name=$2 t0=$SECONDS left code
  shift 2
  [[ -e $lanes/$lane.failed ]] && { echo "$name: not run" >> "$lanes/$lane.times"; return 1; }
  left=$(( limit - (SECONDS - started) ))
  if (( left <= 0 )); then
    echo "$name (out of time)" > "$lanes/$lane.failed"; echo "$name: not run" >> "$lanes/$lane.times"; return 1
  fi
  printf '\n== %s\n' "$name"
  (cd "$work" && timeout "$left" "$@")
  code=$?
  echo "$name: $(( SECONDS - t0 ))s$( (( code )) && echo ", FAILED ($code)")" >> "$lanes/$lane.times"
  if (( code )); then
    echo "$name" > "$lanes/$lane.failed"
    echo "local-check: FAILED $name after $(( SECONDS - started ))s; the other lanes go on" >&3
    grep -E ": error: |✘ .*recorded an issue" "$lanes/$lane.log" | tail -n 5 >&3
  fi
  return $code
}

phase checks "vendored engine" scripts/vendor-engine.sh check > "$lanes/checks.log" 2>&1
phase checks "vendored words" scripts/vendor-words.sh check >> "$lanes/checks.log" 2>&1
phase checks "vendored art" scripts/vendor-art.sh check >> "$lanes/checks.log" 2>&1
phase checks "places' colours" scripts/vendor-places.sh check >> "$lanes/checks.log" 2>&1
phase checks "pitch fixtures" scripts/vendor-pitch-conformance.sh check >> "$lanes/checks.log" 2>&1
phase checks "version arithmetic" scripts/version.sh test >> "$lanes/checks.log" 2>&1
phase checks "engine calls" python3 scripts/engine_calls.py >> "$lanes/checks.log" 2>&1

(
  phase debug "kit tests, Debug" env WATCH_SECONDS=1200 scripts/test-watch.sh swift test --package-path ThrowingWoodKit
) > "$lanes/debug.log" 2>&1 &
(
  phase optimized "kit build, optimized" swift build --build-tests -c release -Xswiftc -enable-testing \
    --package-path ThrowingWoodKit --scratch-path "$release"
  phase optimized "kit tests, optimized" env WATCH_SECONDS=900 scripts/test-watch.sh swift test --skip-build -c release \
    -Xswiftc -enable-testing --package-path ThrowingWoodKit --scratch-path "$release"
) > "$lanes/optimized.log" 2>&1 &
# The UI lanes take one simulator at a time each (LOCAL_CHECK_WORKERS shares a lane's test
# classes over several), chosen by UDID and shut down when the lane ends (scripts/ui-lane.sh). The phone lane runs the iPhone UI tests, then the iPad's
# own tests on the same build. The TV lane runs beside it unless
# LOCAL_CHECK_DISPLAYS=after, which waits for the phone lane: one simulator at a time.
# The TV lane is advisory: its failures are reported but do not fail the suite (the
# TV's focus tests failed on 2026-12-21 and nothing ran them before), unless
# LOCAL_CHECK_DISPLAYS=required.
# The TV's cross-play suites need a built throwingwood-web checkout (WEB_CHECKOUT,
# default the one beside this repository); without one they are skipped and logged.
export WEB_CHECKOUT=${WEB_CHECKOUT:-$(cd "$here/.." && pwd)/throwingwood-web}
displays() {
  phase tv "Apple TV UI tests" env UI_WORKERS=$(( workers > 1 ? 2 : 1 )) scripts/ui-lane.sh tvOS build/tv > "$lanes/tv.log" 2>&1
}
: > "$lanes/tv.times"; : > "$lanes/tv.log"
(
  phase app "iPhone UI tests" env UI_WORKERS="$workers" scripts/ui-lane.sh iOS build/dd
  phase app "app engine bundle" scripts/vendor-engine.sh check-artifact build/dd/Build/Products/Debug-iphonesimulator/ThrowingWood.app
  phase app "iPad UI tests" env UI_WORKERS=$(( workers > 1 ? 2 : 1 )) scripts/ui-lane.sh iPadOS build/dd
  if [[ ${LOCAL_CHECK_DISPLAYS:-} == after ]]; then displays; fi
) > "$lanes/app.log" 2>&1 &
if [[ ${LOCAL_CHECK_DISPLAYS:-} != after ]]; then displays & fi
wait
# The scan reads both builds, so it waits for both lanes.
phase checks "no Apple libm" env LIBM_RELEASE_SCRATCH="$release" scripts/check-libm.sh --no-build >> "$lanes/checks.log" 2>&1

result=success
failed=""
advisory=""
timings=()
for lane in checks debug optimized app tv; do
  cat "$lanes/$lane.log" >&2
  while IFS= read -r t; do timings+=("$t"); done < "$lanes/$lane.times"
  [[ -e $lanes/$lane.failed ]] || continue
  if [[ $lane == tv && ${LOCAL_CHECK_DISPLAYS:-} != required ]]; then
    advisory="${advisory:+$advisory, }$(cat "$lanes/$lane.failed")"; continue
  fi
  result=failure; failed=${failed:-$(cat "$lanes/$lane.failed")}
done

# Suites a lane could not run (the TV's cross-play suites without a web checkout).
skipped=$(grep -h "SKIPPED" "$lanes"/app.log "$lanes"/tv.log 2>/dev/null | sed 's/^/  /' || true)
trap - INT TERM HUP
cleanup
took=$(( SECONDS - started ))
say ""
say "== timings"
for t in "${timings[@]}"; do say "  $t"; done
say "  total: ${took}s"
[[ -z $skipped ]] || say "$skipped"
[[ -z $advisory ]] || say "local-check: ADVISORY: $advisory failed (the TV lane does not fail the suite; LOCAL_CHECK_DISPLAYS=required makes it)"
if [[ $result == success ]]; then
  say "local-check: full suite passed for $sha"
  exit 0
fi
say "local-check: $failed failed for $sha"
exit 1
