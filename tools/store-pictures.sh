#!/bin/bash
# The App Store's pictures for 4.0, to choose from (docs/store/PICTURES.md): every shot of
# the list, several frames of each throw, from the app itself with invented names. Nothing
# is uploaded and nothing in docs/store changes.
#
#   tools/store-pictures.sh <web checkout> iphone|ipad|tv <UDID> [<folder>]
#   tools/store-pictures.sh <web checkout> mac - [<folder>]
#
# The web checkout gives the Lua host that plays the matches ahead and, when it has been
# built (node tools/build.mjs there), the emotes' art. The simulator has to be on already:
# this starts none, so the count of them stays with whoever runs it, who also shuts it down.
# Only when the screens have stopped changing.
set -euo pipefail
usage="tools/store-pictures.sh <web checkout> iphone|ipad|tv|mac <UDID or -> [<folder>]"
web=$(cd "${1:?$usage}" && pwd)
kind=${2:?$usage}
udid=${3:?$usage}
cd "$(dirname "$0")/.."
root=$PWD
out=${4:-$root/build/store-pictures}
mkdir -p "$out"
out=$(cd "$out" && pwd)
scenes="$out/scenes"
[[ -f "$scenes/done" ]] || { node tools/store-scenes.mjs "$web" "$scenes" && touch "$scenes/done"; }

if [[ $kind == mac ]]; then
  scripts/mac-build.sh --check
  python3 tools/store-mac.py "$scenes" "$out/mac"
  for picture in "$out"/mac/*.png; do swift tools/flatten-png.swift "$picture"; done
  exit
fi

case $kind in
  iphone) scheme=ThrowingWood platform=iOS device=iphone test=ThrowingWoodUITests/StorePicturesTests ;;
  ipad) scheme=ThrowingWood platform=iOS device=ipad test=ThrowingWoodUITests/StorePicturesTests ;;
  tv) scheme=ThrowingWoodTV platform=tvOS device=apple-tv test=ThrowingWoodTVUITests/StorePicturesTVTests ;;
  *) echo "$usage" >&2; exit 64 ;;
esac
grep -qF "$udid" <<<"$(xcrun simctl list devices booted)" || { echo "$udid is not on" >&2; exit 1; }
server=
finish() {
  [[ -z $server ]] || kill "$server" 2>/dev/null || true
  [[ $platform == tvOS ]] || xcrun simctl status_bar "$udid" clear 2>/dev/null || true
}
trap finish EXIT
[[ $platform == tvOS ]] || xcrun simctl status_bar "$udid" override --time 9:41 --batteryState discharging \
  --batteryLevel 100 --cellularBars 4 --wifiBars 3
port=1
if [[ -d $web/dist ]]; then
  port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
  python3 -m http.server "$port" --bind 127.0.0.1 --directory "$web/dist" >/dev/null 2>&1 &
  server=$!
fi
build=(-quiet -project ThrowingWood.xcodeproj -scheme "$scheme" -destination "platform=$platform Simulator,id=$udid"
  -derivedDataPath "$root/build/store-dd" CODE_SIGNING_ALLOWED=NO)
xcodebuild "${build[@]}" build-for-testing
# the app's own folder has to be there before the first match goes in it
app=$(find build/store-dd/Build/Products/Debug-*simulator -maxdepth 1 -name "$scheme.app" | head -1)
xcrun simctl install "$udid" "$app"
mkdir -p "$out/$device"
TEST_RUNNER_TW_STORE_SCENES="$scenes" TEST_RUNNER_TW_SHOTS_DIR="$out/$device" TEST_RUNNER_TW_STORE_DEVICE="$device" \
  TEST_RUNNER_TW_STORE_SITE_PORT="$port" xcodebuild "${build[@]}" test-without-building -only-testing:"$test"
# a run has passed with only one of its tests in it: count them
want=$(grep -c '  func test' "$test.swift")
ran=$(xcrun xcresulttool get test-results summary --path "$(ls -td build/store-dd/Logs/Test/*.xcresult | head -1)" |
  python3 -c 'import json, sys; print(json.load(sys.stdin)["passedTests"])')
[[ $ran == "$want" ]] || { echo "Only $ran of $want tests ran" >&2; exit 1; }
for picture in "$out/$device"/*.png; do swift tools/flatten-png.swift "$picture"; done
echo "Pictures to choose from: $out/$device"
