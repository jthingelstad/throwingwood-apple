#!/bin/bash
# The game engine, vendored from a tagged release of kubb-engine
# (jthingelstad/kubb-engine), byte for byte, as the engine's own docs ask
# (its docs/VERSIONING.md "Releases and vendoring"). The app carries its own
# release's engine and the previous release's (Jamie, 2026-12-08: "the Apple
# apps carry their own release's engine and the previous release's";
# docs/ENGINES.md):
#
#   ThrowingWoodKit/Sources/KubbEngine/Engine/   the newest engine (TAG):
#       core/, pitch/, session/, tune/, version.lua, engine.json (the engine's
#       manifest: its version and a sha256 for every Lua file) and LICENSE
#   ThrowingWoodKit/Sources/KubbEngine/Engines/<major.minor>/   the previous
#       release's engine (OLDER), laid out the same way, only while OLDER names
#       it (Package.swift then copies Engines as a resource; check holds the two
#       together)
#   ThrowingWoodKit/Sources/KubbEngine/Supported.swift   OLDER's major.minor as
#       compiled code, written by sync, so a stale build's resource folder is
#       never carried
#   ThrowingWoodKit/Sources/CKubbPhysics/native/   the newest's physics in C
#       (its native/phys*: docs/ENGINES.md "The physics in C")
#   ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/   the newest's
#       golden driver and corpus (tests/golden/drive.lua and hashes.json), the
#       hashes its reference platform gives, which the tests must match
#   ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/engines/<major.minor>/golden/
#       the same for OLDER
#
#   scripts/vendor-engine.sh sync    copy them from the kubb-engine checkout
#                                    beside this repo, at its tag (the tag's
#                                    tree, never the working tree; the
#                                    checkout is only read)
#   scripts/vendor-engine.sh check   the vendored copy is the release its tag
#                                    names: every Lua file as its engine.json
#                                    says, byte for byte, no file missing or
#                                    extra, the corpus recorded by this engine
#                                    version or the release it retains
#                                    (kubb-engine docs/VERSIONING.md), for TAG
#                                    and OLDER alike, and no engine folder or
#                                    corpus that OLDER does not name. Needs no
#                                    kubb-engine checkout (CI runs it)
#
#   scripts/vendor-engine.sh check-artifact path/to/game.app
#                                    check the engines in this built app or
#                                    archive: the newest, OLDER's, nothing else
#
# A patch of the newest: change TAG, run sync, then the tests (AGENTS.md). A new
# release's minor: put the old TAG in OLDER (the previous release's engine, at
# most one), set TAG, add .copy("Engines") to the KubbEngine target in
# Package.swift, run sync, then the tests. To stop carrying the older engine:
# empty OLDER, take the copy out of Package.swift and run sync.

set -euo pipefail

# The engines this build carries, decided here and nowhere else (docs/ENGINES.md): the
# release every match plays on, and the previous release's (at most one). App 4.0 carries
# 4.1 alone (Jamie, 2026-12-26: "Drop both", of 3.3 and 3.2).
TAG=v4.1.8
OLDER=()
# Development solo only. Not advertised by the normal catalog or used to
# migrate a saved game. The resource and corpus use the same checks as OLDER.
DEVELOPMENT=
beside=(${OLDER[@]+"${OLDER[@]}"})
if [[ -n $DEVELOPMENT ]]; then beside+=("$DEVELOPMENT"); fi

root=$(cd "$(dirname "$0")/.." && pwd)
source_dir=${KUBB_ENGINE_SOURCE:-$root/../kubb-engine}
sources=$root/ThrowingWoodKit/Sources/KubbEngine
fixtures=$root/ThrowingWoodKit/Tests/KubbEngineTests/Fixtures
engine=$sources/Engine
golden=$fixtures/golden
supported=$sources/Supported.swift
physics=$root/ThrowingWoodKit/Sources/CKubbPhysics/native

