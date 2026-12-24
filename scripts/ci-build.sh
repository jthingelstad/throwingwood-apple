#!/bin/bash
# The app builds CI makes, the same in the workflow that saves them (warm) and the one
# that starts from them (test).
#   scripts/ci-build.sh iOS|tvOS|macOS <derived data folder>
# Debug, unsigned, for this Mac's architecture only (the archives build every one).
set -euo pipefail
cd "$(dirname "$0")/.."
for_simulator() {
  xcodebuild -quiet -project ThrowingWood.xcodeproj -scheme "$1" -destination "$2" -derivedDataPath "$3" \
    CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO "ARCHS=$(uname -m)" build-for-testing
}
case $1 in
  iOS) for_simulator ThrowingWood 'generic/platform=iOS Simulator' "$2" ;;
  tvOS) for_simulator ThrowingWoodTV 'generic/platform=tvOS Simulator' "$2" ;;
  macOS) DERIVED_DATA=$2 scripts/mac-build.sh --check ;;
  *) echo "usage: $0 iOS|tvOS|macOS <derived data folder>" >&2; exit 64 ;;
esac
