#!/bin/bash
# Make a restored build (the kit's .build, or an app's derived data) reusable on a fresh
# checkout.
#   scripts/build-cache.sh pin <build folder> [folder]    before building on a restored one
#   scripts/build-cache.sh mark <build folder> [folder]   after building, in the job that
#                                                         saves it; then build again
# folder is what the build reads: ThrowingWoodKit for the kit, else the whole checkout.
#
# A checkout gives every file a new mtime, so SwiftPM and Xcode recompile everything even
# from a build of the same commit. pin gives every file one fixed old mtime, the time the
# saved build saw, then sets the files that differ from the commit it was built on (mark
# records it) to now, so exactly those recompile. A restored build with no recorded
# commit, or one that cannot be fetched, gets every file at now: a full rebuild, never a
# stale one. mark puts every file back at the fixed time and records the commit; the build
# after it recompiles what pin had marked, so the saved build has seen every file at the
# fixed time and a pull request recompiles only its own changes.
set -euo pipefail
usage() { echo "usage: $0 pin|mark <build folder> [folder]" >&2; exit 2; }
[[ $# -ge 2 ]] || usage
build=$2
cd "$(dirname "$0")/.."
source=${3:-.}
record=$build/ci-commit
files() {
  find "$source" \( -name .git -o -name .build -o -path ./build \) -prune -o \
    -exec touch -h "$@" {} +
}
fixed() { files -t 200101010000; }

case $1 in
  mark)
    fixed
    mkdir -p "$build"
    git rev-parse HEAD > "$record"
    ;;
  pin)
    fixed
    if [[ ! -d $build ]]; then
      echo "build-cache: nothing restored; a full build"
      exit 0
    fi
    # Neither SwiftPM nor Xcode removes a resource folder's file that is gone from the
    # source (in 2026-11 dropped engines stayed in a cached bundle). They are cheap to copy.
    find "$build" -type d -name 'ThrowingWoodKit_*.bundle' -prune -exec rm -rf {} +
    built=$(cat "$record" 2>/dev/null || true)
    if [[ $built =~ ^[0-9a-f]{40}$ ]] &&
       { git cat-file -e "$built^{commit}" 2>/dev/null ||
         git fetch --quiet --no-tags --depth=1 origin "$built" 2>/dev/null; }; then
      changed=0
      while IFS= read -r -d '' path; do
        [[ -e $path || -L $path ]] || continue  # outside the sparse checkout
        touch -h "$path"
        changed=$((changed + 1))
      done < <(git diff --name-only --no-renames --diff-filter=d -z "$built" HEAD -- "$source")
      echo "build-cache: built on ${built:0:12}; $changed files changed since"
    else
      files
      echo "build-cache: no usable record of the saved commit; rebuilding everything"
    fi
    ;;
  *) usage ;;
esac
