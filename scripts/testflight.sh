#!/bin/bash
# Archives Throwing Wood for the App Store and uploads it to TestFlight,
# for internal testers only (Config/ExportOptions-TestFlight.plist). Builds
# come from a clean commit on main: Apple's build number is the commit
# count, so it only goes up, and the app's Info.plist names the commit.
#
#   scripts/testflight.sh               internal testers only
#   scripts/testflight.sh --external    a build outside testers can get too,
#                                       once Apple's Beta App Review passes it
#
#   scripts/testflight.sh --all          iOS, then tvOS, from one pinned commit
#
#
#   scripts/testflight.sh --tvos --archive-only        signed local Apple TV candidate
#   scripts/testflight.sh --tvos                       internal tvOS upload
#
#   scripts/testflight.sh --mac --archive-only         signed local Mac Catalyst archive
#   scripts/testflight.sh --mac                        internal macOS upload (separate from --all)
#   scripts/testflight.sh --mac --external             a Mac build the App Store can take, and
#                                                      outside testers. Never the default: an
#                                                      internal build can't be promoted later.
#
# The team has no Apple TV registered, so there is no tvOS development
# profile to archive with. The tvOS archive is built unsigned and signed for
# the App Store at export (a distribution profile needs no device): first to
# a local .ipa whose signature and entitlements are checked, then for upload.
# Its --archive-only signs that local .ipa too, so it uses the key below.
#
# See AGENTS.md and docs/DISTRIBUTION.md for distribution ownership.
#
# Needs the team in Config/Signing.local.xcconfig and the app made in App
# Store Connect for com.throwingwood.app. Signing is automatic: either the
# developer account signed in to Xcode (Settings > Accounts), which only a
# login session (Terminal) has, or an App Store Connect API key, which
# works from any shell: a team key with the Admin role (Apple's
# cloud-managed distribution certificate takes Admin), its
# AuthKey_<key id>.p8 in ~/.appstoreconnect/private_keys, and its ids in
# Config/AppStoreConnect.local, which git ignores:
#   ASC_KEY_ID=<key id>
#   ASC_ISSUER_ID=<issuer id>
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

options=Config/ExportOptions-TestFlight.plist
platform=iOS
scheme=ThrowingWood
archive_only=0
external=0
all=0
usage() { echo "Usage: scripts/testflight.sh [--all | --tvos] [--external | --archive-only] or --mac [--external | --archive-only]"; }
for arg in "$@"; do
  case $arg in
    --mac|--tvos|--all)
      [[ $platform == iOS && $all == 0 ]] || { usage >&2; exit 64; } ;;
  esac
  case $arg in
    --mac) platform=macOS; scheme=ThrowingWoodMac ;;
    --all) all=1 ;;
    --tvos) platform=tvOS; scheme=ThrowingWoodTV ;;
    --external) external=1 ;;
    --archive-only) archive_only=1 ;;
    --help|-h) usage; exit 0 ;;
    *) usage >&2; exit 64 ;;
  esac
done
if (( external && archive_only )); then usage >&2; exit 64; fi

if (( all )); then
  [[ $platform == iOS ]] || { usage >&2; exit 64; }
  TW_BATCH_COMMIT=$(git rev-parse HEAD)
  export TW_BATCH_COMMIT
  for target in iOS tvOS; do
    args=()
    if (( external )); then args+=(--external); fi
    if (( archive_only )); then args+=(--archive-only); fi
    if [[ $target == tvOS ]]; then args+=(--tvos); fi
    scripts/testflight.sh ${args[@]+"${args[@]}"}
  done
  exit 0
fi

signing=${THROWINGWOOD_SIGNING_CONFIG:-$root/Config/Signing.local.xcconfig}
if ! grep -qE '^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*[A-Z0-9]{10}' "$signing" 2>/dev/null; then
  echo "Set DEVELOPMENT_TEAM in Config/Signing.local.xcconfig or point THROWINGWOOD_SIGNING_CONFIG at your local signing config." >&2
  exit 1
fi
if [[ -n $(git status --porcelain) ]]; then
  echo "The checkout has changes. TestFlight builds come from a clean commit." >&2
  exit 1
