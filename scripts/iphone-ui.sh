#!/bin/bash
# Run an already compiled iPhone UI bundle. The compiled app and test runner
# travel together with their xctestrun. No signing keys or source are needed.
set -euo pipefail
cd "$1"
runs=(*.xctestrun)
[[ ${#runs[@]} == 1 && -f "${runs[0]}" ]] || { echo "Expected one iPhone test run"; exit 1; }
tests=()
args=$(jq -er '.[]' <<< "$FLAGS")
while read -r flag; do tests+=("$flag"); done <<< "$args"

phone=$(xcrun simctl list devices available --json | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
versions = [(tuple(map(int, runtime.split("iOS-")[-1].split("-"))), d["udid"])
            for runtime, group in devices.items() if ".iOS-" in runtime
            for d in group if d["name"] == "iPhone 17"]
print(max(versions)[1])')
trap 'xcrun simctl shutdown "$phone" || true' EXIT
xcrun simctl bootstatus "$phone" -b
xcodebuild test-without-building -xctestrun "${runs[0]}" \
  -destination "platform=iOS Simulator,id=$phone" \
  -parallel-testing-enabled NO "${tests[@]}"
