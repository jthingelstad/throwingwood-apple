#!/bin/bash
# Run from the Apple repo. The web owns the shared examples.
set -eu
cd "$(dirname "$0")/.."
source_file="${WEB_REPO:-../kubb.thingelstad.xyz}/tests/fixtures/social-contract.json"
dest=ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/social-contract.json
case "${1:-check}" in
  sync) cp "$source_file" "$dest" ;;
  check) cmp "$source_file" "$dest" ;;
  *) exit 2 ;;
esac