fi
git fetch -q origin main
if ! git merge-base --is-ancestor HEAD origin/main; then
  echo "This commit isn't on main. TestFlight builds come from main." >&2
  exit 1
fi

sha=$(git rev-parse HEAD)
[[ ${TW_BATCH_COMMIT:-$sha} == "$sha" ]] || { echo "Release commit changed" >&2; exit 1; }
build=$(git rev-list --count "$sha")
version=$(scripts/version.sh)
# Identify the destination before uploading so an unavailable GitHub client is
# found while the operation can still be retried without another Apple build.
if (( ! archive_only )); then repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner); fi
auth=()
if [[ ( $archive_only == 0 || $platform == tvOS ) && -f Config/AppStoreConnect.local ]]; then
  key_id=$(sed -nE 's/^ASC_KEY_ID=([A-Z0-9]+)$/\1/p' Config/AppStoreConnect.local)
  issuer=$(sed -nE 's/^ASC_ISSUER_ID=([0-9a-f-]+)$/\1/p' Config/AppStoreConnect.local)
  key=$HOME/.appstoreconnect/private_keys/AuthKey_$key_id.p8
  if [[ -z $key_id || -z $issuer || ! -f $key ]]; then
    echo "Config/AppStoreConnect.local needs ASC_KEY_ID and ASC_ISSUER_ID, and the key in $HOME/.appstoreconnect/private_keys." >&2
    exit 1
  fi
  auth=(-authenticationKeyPath "$key" -authenticationKeyID "$key_id" -authenticationKeyIssuerID "$issuer")
fi

# Apple refuses a build number it already has, but only at the very end:
# ask first, so a commit already uploaded stops in seconds, not after the suite.
if (( ! archive_only )) && [[ -f Config/AppStoreConnect.local ]]; then
  case $platform in iOS) asc_platform=IOS ;; tvOS) asc_platform=TV_OS ;; macOS) asc_platform=MAC_OS ;; esac
  asc_json() { scripts/asc.swift GET "$1" 2>/dev/null | tail -n +2; }
  app_id=$(asc_json '/v1/apps?filter[bundleId]=com.throwingwood.app' |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["data"][0]["id"])' 2>/dev/null || true)
  if [[ -z $app_id ]]; then
    echo "Could not ask App Store Connect whether build $build is there; going on (Apple checks at upload)." >&2
  else
    taken=$(asc_json "/v1/builds?filter[app]=$app_id&filter[version]=$build&filter[preReleaseVersion.platform]=$asc_platform&limit=1" |
      python3 -c 'import json,sys; print(len(json.load(sys.stdin)["data"]))' 2>/dev/null || echo 0)
    if [[ $taken != 0 ]]; then
      echo "App Store Connect already has $platform build $build (this commit, $sha). Nothing to upload: it is in TestFlight." >&2
      # Only this script uploads, after the full suite passed for this commit, so the
      # build being there is the release record. A run that uploaded and then failed to
      # post the status is completed here.
      # A failed post does not stop the batch: the next platform posts it again.
      scripts/release-status.sh "$repo" "$sha" "$version" "$build" ||
        echo "release-tests is still missing on $sha; run the script again once GitHub answers." >&2
      if [[ -n ${TW_BATCH_COMMIT:-} ]]; then exit 0; fi
      exit 1
    fi
  fi
fi

build_dir=$root/build/testflight/$version-$build
if [[ $platform != iOS ]]; then build_dir=$build_dir/$platform; fi
mkdir -p "$build_dir"
out=$(mktemp -d "$build_dir/run.XXXXXX")
python3 scripts/check-release.py "$sha"
cp "$(python3 scripts/check-release.py "$sha" --log)" "$out/release-tests.log"
if [[ $(git rev-parse HEAD) != "$sha" || -n $(git status --porcelain) ]]; then
  echo "The checkout changed during the full suite. Start the release again." >&2
  exit 1
