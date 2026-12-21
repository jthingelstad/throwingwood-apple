#!/usr/bin/env bash
# The words contract: the web's contract/words.json (throwingwood-web contract/README.md),
# the words the web writes out as data from its own modules, copied byte for byte at one
# commit of the web. The app's own words are tested against it (WordsContractTests), so a
# word that drifts from the web's fails a test instead of being noticed on screen.
#
#   scripts/vendor-words.sh sync    copy contract/words.json at REF from the web checkout
#                                   beside this one (or $WEB_SOURCE), and record its sha256
#   scripts/vendor-words.sh check   the vendored file has the sha256 recorded here (CI; needs
#                                   no web checkout)
#
# Never edit the vendored file: the web writes it (node tools/contract.mjs write), then
# move REF, run sync, and follow every word the tests then name.
set -euo pipefail

# the web commit whose contract/words.json is vendored, and that file's sha256
REF=e4741599b5f81d2b79984b510a5c2ea22f5ea530
SHA256=8389374e7ee29bd505645949e3ebfc2ec6ae3c4485818439667a462ede3e9523

root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThrowingWoodKit/Tests/KubbPitchTests/Fixtures/words.json

check() {
  local got
  got=$(shasum -a 256 "$dest" | cut -d' ' -f1)
  if [ "$got" != "$SHA256" ]; then
    echo "vendor-words: $dest is not the web's contract/words.json at $REF (sha256 $got)" >&2
    exit 1
  fi
  echo "vendor-words: words.json is the web's at ${REF:0:8}"
}

case "${1:-}" in
  sync)
    source_dir=${WEB_SOURCE:-$root/../throwingwood-web}
    git -C "$source_dir" cat-file -e "$REF^{commit}" 2>/dev/null || {
      echo "vendor-words: $REF is not in $source_dir; fetch the web's main there first" >&2
      exit 1
    }
    git -C "$source_dir" show "$REF:contract/words.json" > "$dest"
    sum=$(shasum -a 256 "$dest" | cut -d' ' -f1)
    sed -i '' "s/^SHA256=.*/SHA256=$sum/" "$0"
    echo "vendor-words: copied words.json at ${REF:0:8} (sha256 $sum)"
    ;;
  check) check ;;
  *)
    echo "usage: scripts/vendor-words.sh sync|check" >&2
    exit 2
    ;;
esac