minor_of() { local v=${1#v}; echo "${v%.*}"; }
# Where the engine of tag $1 and its golden corpus live, under root $2 (the checkout's
# sources and fixtures, or the sync's staging directory).
engine_dir() { [[ $1 == "$TAG" ]] && echo "$2/Engine" || echo "$2/Engines/$(minor_of "$1")"; }
golden_dir() { [[ $1 == "$TAG" ]] && echo "$2/golden" || echo "$2/engines/$(minor_of "$1")/golden"; }

# OLDER as compiled code (Supported.swift): the bundle's Engines/ folder can outlive a
# change (SwiftPM leaves a resource folder Package.swift no longer copies), but compiled
# code is rebuilt from source, so Engine.carried takes an older engine only when this
# list names it.
supported_swift() { # <the newest's engine.json>
  local list="" tag development=nil
  if [[ -n $DEVELOPMENT ]]; then development="\"$(minor_of "$DEVELOPMENT")\""; fi
  for tag in ${OLDER[@]+"${OLDER[@]}"}; do list+="${list:+, }\"$(minor_of "$tag")\""; done
  cat <<SWIFT
// Written by scripts/vendor-engine.sh sync from its OLDER (never by hand): the older
// engine this build carries beside the newest, by major.minor (docs/ENGINES.md).
extension Engine {
  static let supportedOlder: [String] = [$list]
  static let developmentMinor: String? = $development
  /// The engine CKubbPhysics was made from, and that C's hash in its engine.json.
  static let physicsVersion = "$(jq -er .version "$1")"
  static let physicsHash = "$(jq -er '.native["native/phys_gen.h"]' "$1")"
}
SWIFT
}

# What is copied: engine paths into the engine's folder, test paths into golden/.
engine_paths=(core pitch session tune version.lua engine.json LICENSE)
golden_files=(drive.lua hashes.json)

sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

# Run on the two golden files copied from tag $2. Record both byte digests so a
# different driver or an edited corpus with the same version cannot pass check.
golden_pin() {
  jq -e --arg tag "$2" --arg driver "$(sha "$1/drive.lua")" --arg hashes "$(sha "$1/hashes.json")" '
    select((.version | type) == "string" and (.matches | type) == "array" and (.matches | length) > 0) |
    {tag: $tag, corpus: .version, matches: (.matches | length), sha256: {"drive.lua": $driver, "hashes.json": $hashes}}
  ' "$1/hashes.json"
}

# The checkout is touched only after both staged directories have passed check_engine.
stage_engine() {
  local tag=$1 engine=$2 golden=$3 path f commit
  commit=$(git -C "$source_dir" rev-parse --verify --quiet "refs/tags/$tag^{commit}") || {
    echo "$source_dir has no tag $tag; fetch its tags first." >&2; exit 1;
  }
  local paths=("${engine_paths[@]}")
  # Engines from 4.0 on carry the game modes.
  if git -C "$source_dir" cat-file -e "$commit:modes" 2>/dev/null; then paths+=(modes); fi
  mkdir -p "$engine" "$golden"
  # Blobs straight from the tag's tree: no working tree, no filters.
  git -C "$source_dir" ls-tree -r --name-only "$commit" -- "${paths[@]}" > "$stage/files"
  while IFS= read -r path; do
    # The modes tree also holds authoring notes, outside the release manifest.
    if [[ $path == modes/* && $path != *.lua ]]; then continue; fi
    mkdir -p "$engine/$(dirname "$path")"
    git -C "$source_dir" cat-file blob "$commit:$path" > "$engine/$path"
  done < "$stage/files"
  for path in "${paths[@]}"; do
    [[ -e $engine/$path ]] || { echo "missing from $tag: $path" >&2; exit 1; }
  done
  for f in "${golden_files[@]}"; do
    git -C "$source_dir" cat-file blob "$commit:tests/golden/$f" > "$golden/$f"
  done
  golden_pin "$golden" "$tag" > "$golden/pin.json"
  echo "vendored kubb-engine $tag (${commit:0:7}) and its golden driver and corpus"
}

# The newest's physics in C, as its engine.json names it.
physics_names() { jq -r '.native | to_entries[] | select(.key | test("^native/phys[a-z_]*[.][ch]$")) | "\(.key) \(.value)"' "$1"; }

stage_physics() { # <engine.json> <folder>
  local name want
  mkdir -p "$2"
  while read -r name want; do
    git -C "$source_dir" cat-file blob "$TAG:$name" > "$2/${name#native/}"
  done < <(physics_names "$1")
}

check_physics() { # <engine.json> <folder>
  local name want count=0 f
  [[ -f $1 ]] || return 0
  while read -r name want; do
    count=$((count + 1))
    [[ -f $2/${name#native/} && $(sha "$2/${name#native/}") == "$want" ]] ||
      fail "physics: $name is not $TAG's; run sync"
  done < <(physics_names "$1")
  (( count > 0 )) || fail "physics: $TAG's engine.json names no C"
  f=$(find "$2" -type f 2> /dev/null | wc -l)
  (( f == count )) || fail "physics: $((f)) files in ${2#"$root"/}, engine.json names $count; run sync"
}

check_engine() {
  local tag=$1 engine=$2 golden=$3 version count name want f corpus named
  corpus=none
  [[ -f $engine/engine.json ]] || { fail "no ${engine#"$root"/}/engine.json; run sync"; return; }
  version=$(jq -er .version "$engine/engine.json")
  [[ "v$version" == "$tag" ]] || fail "$(minor_of "$tag"): engine.json is version $version, the tag is $tag; run sync"
  # Parse the complete map before checking files, so malformed entries fail validation.
  named=$(jq -er '.files | select(type == "object" and length > 0) | to_entries[] |
    if (.key | test("^[^[:space:]]+[.]lua$") and all(split("/")[]; length > 0 and . != "." and . != "..")) and (.value | test("^[0-9a-f]{64}$"))
    then "\(.key) \(.value)" else error("invalid file in engine manifest") end' "$engine/engine.json") || {
    fail "invalid or empty files map in engine.json"; return;
  }
  count=0
  while read -r name want; do
    count=$((count + 1))
    if [[ ! -f $engine/$name ]]; then
      fail "missing: $name"
    elif [[ $(sha "$engine/$name") != "$want" ]]; then
      fail "changed: $name (vendored files are never edited; fix it in kubb-engine and move to its next tag)"
    fi
  done <<< "$named"
  # Nothing beside what engine.json names, but its own LICENSE and itself.
  named=$'\n'$named
  while IFS= read -r f; do
    name=${f#"$engine"/}
    case $name in engine.json | LICENSE) continue ;; esac
    [[ $named == *$'\n'"$name "* ]] || fail "extra: $name (not in engine.json)"
  done < <(find "$engine" -type f | LC_ALL=C sort)
  [[ -s $engine/LICENSE ]] || fail "missing: LICENSE"
  for f in "${golden_files[@]}"; do [[ -s $golden/$f ]] || fail "missing: golden/$f"; done
  if [[ -s $golden/hashes.json ]]; then
    corpus=$(jq -er .version "$golden/hashes.json")
    if [[ ! -s $golden/pin.json ]] || ! golden_pin "$golden" "$tag" | cmp -s - "$golden/pin.json"; then
      fail "golden files differ from the pin for $tag; run sync"
    fi
  fi
  if [[ $status == 0 ]]; then
    echo "engine $(minor_of "$tag"): kubb-engine $tag, $count files match engine.json, golden corpus recorded by $corpus"
  fi
}

# OLDER is the previous release's engine: at most one, a minor below TAG's.
check_older() {
  local tag
  if [[ -n $DEVELOPMENT ]]; then
    [[ $(minor_of "$DEVELOPMENT") != "$(minor_of "$TAG")" ]] || fail "DEVELOPMENT duplicates TAG"
    for tag in ${OLDER[@]+"${OLDER[@]}"}; do
      [[ $(minor_of "$tag") != "$(minor_of "$DEVELOPMENT")" ]] || fail "DEVELOPMENT duplicates OLDER"
    done
  fi
  (( ${#OLDER[@]} <= 1 )) || fail "OLDER names ${#OLDER[@]} engines; the app carries the previous release's alone"
  for tag in ${OLDER[@]+"${OLDER[@]}"}; do
    [[ $(minor_of "$tag") != "$(minor_of "$TAG")" ]] || fail "OLDER $tag is TAG's own minor"
    [[ $(printf '%s\n%s\n' "$(minor_of "$tag")" "$(minor_of "$TAG")" | sort -t. -k1,1n -k2,2n | head -1) == "$(minor_of "$tag")" ]] ||
      fail "OLDER $tag is newer than TAG $TAG"
  done
}

# Whether OLDER or DEVELOPMENT names the engine of major.minor $1.
pinned() {
  local tag
  for tag in ${beside[@]+"${beside[@]}"}; do [[ $(minor_of "$tag") == "$1" ]] && return 0; done
  return 1
}

status=0
fail() { echo "$*" >&2; status=1; }

check_package() {
  [[ -f $root/ThrowingWoodKit/Package.swift ]] || { fail "missing: Package.swift"; return; }
  if grep -Eq '^[^/]*\.copy\("Engines"\)' "$root/ThrowingWoodKit/Package.swift"; then
    (( ${#beside[@]} > 0 )) || fail "Package.swift copies Engines, but OLDER names no engine"
  else
    (( ${#beside[@]} == 0 )) || fail "OLDER names ${beside[*]}, but Package.swift does not copy Engines"
  fi
}

# Keep the old engine and fixtures together until the entire install succeeds.
finish_sync() {
  local result=$? i
  trap - EXIT
  trap '' HUP INT TERM
  if [[ $result != 0 && -d $stage/backup ]]; then
    for i in "${!destinations[@]}"; do
      if [[ -e $stage/backup/$i || -L $stage/backup/$i ]]; then
        rm -rf "${destinations[$i]}"
        mv "$stage/backup/$i" "${destinations[$i]}"
      elif [[ -f $stage/absent-$i ]]; then
        rm -rf "${destinations[$i]}"
      fi
    done
  fi
  rm -rf "$stage"
  exit "$result"
}

case "${1:-}" in
  active-tag)
    case "$(cat "$root/VERSION")" in
      4.*) echo "${DEVELOPMENT:-$TAG}" ;;
      *) echo "$TAG" ;;
    esac
    ;;
  sync)
    check_older
    [[ $status == 0 ]] || exit "$status"
    stage=$root/.vendor-engine.sync
    mkdir "$stage" || { echo "sync staging directory in use: $stage" >&2; exit 1; }
    destinations=("$engine" "$golden" "$sources/Engines" "$fixtures/engines" "$supported" "$physics")
    trap finish_sync EXIT
    trap 'exit 1' HUP INT TERM
    # sources and fixtures staged apart: Engines/ and engines/ are one name on a
    # case-insensitive volume
    mkdir "$stage/src" "$stage/fix"
    for tag in "$TAG" ${beside[@]+"${beside[@]}"}; do
      stage_engine "$tag" "$(engine_dir "$tag" "$stage/src")" "$(golden_dir "$tag" "$stage/fix")"
      check_engine "$tag" "$(engine_dir "$tag" "$stage/src")" "$(golden_dir "$tag" "$stage/fix")"
    done
    supported_swift "$stage/src/Engine/engine.json" > "$stage/src/Supported.swift"
    stage_physics "$stage/src/Engine/engine.json" "$stage/src/native"
    check_physics "$stage/src/Engine/engine.json" "$stage/src/native"
    check_package
    [[ $status == 0 ]] || exit "$status"
    mkdir -p "$sources" "$fixtures" "$stage/backup"
    for i in "${!destinations[@]}"; do
      if [[ -e ${destinations[$i]} || -L ${destinations[$i]} ]]; then
        mv "${destinations[$i]}" "$stage/backup/$i"
      else
        touch "$stage/absent-$i"
      fi
    done
    mv "$stage/src/Engine" "$engine"
    mv "$stage/fix/golden" "$golden"
    if (( ${#beside[@]} > 0 )); then
      mv "$stage/src/Engines" "$sources/Engines"
      mv "$stage/fix/engines" "$fixtures/engines"
    fi
    mv "$stage/src/Supported.swift" "$supported"
    mv "$stage/src/native" "$physics"
    ;;
  check)
    check_older
    for tag in "$TAG" ${beside[@]+"${beside[@]}"}; do
      check_engine "$tag" "$(engine_dir "$tag" "$sources")" "$(golden_dir "$tag" "$fixtures")"
    done
    # No engine folder or corpus beside them that OLDER does not name.
    for d in "$sources/Engines" "$fixtures/engines"; do
      [[ -d $d ]] || continue
      for f in "$d"/*; do
        [[ -e $f ]] || continue
        pinned "$(basename "$f")" || fail "older engine: ${f#"$root"/} is not in OLDER or DEVELOPMENT (run sync)"
      done
    done
    if [[ ! -f $supported ]]; then
      fail "missing: ${supported#"$root"/}; run sync"
    elif ! supported_swift "$engine/engine.json" | cmp -s - "$supported"; then
      fail "${supported#"$root"/} differs from OLDER; run sync"
    fi
    check_physics "$engine/engine.json" "$physics"
    check_package
    exit $status
    ;;
  check-artifact)
    artifact=${2:?supply the built app, engine bundle, or archive}
    [[ -d $artifact ]] || { echo "no built artifact: $artifact" >&2; exit 1; }
    bundles=$(find "$artifact" -type d -name 'ThrowingWoodKit_KubbEngine.bundle' -prune)
    [[ -n $bundles ]] || { echo "no engine bundle in $artifact" >&2; exit 1; }
    while IFS= read -r bundle; do
      resources=$bundle
      [[ ! -d $bundle/Contents/Resources ]] || resources=$bundle/Contents/Resources
      diff -qr "$engine" "$resources/Engine" || fail "engine in $bundle differs from vendored $TAG"
      # The older engine OLDER names, as vendored, and nothing else.
      if [[ -d $resources/Engines ]]; then
        for f in "$resources/Engines"/* "$resources/Engines"/.[!.]*; do
          [[ -e $f ]] || continue
          pinned "$(basename "$f")" || fail "older engine $(basename "$f") in $bundle is not in OLDER or DEVELOPMENT"
        done
      elif [[ -e $resources/Engines ]]; then
        fail "older engines in $bundle"
      fi
      for tag in ${beside[@]+"${beside[@]}"}; do
        diff -qr "$sources/Engines/$(minor_of "$tag")" "$resources/Engines/$(minor_of "$tag")" ||
          fail "engine $(minor_of "$tag") in $bundle differs from vendored $tag"
      done
    done <<< "$bundles"
    exit $status
    ;;
  *)
    echo "usage: scripts/vendor-engine.sh sync | check | active-tag | check-artifact path" >&2
    exit 64
    ;;
esac