fi
if (( external )); then
  # Apple: builds uploaded as internal only "can only be added to internal
  # tester groups", so an outside testers' build leaves the key out.
  cp "$options" "$out/ExportOptions-external.plist"
  options=$out/ExportOptions-external.plist
  /usr/libexec/PlistBuddy -c "Delete :testFlightInternalTestingOnly" "$options"
  if [[ $platform == macOS ]]; then
    echo "This Mac build can go to the App Store, and to outside testers once Beta App Review passes it."
  else
    echo "For outside testers too, once Beta App Review passes it."
  fi
fi
archive="$out/$scheme.xcarchive"
echo "Throwing Wood for $platform $version, build $build ($sha)"
provision=()
if (( ! archive_only )); then provision=(-allowProvisioningUpdates); fi
unsigned=()
if [[ $platform == tvOS ]]; then
  # No development profile without a registered Apple TV: archive unsigned
  # and let the export sign it for the App Store.
  provision=()
  unsigned=(CODE_SIGNING_ALLOWED=NO)
  team=$(sed -nE 's/^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*([A-Z0-9]{10}).*$/\1/p' "$signing" | head -n 1)
  # An unsigned archive names no team, so the export options do.
  cp "$options" "$out/ExportOptions-tvOS.plist"
  options=$out/ExportOptions-tvOS.plist
  /usr/libexec/PlistBuddy -c "Add :teamID string $team" "$options"
fi
destination="generic/platform=$platform"
bundle="$scheme.app"
contents=""
apple_sign_in=NO
case "$platform" in
  iOS|macOS) apple_sign_in=YES ;;
esac
if [[ $platform == macOS ]]; then
  destination+=',variant=Mac Catalyst'
  bundle=ThrowingWood.app
  contents=/Contents
  internal=$(/usr/libexec/PlistBuddy -c 'Print :testFlightInternalTestingOnly' "$options" 2>/dev/null || echo false)
  wanted=true
  if (( external )); then wanted=false; fi
  if [[ $internal != "$wanted" ]]; then
    echo "The Mac export options do not match the build asked for." >&2
    exit 1
  fi
fi
xcodebuild -project ThrowingWood.xcodeproj -scheme "$scheme" -configuration Release \
  -destination "$destination" -archivePath "$archive" -xcconfig "$signing" \
  TW_APPLE_SIGN_IN="$apple_sign_in" \
  ${provision[@]+"${provision[@]}"} ${auth[@]+"${auth[@]}"} ${unsigned[@]+"${unsigned[@]}"} -quiet archive
app="$archive/Products/Applications/$bundle"
scripts/vendor-engine.sh check-artifact "$app"
archived=$(/usr/libexec/PlistBuddy -c 'Print :ThrowingWoodCommit' "$app$contents/Info.plist")
if [[ $archived != "$sha" || $(git rev-parse HEAD) != "$sha" || -n $(git status --porcelain) ]]; then
  echo "The archive or checkout differs from the tested commit. Start the release again." >&2
  exit 1
fi
if [[ $platform == tvOS ]]; then
  # Sign a local copy for the App Store and check it before anything uploads.
  local_options=$out/ExportOptions-tvOS-local.plist
  cp "$options" "$local_options"
  /usr/libexec/PlistBuddy -c "Set :destination export" "$local_options"
  xcodebuild -exportArchive -archivePath "$archive" \
    -exportOptionsPlist "$local_options" -exportPath "$out/signed" \
    -allowProvisioningUpdates ${auth[@]+"${auth[@]}"}
  ditto -x -k "$out/signed/$scheme.ipa" "$out/signed/ipa"
  signed_app="$out/signed/ipa/Payload/$scheme.app"
  codesign --verify --deep --strict "$signed_app"
  codesign -d --entitlements - --xml "$signed_app" > "$out/signed/entitlements.plist" 2>/dev/null
  has() { /usr/libexec/PlistBuddy -c "Print :$1" "$out/signed/entitlements.plist" 2>/dev/null; }
  if [[ $(has application-identifier) != "$team.com.throwingwood.app" || $(has get-task-allow) == true ]]; then
    echo "The signed Apple TV app is not an App Store build of com.throwingwood.app: $out/signed/entitlements.plist" >&2
    exit 1
  fi
  # An unsigned archive carries no entitlements of its own; any the target
  # declares must still be in the signed app.
  declared=$(xcodebuild -project ThrowingWood.xcodeproj -target "$scheme" -configuration Release \
    -xcconfig "$signing" -showBuildSettings 2>/dev/null | sed -nE 's/^[[:space:]]*CODE_SIGN_ENTITLEMENTS = (.+)$/\1/p')
  if [[ -n $declared ]]; then
    for k in $(/usr/libexec/PlistBuddy -c Print "$declared" | sed -nE 's/^    ([^ ]+) = .*$/\1/p'); do
      if ! has "$k" > /dev/null; then
        echo "The signed Apple TV app lacks $k from $declared. A registered Apple TV is needed to archive it signed." >&2
        exit 1
      fi
    done
  fi
  echo "Signed for the App Store: $out/signed/$scheme.ipa"
  if (( archive_only )); then exit 0; fi
