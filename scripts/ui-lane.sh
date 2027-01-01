#!/bin/bash
# Build one Apple app's UI tests and run them on one simulator, chosen by UDID
# (scripts/smoke_device.py). The simulator boots while the tests build, and is shut down
# on exit, pass or fail, unless it was already booted before the lane began.
#
#   scripts/ui-lane.sh <iOS|iPadOS|tvOS> <derived data> [xcodebuild test flags...]
#   scripts/ui-lane.sh changed [--all]    what this branch's changes need, recorded on
#                                          its commit (scripts/ui_record.py)
#
# With no flags the whole UI bundle runs. A run that passes nothing (every test skipped)
# fails. On tvOS with no flags, the suites that need tools/tv-crossplay.mjs run each with a
# fresh helper when WEB_CHECKOUT names a throwingwood-web checkout with its dependencies
# and a built dist/ (both read only: nothing here builds or installs there); without one
# they are skipped and the lane says so. Everything stays on 127.0.0.1.
# UI_WORKERS=<n> shares the whole bundle over n simulators, a test class at a time: Xcode
# clones the lane's device and removes the clones. The default is one. The cross-play suites
# always run alone on the device itself.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-} == changed ]]; then shift; exec python3 -B scripts/ui_record.py "$@"; fi
target=${1:?target} dd=${2:?derived data}
shift 2
case $target in
  iOS|iPadOS) scheme=ThrowingWood platform=iOS bundle=ThrowingWoodUITests products=iphonesimulator ;;
  tvOS) scheme=ThrowingWoodTV platform=tvOS bundle=ThrowingWoodTVUITests products=appletvsimulator ;;
  *) echo "ui-lane: unknown target $target" >&2; exit 64 ;;
