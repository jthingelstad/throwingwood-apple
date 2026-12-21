#!/bin/bash
# Wait for another job of this workflow run to finish, and succeed only if it passed.
#   scripts/wait-for-job.sh <owner/repo> <run id> <job name> <seconds>
# The iPhone UI runners start beside the shared build, so their simulators boot while
# it is made; this is where they wait for it. Needs GH_TOKEN with actions: read.
set -euo pipefail
repo=$1 run=$2 name=$3 limit=$4
started=$SECONDS
while (( SECONDS - started < limit )); do
  # filter=latest: a rerun of only the failed jobs still finds the build that passed.
  state=$(gh api "repos/$repo/actions/runs/$run/jobs?filter=latest&per_page=100" \
    --jq ".jobs[] | select(.name == \"$name\") | \"\(.status) \(.conclusion)\"" | head -n 1) || state=""
  case $state in
    "completed success") echo "$name passed after $(( SECONDS - started ))s"; exit 0 ;;
    completed*) echo "$name ended: $state" >&2; exit 1 ;;
  esac
  sleep 10
done
echo "$name did not finish within ${limit}s" >&2
exit 1
