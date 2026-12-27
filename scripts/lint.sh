#!/bin/bash
# The Swift linter (docs/AGENT-REFERENCE.md "The Swift linter"; CI's `checks` job).
#
#   scripts/lint.sh             fail on any finding that is not in the baseline
#   scripts/lint.sh baseline    write the baseline again, from every finding there is now
#
# Needs SwiftLint (`brew install swiftlint`); $SWIFTLINT names another copy. It only reads:
# nothing here formats or rewrites a Swift file.
set -euo pipefail
cd "$(dirname "$0")/.."

# CI installs this version (.github/workflows/test.yml): raise both together.
PINNED=0.65.1
SWIFTLINT=${SWIFTLINT:-swiftlint}
BASELINE=.swiftlint-baseline.json

# The apps and the kit, not their tests: a test that force unwraps nil fails, which is its
# job, and a player's app that does it quits. A fake is async because its protocol is, and a
# test compares a call with itself to show that it always answers the same.
SHIPPED=(ThrowingWood ThrowingWoodTV PitchDisplay ThrowingWoodKit/Sources)
SHIPPED_RULES=(force_unwrapping force_try force_cast implicitly_unwrapped_optional
  async_without_await identical_operands)

command -v "$SWIFTLINT" > /dev/null || { echo "No SwiftLint: brew install swiftlint" >&2; exit 2; }
version=$("$SWIFTLINT" version)
[[ $version == "$PINNED" ]] || echo "note: this is SwiftLint $version; CI runs $PINNED" >&2

everywhere=(lint --quiet --strict)
shipped=(lint --quiet --strict)
for rule in "${SHIPPED_RULES[@]}"; do shipped+=(--only-rule "$rule"); done

case "${1:-}" in
  "")
    failed=0
    "$SWIFTLINT" "${everywhere[@]}" --baseline "$BASELINE" || failed=1
    "$SWIFTLINT" "${shipped[@]}" --baseline "$BASELINE" "${SHIPPED[@]}" || failed=1
    if [[ $failed == 1 ]]; then
      echo "Fix each finding, or say why the line is right: // swiftlint:disable:next <rule>" >&2
      exit 1
    fi
    echo "SwiftLint: nothing new"
    ;;
  baseline)
    new=$(mktemp -d)
    trap 'rm -rf "$new"' EXIT
    # each exits 2 for the findings it writes down; a run that wrote nothing stops the merge
    "$SWIFTLINT" "${everywhere[@]}" --write-baseline "$new/everywhere.json" > /dev/null || true
    "$SWIFTLINT" "${shipped[@]}" --write-baseline "$new/shipped.json" "${SHIPPED[@]}" > /dev/null || true
    python3 - "$new/everywhere.json" "$new/shipped.json" "$BASELINE" << 'PY'
import json, sys
found = [f for path in sys.argv[1:3] for f in json.load(open(path))]
def place(f):
    v = f["violation"]
    return v["location"]["file"], v["location"]["line"], v["location"].get("character", 0), v["ruleIdentifier"]
found.sort(key=place)
with open(sys.argv[3], "w") as out:
    # one finding a line, so a change to the baseline can be read
    out.write("[\n" + ",\n".join(json.dumps(f, sort_keys=True, ensure_ascii=False) for f in found) + "\n]\n")
print(f"{len(found)} findings written to {sys.argv[3]}")
PY
    ;;
  *)
    echo "usage: scripts/lint.sh [baseline]" >&2
    exit 2
    ;;
esac