esac
# Signed for nobody ("-"): an unsigned app has no Keychain, so it forgets who it is on a pitch
# when it opens again and takes a second place there. (No test of the TV's needs it.)
signing=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=)
if [[ $target == tvOS ]]; then signing=(CODE_SIGNING_ALLOWED=NO); fi
say() { printf 'ui-lane %s: %s\n' "$target" "$*"; }
workers=${UI_WORKERS:-1}
[[ $workers =~ ^[1-8]$ ]] || { say "UI_WORKERS is 1 to 8, not $workers"; exit 64; }
# The TV plays with its phones on an engine both carry, so a built site without the app's is
# refused now and not after half an hour of tests (2026-12-26: a plain build has no 4.1).
web=${WEB_CHECKOUT:-}
if [[ $target == tvOS && $# == 0 && -n $web && -f $web/dist/play/index.html ]]; then
  engine=$(python3 -c 'import json; print(".".join(json.load(open("ThrowingWoodKit/Sources/KubbEngine/Engine/engine.json"))["version"].split(".")[:2]))')
  if ! grep -q "\"engines\":{\"$engine\":" "$web/dist/play/index.html"; then
    say "$web/dist has no engine $engine: build it with KUBB_STAGE_4=true npm run build"; exit 1
  fi
  export KUBB_STAGE_4=true # its pitch server's too (tools/tv-crossplay.mjs)
fi

device=$(xcrun simctl list devices available --json | python3 scripts/smoke_device.py "$target")
was_booted=$(xcrun simctl list devices --json | python3 -c '
import json, sys
print(any(d["udid"] == sys.argv[1] and d["state"] == "Booted"
          for g in json.load(sys.stdin)["devices"].values() for d in g))' "$device")
helper=""
finish() {
  if [[ -n $helper ]]; then kill "$helper" 2>/dev/null || true; wait "$helper" 2>/dev/null || true; fi
  if [[ $was_booted != True ]]; then xcrun simctl shutdown "$device" 2>/dev/null || true; fi
}
trap finish EXIT
trap 'exit 130' INT TERM HUP

# Boot during the build: about 45% of a UI run was waiting for the simulator.
say "device $device, $workers at a time"
# Clones are made from a device that is not running.
if [[ $was_booted != True && $workers == 1 ]]; then xcrun simctl boot "$device" >/dev/null 2>&1 & fi
xcodebuild -quiet -project ThrowingWood.xcodeproj -scheme "$scheme" \
  -destination "generic/platform=$platform Simulator" -derivedDataPath "$dd" \
  "${signing[@]}" build-for-testing
runs=("$dd"/Build/Products/"$scheme"_"$products"*.xctestrun)
[[ ${#runs[@]} == 1 && -f ${runs[0]} ]] || { say "expected one $scheme test run in $dd"; exit 1; }
# On GitHub's small runners no video of each test: recording one takes a good part of the
# three cores. A failed test keeps its screenshots.
if [[ ${CI:-} == true ]]; then
  python3 - "${runs[0]}" <<'PY'
import plistlib, sys
with open(sys.argv[1], "rb") as file:
    run = plistlib.load(file)
for target in run.values():
    if target.get("IsUITestBundle"):
        target["PreferredScreenCaptureFormat"] = "screenshots"
with open(sys.argv[1], "wb") as file:
    plistlib.dump(run, file)
PY
fi
if [[ $workers == 1 ]]; then xcrun simctl bootstatus "$device" -b >/dev/null; fi
wait 2>/dev/null || true
# GitHub's simulator is new each run, and the first sound on one can take longer than the
# 9 seconds after which Apple's audio code stops the app (BaseballLookTests, 2027-01-01). So
# the player's own Sound setting is off there, for every app on it. Our Macs play with sound.
# The TV has no such setting.
if [[ ${CI:-} == true && $platform == iOS && $workers == 1 ]]; then
  xcrun simctl spawn "$device" defaults write -g pitch.sound -bool NO
fi

# <name> [flags...]: one test-without-building pass, held to its result bundle. A failed
# pass is counted, not fatal, so every pass runs; the lane fails at the end.
failed=()
pass() {
  local name=$1 result="$dd/$target-$1.xcresult"
  shift
  rm -rf "$result"
  local parallel=(-parallel-testing-enabled NO)
  if [[ $workers != 1 ]]; then parallel=(-parallel-testing-enabled YES -parallel-testing-worker-count "$workers"); fi
  xcodebuild test-without-building -xctestrun "${runs[0]}" \
    -destination "platform=$platform Simulator,id=$device" "${parallel[@]}" \
    -resultBundlePath "$result" "$@" || true
  local summary
  if ! summary=$(xcrun xcresulttool get test-results summary --path "$result" 2>/dev/null); then
    say "$name: no result bundle"; failed+=("$name"); return 0
  fi
  say "$name: $(jq -r '"\(.passedTests) passed, \(.failedTests) failed, \(.skippedTests) skipped"' <<< "$summary")"
  jq -e '.passedTests > 0 and .failedTests == 0' <<< "$summary" >/dev/null || failed+=("$name")
}
# The lane's verdict, once every pass has run.
verdict() {
  if [[ ${#failed[@]} -gt 0 ]]; then say "FAILED ${failed[*]}"; exit 1; fi
  exit 0
}

if [[ $# -gt 0 ]]; then
  pass selected "$@"
  verdict
fi
if [[ $target == iPadOS ]]; then
  # The phone lane runs the bundle; an iPad adds the tests only its width reaches.
  pass ipad -only-testing:"$bundle/HomeAccountChipTests" -only-testing:"$bundle/HomeModesTests"
  verdict
fi
if [[ $target != tvOS ]]; then
  pass all
  verdict
fi

# tvOS: the suites that need the browser helper run apart, each with a fresh one.
crossplay=(KioskTests)
skips=()
for suite in "${crossplay[@]}"; do skips+=(-skip-testing:"$bundle/$suite"); done
pass solo "${skips[@]}"
if [[ -z $web || ! -d $web/node_modules/playwright || ! -f $web/dist/index.html ]]; then
  say "SKIPPED ${crossplay[*]}: set WEB_CHECKOUT to a throwingwood-web checkout with node_modules and a built dist/"
  verdict
fi
site=${TV_SITE_PORT:-4482} worker=${TV_PITCH_PORT:-8987} peer=${TV_PEER_PORT:-18593}
log="$dd/tv-crossplay.log"
workers=1 # one helper, one TV
: > "$log"
for suite in "${crossplay[@]}"; do
  node tools/tv-crossplay.mjs "$web" "$site" "$worker" "$peer" >> "$log" 2>&1 &
  helper=$!
  for _ in $(seq 120); do
    curl -fs "http://127.0.0.1:$peer/state" >/dev/null 2>&1 && break
    kill -0 "$helper" 2>/dev/null || break
    sleep 0.5
  done
  if ! kill -0 "$helper" 2>/dev/null; then
    say "$suite: tools/tv-crossplay.mjs stopped; see $log"; failed+=("$suite"); helper=""; continue
  fi
  TEST_RUNNER_TV_BROWSER_PEER=$peer TEST_RUNNER_TV_SITE_PORT=$site \
    pass "$suite" -only-testing:"$bundle/$suite"
  kill "$helper" 2>/dev/null || true
  wait "$helper" 2>/dev/null || true
  helper=""
done
verdict
