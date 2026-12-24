#!/bin/bash
# Play a selection of the kit's tests in several processes side by side.
#   LANES='["filter", "filter"]' [ROLLBACK=true] scripts/kit-tests.sh
# Most kit tests queue for one process's main actor, so one `swift test` leaves most of a
# runner idle. scripts/ci.py shares the suites out: each lane is a disjoint filter. Every
# lane's log is printed whole; one failed lane, or one that ran nothing, fails the run.
# ROLLBACK=true plays the engine sync's rollback test (scripts/test-vendor-engine.sh) too.
set -euo pipefail
cd "$(dirname "$0")/.."
filters=()
while IFS= read -r filter; do filters+=("$filter"); done < <(jq -er '.[]' <<< "$LANES")
(( ${#filters[@]} > 0 )) || { echo "No kit tests selected" >&2; exit 1; }
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

rollback=
if [[ ${ROLLBACK:-} == true ]]; then
  scripts/test-vendor-engine.sh > "$logs/rollback" 2>&1 &
  rollback=$!
fi
swift build --build-tests --disable-index-store --package-path ThrowingWoodKit
pids=()
for i in "${!filters[@]}"; do
  # The build is done: the lanes only read it, so they need not wait for each other's lock.
  swift test --skip-build --ignore-lock --disable-index-store --package-path ThrowingWoodKit \
    --filter "${filters[$i]}" > "$logs/$i" 2>&1 &
  pids+=($!)
done
failed=0
for i in "${!pids[@]}"; do
  status=0
  wait "${pids[$i]}" || status=$?
  echo "::group::lane $((i + 1)) of ${#pids[@]}"
  cat "$logs/$i"
  echo "::endgroup::"
  if (( status != 0 )); then
    grep -aE "recorded an issue|error:|Fatal error|✘" "$logs/$i" | head -n 40 || true
    echo "Lane $((i + 1)) failed ($status)"; failed=1
  elif ! grep -aqE "Test run with [1-9][0-9]* test|Executed [1-9][0-9]* test" "$logs/$i"; then
    echo "Lane $((i + 1)) ran no test"; failed=1
  fi
done
if [[ -n $rollback ]]; then
  wait "$rollback" || { echo "The sync rollback test failed"; failed=1; }
  cat "$logs/rollback"
fi
exit "$failed"
