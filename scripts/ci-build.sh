#!/bin/bash
# The builds CI makes, the same in the workflow that saves them (warm) and the one that
# starts from them (test).
#   scripts/ci-build.sh iOS|tvOS|macOS <derived data folder>
#   scripts/ci-build.sh kit                the package and its tests, in ThrowingWoodKit/.build
# Debug, unsigned, for this Mac's architecture only (the archives build every one).
# A Swift warning is an error in all of them (docs/AGENT-REFERENCE.md "A clean build"). The
# vendored C is compiled with -w and is not ours to clean. Xcode 26 hides a package's own
# warnings unless told not to, and ThrowingWoodKit is ours.
set -euo pipefail
cd "$(dirname "$0")/.."
for_simulator() {
  xcodebuild -quiet -project ThrowingWood.xcodeproj -scheme "$1" -destination "$2" -derivedDataPath "$3" \
    CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO "ARCHS=$(uname -m)" \
    SWIFT_TREAT_WARNINGS_AS_ERRORS=YES SWIFT_SUPPRESS_WARNINGS=NO build-for-testing
}
case $1 in
  iOS) for_simulator ThrowingWood 'generic/platform=iOS Simulator' "$2" ;;
  tvOS) for_simulator ThrowingWoodTV 'generic/platform=tvOS Simulator' "$2" ;;
  macOS) DERIVED_DATA=$2 scripts/mac-build.sh --check ;;
  kit) swift build --build-tests --disable-index-store -Xswiftc -warnings-as-errors --package-path ThrowingWoodKit ;;
  *) echo "usage: $0 iOS|tvOS|macOS <derived data folder> | kit" >&2; exit 64 ;;
esac
