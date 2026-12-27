#!/bin/bash
# Build only the Mac Catalyst platform. No distribution credentials or upload.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
base=(-quiet -project ThrowingWood.xcodeproj -scheme ThrowingWoodMac CODE_SIGNING_ALLOWED=NO)
case "${1:-}" in
  --check|--smoke)
    dd=${DERIVED_DATA:-$root/build/mac}  # CI keeps it where its saved build goes
    xcodebuild "${base[@]}" -configuration Debug -derivedDataPath "$dd" \
      -destination "platform=macOS,variant=Mac Catalyst,arch=$(uname -m)" \
      PRODUCT_BUNDLE_IDENTIFIER=com.throwingwood.app.mac-check COMPILER_INDEX_STORE_ENABLE=NO \
      SWIFT_TREAT_WARNINGS_AS_ERRORS=YES SWIFT_SUPPRESS_WARNINGS=NO build
    app=$dd/Build/Products/Debug-maccatalyst/ThrowingWood.app
    test -x "$app/Contents/MacOS/ThrowingWood"
    scripts/vendor-engine.sh check-artifact "$app"
    if [[ "$1" == --smoke ]]; then
      python3 -B scripts/mac-smoke.py
    fi
    ;;
  --archive)
    clean() {
      [[ -z $(git status --porcelain) && $(git rev-parse --is-shallow-repository) == false ]] ||
        { echo "Archive in a clean, full checkout." >&2; exit 1; }
    }
    clean
    commit=$(git rev-parse HEAD)
    dir="$root/build/mac-app-store/$commit"
    mkdir -p "$dir"
    archive="$dir/ThrowingWood.xcarchive"
    rm -f "$dir/receipt.json"
    xcodebuild "${base[@]}" -configuration Release -derivedDataPath "$root/build/mac-release" \
      -destination 'generic/platform=macOS,variant=Mac Catalyst' \
      -archivePath "$archive" archive
    app="$archive/Products/Applications/ThrowingWood.app"
    scripts/vendor-engine.sh check-artifact "$app"
    bin="$app/Contents/MacOS/ThrowingWood"
    arches=" $(xcrun lipo -archs "$bin") "
    for cpu in arm64 x86_64; do
      [[ $arches == *" $cpu "* ]] || { echo "Missing $cpu" >&2; exit 1; }
      xcrun vtool -arch "$cpu" -show-build "$bin" | grep 'platform MACCATALYST'
    done
    for file in AppIcon.icns ThrowingWoodKit_KubbEngine.bundle ThrowingWoodKit_KubbRenderer.bundle PrivacyInfo.xcprivacy; do
      test -e "$app/Contents/Resources/$file"
    done
    clean
    test "$commit" = "$(git rev-parse HEAD)"
    ditto -c -k --keepParent "$app" "$dir/ThrowingWood-Mac.zip"
    python3 - "$dir" "$app" "$commit" <<'PY'
from pathlib import Path
import hashlib, json, plistlib, re, subprocess, sys
directory, app, sha = sys.argv[1:]
info = plistlib.loads((Path(app) / "Contents/Info.plist").read_bytes())
build = int(subprocess.check_output(["git", "rev-list", "--count", sha]))
version = Path("VERSION").read_text().strip()
tag = re.search(r"^TAG=(\S+)", Path("scripts/vendor-engine.sh").read_text(), re.M)[1]
if (info["CFBundleIdentifier"] != "com.throwingwood.app" or info["ThrowingWoodCommit"] != sha
    or info["CFBundleShortVersionString"] != version or int(info["CFBundleVersion"]) != build
    or info["CFBundleSupportedPlatforms"] != ["MacOSX"]):
    sys.exit("The archive does not match the Mac build")
artifact = Path(directory) / "ThrowingWood-Mac.zip"
receipt = dict(schema=1, channel="mac-app-store", platform="macOS", variant="Mac Catalyst",
               commit=sha, build=build, engine=tag, version=version, signed=False, file=artifact.name,
               sha256=hashlib.sha256(artifact.read_bytes()).hexdigest())
path = artifact.with_name("receipt.json")
path.write_text(json.dumps(receipt, indent=2) + "\n")
print("Unsigned Mac build verified.", path)
PY
    ;;
  *) echo "usage: scripts/mac-build.sh --check|--smoke|--archive" >&2; exit 64 ;;
esac
