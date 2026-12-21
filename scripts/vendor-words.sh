#!/usr/bin/env bash
# The web's contract (throwingwood-web contract/README.md), copied byte for byte at one
# commit of the web: contract/words.json, the words, analytics and api names and shared
# numbers the web writes out as data from its own modules (WordsContractTests,
# WordTablesContractTests, ContractTests), and contract/api-exchanges.json, a recorded
# request and answer for every api route (ApiExchangesTests). A word, a name or an answer
# that drifts from the web's fails a test instead of being noticed on screen.
#
#   scripts/vendor-words.sh sync    copy both files at REF from the web checkout
#                                   beside this one (or $WEB_SOURCE), and record its sha256
#   scripts/vendor-words.sh check   the vendored files have the sha256s recorded here (CI; needs
#                                   no web checkout)
#
# Never edit the vendored files: the web writes them (node tools/contract.mjs write), then
# move REF, run sync, and follow every word the tests then name.
set -euo pipefail

# the web commit whose contract files are vendored, and each file's sha256
REF=8712fa01ef5dcdbb946e50b76ac3ff73903fc18d
SHA256=4cb530927801a5eea71bd2fb6f3fd240cf39df112d4d30882eaebb92a0202636
EXCHANGES_SHA256=aa1b56eb8e3e42a5a8a9ecc794e0d4cbb9725244d2b9fdfecaef7882f8993f5c

root=$(cd "$(dirname "$0")/.." && pwd)
fixtures=$root/ThrowingWoodKit/Tests/KubbPitchTests/Fixtures

check_one() {
  local file=$1 want=$2 got
  got=$(shasum -a 256 "$fixtures/$file" | cut -d' ' -f1)
  if [ "$got" != "$want" ]; then
    echo "vendor-words: $fixtures/$file is not the web's contract/$file at $REF (sha256 $got)" >&2
    exit 1
  fi
}

check() {
  check_one words.json "$SHA256"
  check_one api-exchanges.json "$EXCHANGES_SHA256"
  echo "vendor-words: words.json and api-exchanges.json are the web's at ${REF:0:8}"
}

case "${1:-}" in
  sync)
    source_dir=${WEB_SOURCE:-$root/../throwingwood-web}
    git -C "$source_dir" cat-file -e "$REF^{commit}" 2>/dev/null || {
      echo "vendor-words: $REF is not in $source_dir; fetch the web's main there first" >&2
      exit 1
    }
    git -C "$source_dir" show "$REF:contract/words.json" > "$fixtures/words.json"
    git -C "$source_dir" show "$REF:contract/api-exchanges.json" > "$fixtures/api-exchanges.json"
    sum=$(shasum -a 256 "$fixtures/words.json" | cut -d' ' -f1)
    exchanges=$(shasum -a 256 "$fixtures/api-exchanges.json" | cut -d' ' -f1)
    sed -i '' -e "s/^SHA256=.*/SHA256=$sum/" -e "s/^EXCHANGES_SHA256=.*/EXCHANGES_SHA256=$exchanges/" "$0"
    echo "vendor-words: copied words.json and api-exchanges.json at ${REF:0:8}"
    ;;
  check) check ;;
  *)
    echo "usage: scripts/vendor-words.sh sync|check" >&2
    exit 2
    ;;
esac
