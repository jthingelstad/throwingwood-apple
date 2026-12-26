#!/usr/bin/env bash
# The web's contract (throwingwood-web contract/README.md), copied byte for byte at one
# commit of the web: contract/words.json, the words, analytics and api names and shared
# numbers the web writes out as data from its own modules (WordsContractTests,
# WordTablesContractTests, ContractTests), and contract/api-exchanges.json, a recorded
# request and answer for every api route (ApiExchangesTests). A word, a name or an answer
# that drifts from the web's fails a test instead of being noticed on screen. And
# contract/about.json, About's credits in every language, which the app ships
# (KubbRenderer/About.json), at its own commit: a name there needs no new words.
#
#   scripts/vendor-words.sh sync    copy the files at REF and ABOUT_REF from the web checkout
#                                   beside this one (or $WEB_SOURCE), and record their sha256s
#   scripts/vendor-words.sh check   the vendored files have the sha256s recorded here (CI; needs
#                                   no web checkout)
#
# Never edit the vendored files: the web writes them (node tools/contract.mjs write), then
# move REF, run sync, and follow every word the tests then name.
set -euo pipefail

# the web commit whose contract files are vendored, and each file's sha256
REF=edfb6bf65d61c8522f359b5b5629850d575c5607
SHA256=867f83785dbc98f9fac679e1b455c263dd3c63f788168f2a5f5f662b799d2157
EXCHANGES_SHA256=f86adb48159621e4db39874499382f094bcadbcd62e53342cd3571ef094dfc69
ABOUT_REF=ae51aea52bb7ad5e2550b58e3a599056efc6d74e
ABOUT_SHA256=db243f3ef80c971ef80401d807e4208dadf0365947e52fbb608ab8ab5cbf232a

root=$(cd "$(dirname "$0")/.." && pwd)
fixtures=$root/ThrowingWoodKit/Tests/KubbPitchTests/Fixtures
about=$root/ThrowingWoodKit/Sources/KubbRenderer/About.json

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
  [ "$(shasum -a 256 "$about" | cut -d' ' -f1)" = "$ABOUT_SHA256" ] || {
    echo "vendor-words: $about is not the web's contract/about.json at $ABOUT_REF" >&2
    exit 1
  }
  echo "vendor-words: About.json is the web's at ${ABOUT_REF:0:8}"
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
    git -C "$source_dir" show "$ABOUT_REF:contract/about.json" > "$about"
    credits=$(shasum -a 256 "$about" | cut -d' ' -f1)
    sum=$(shasum -a 256 "$fixtures/words.json" | cut -d' ' -f1)
    exchanges=$(shasum -a 256 "$fixtures/api-exchanges.json" | cut -d' ' -f1)
    sed -i '' -e "s/^SHA256=.*/SHA256=$sum/" -e "s/^EXCHANGES_SHA256=.*/EXCHANGES_SHA256=$exchanges/" -e "s/^ABOUT_SHA256=.*/ABOUT_SHA256=$credits/" "$0"
    echo "vendor-words: copied words.json and api-exchanges.json at ${REF:0:8}, About.json at ${ABOUT_REF:0:8}"
    ;;
  check) check ;;
  *)
    echo "usage: scripts/vendor-words.sh sync|check" >&2
    exit 2
    ;;
esac
