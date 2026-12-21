#!/bin/bash
# Record on GitHub that a commit's full suite passed and its build went to Apple.
#   scripts/release-status.sh <owner/repo> <commit> <version> <build>
# full.yml refuses a commit without this status. Idempotent: an existing success
# is left alone, so a rerun of scripts/testflight.sh restores a status that a
# failed post left missing, and posts nothing twice.
set -euo pipefail
repo=$1 sha=$2 version=$3 build=$4
[[ $sha =~ ^[0-9a-f]{40}$ ]] || { echo "release-status: not a full commit: $sha" >&2; exit 64; }
state=$(gh api "repos/$repo/commits/$sha/status" --paginate \
  --jq '.statuses[] | select(.context == "release-tests") | .state' | head -n 1) || state=unknown
if [[ $state == success ]]; then
  echo "release-tests is already success on $sha."
  exit 0
fi
status=(gh api --silent -X POST "repos/$repo/statuses/$sha"
  -f state=success -f context=release-tests -f description="Full Mac suite passed for Throwing Wood $version build $build")
if ! "${status[@]}"; then
  echo "Build $build is with Apple. Restore the release record without uploading again:" >&2
  printf ' %q' "${status[@]}" >&2
  printf '\n' >&2
  exit 1
fi
echo "Posted release-tests on $sha."
