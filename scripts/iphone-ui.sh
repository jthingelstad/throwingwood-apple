#!/bin/bash
# Run an already compiled iPhone UI bundle. The compiled app and test runner
# travel together with their xctestrun; this script and smoke_device.py come from
# the checkout. No signing keys are needed.
set -euo pipefail
scripts=$(cd "$(dirname "$0")" && pwd)
cd "$1"
runs=(*.xctestrun)
[[ ${#runs[@]} == 1 && -f "${runs[0]}" ]] || { echo "Expected one iPhone test run"; exit 1; }
tests=()
args=$(jq -er '.[]' <<< "$FLAGS")
while read -r flag; do tests+=("$flag"); done <<< "$args"

# The workflow boots the phone while the build is made and names it in PHONE.
phone=${PHONE:-$(xcrun simctl list devices available --json | python3 "$scripts/smoke_device.py" iOS)}
trap 'xcrun simctl shutdown "$phone" || true' EXIT
xcrun simctl bootstatus "$phone" -b
xcodebuild test-without-building -xctestrun "${runs[0]}" \
  -destination "platform=iOS Simulator,id=$phone" \
  -parallel-testing-enabled NO "${tests[@]}"
