#!/bin/bash
# Make a restored ThrowingWoodKit/.build reusable on a fresh checkout.
#   scripts/kit-cache.sh pin     before building on a restored cache
#   scripts/kit-cache.sh mark    after building, in the job that saves the cache;
#                                then build again before saving
#
# A checkout gives every file a new mtime, so SwiftPM recompiles all of the kit
# (and CLua and CMusl) even from a cache built on the same commit. pin gives every
# kit file one fixed old mtime, the time the cache's own build saw, then sets the
# files that differ from the commit the cache was built on (mark records it) to
# now, so exactly those recompile. A restored build with no recorded commit, or one
# that cannot be fetched, gets every file at now: a full rebuild, never a stale one.
# mark puts every file back at the fixed time and records the commit; the build
# after it recompiles what pin had marked, so the saved build has seen every file
# at the fixed time and a pull request recompiles only its own changes.
set -euo pipefail
cd "$(dirname "$0")/.."
kit=ThrowingWoodKit
record=$kit/.build/ci-commit
fixed() { find "$kit" -path "$kit/.build" -prune -o -exec touch -h -t 200101010000 {} +; }

case "${1:-}" in
  mark)
    fixed
    mkdir -p "$kit/.build"
    git rev-parse HEAD > "$record"
    ;;
  pin)
    fixed
    if [[ ! -d $kit/.build ]]; then
      echo "kit-cache: nothing restored; a full build"
      exit 0
    fi
    built=$(cat "$record" 2>/dev/null || true)
    if [[ $built =~ ^[0-9a-f]{40}$ ]] &&
       { git cat-file -e "$built^{commit}" 2>/dev/null ||
         git fetch --quiet --no-tags --depth=1 origin "$built" 2>/dev/null; }; then
      changed=0
      while IFS= read -r -d '' path; do
        touch "$path"
        changed=$((changed + 1))
      done < <(git diff --name-only --no-renames --diff-filter=d -z "$built" HEAD -- "$kit")
      echo "kit-cache: built on ${built:0:12}; $changed kit files changed since"
    else
      find "$kit" -path "$kit/.build" -prune -o -exec touch -h {} +
      echo "kit-cache: no usable record of the cached commit; rebuilding everything"
    fi
    ;;
  *)
    echo "usage: $0 pin|mark" >&2
    exit 2
    ;;
esac