else
  codesign --verify --deep --strict "$app"
fi
if [[ $platform == iOS || $platform == macOS ]]; then
  python3 -B scripts/check-apple-signin.py "$platform" "$app"
fi
if [[ $platform == macOS ]]; then
  test -f "$app/Contents/embedded.provisionprofile"
  for cpu in arm64 x86_64; do
    xcrun vtool -arch "$cpu" -show-build "$app/Contents/MacOS/ThrowingWood" | grep 'platform MACCATALYST'
  done
  codesign -d --entitlements - --xml "$app" > "$out/entitlements.plist" 2>/dev/null
  python3 - "$app" "$out" "$version" "$build" <<'PY'
import plistlib, sys
from pathlib import Path
app, out, version, build = sys.argv[1:]
info = plistlib.loads((Path(app) / "Contents/Info.plist").read_bytes())
if (info["CFBundleIdentifier"] != "com.throwingwood.app" or info["CFBundleSupportedPlatforms"] != ["MacOSX"]
        or info["CFBundleShortVersionString"] != version or info["CFBundleVersion"] != build):
    sys.exit("The signed Mac archive has the wrong bundle, platform or version")
actual = plistlib.loads((Path(out) / "entitlements.plist").read_bytes())
for name, value in plistlib.loads(Path("Config/ThrowingWoodMac.entitlements").read_bytes()).items():
    if actual.get(name) != value:
        sys.exit("Unexpected Mac archive entitlement: " + name)
PY
fi
if (( archive_only )); then
  echo "Verified signed archive: $archive"
  exit 0
fi
if [[ $platform == macOS ]]; then
  # The archive is signed for development. Export a local copy as the App Store
  # gets it and check that signature before anything uploads.
  local_options=$out/ExportOptions-macOS-local.plist
  cp "$options" "$local_options"
  /usr/libexec/PlistBuddy -c "Set :destination export" "$local_options"
  xcodebuild -exportArchive -archivePath "$archive" \
    -exportOptionsPlist "$local_options" -exportPath "$out/signed" \
    -allowProvisioningUpdates ${auth[@]+"${auth[@]}"}
  package=$(find "$out/signed" -maxdepth 1 -name '*.pkg')
  pkgutil --check-signature "$package"
  pkgutil --expand-full "$package" "$out/signed/pkg"
  signed_app=$(find "$out/signed/pkg" -type d -name ThrowingWood.app -prune)
  codesign --verify --deep --strict "$signed_app"
  python3 -B scripts/check-mac-export.py "$signed_app"
fi
xcodebuild -exportArchive -archivePath "$archive" \
  -exportOptionsPlist "$options" -exportPath "$out/export" \
  -allowProvisioningUpdates ${auth[@]+"${auth[@]}"}
printf '{"commit":"%s","version":"%s","build":%s,"platform":"%s","engine":"%s","upload":"accepted"}\n' \
  "$sha" "$version" "$build" "$platform" "$(scripts/vendor-engine.sh active-tag)" > "$out/manifest.json"
echo "Uploaded. App Store Connect takes a few minutes to process it; then it is in TestFlight."
# App Store promotion uses this same binary and commit. If GitHub is down
# after upload, run the script again: it finds the build at App Store Connect and
# posts the missing status without uploading (or repeat the command printed here).
scripts/release-status.sh "$repo" "$sha" "$version" "$build"
