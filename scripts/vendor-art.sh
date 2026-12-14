#!/usr/bin/env bash
# The avatars, the bots' avatars (3.0, web #403) and badge icons (Throwing Wood 2.1.2): the
# web's public/art/, renders of the engine's own pieces and scenes, copied byte for byte at one commit of the web's main.
#
#   scripts/vendor-art.sh sync    copy public/art/ at REF from the web checkout beside this
#                                 one (or $WEB_SOURCE) into ThrowingWoodKit's KubbRenderer/Art
#   scripts/vendor-art.sh check   every file the manifest names is there with its sha256,
#                                 and nothing else is (CI; needs no web checkout)
#
# Never edit the files here: the web renders them (tools/render-art.mjs), then move REF.
set -euo pipefail

# the web commit whose public/art/ is vendored
REF=c498f694caf7d430e6917ac5a61093a7ae6b9f59

root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThrowingWoodKit/Sources/KubbRenderer/Art

check() {
  python3 - "$dest" <<'PY'
import hashlib, json, os, sys
dest = sys.argv[1]
m = json.load(open(os.path.join(dest, "manifest.json")))
named = {"manifest.json"}
bad = []
for item in m["avatars"] + m.get("bots", []) + m["badges"]:
    for size, f in item["files"].items():
        named.add(f["path"])
        p = os.path.join(dest, f["path"])
        if not os.path.isfile(p):
            bad.append(f"missing {f['path']}")
        elif hashlib.sha256(open(p, "rb").read()).hexdigest() != f["sha256"]:
            bad.append(f"changed {f['path']}")
for d, _, files in os.walk(dest):
    for f in files:
        rel = os.path.relpath(os.path.join(d, f), dest)
        if rel not in named:
            bad.append(f"not in the manifest: {rel}")
if bad:
    print("vendor-art: the art is not the web's", *bad[:20], sep="\n  ")
    sys.exit(1)
print(f"vendor-art: {len(m['avatars'])} avatars, {len(m.get('bots', []))} bot avatars, {len(m['badges'])} badge icons, {len(named) - 1} files match the manifest (engine {m['engine']})")
PY
}

case "${1:-}" in
  sync)
    source_dir=${WEB_SOURCE:-$root/../kubb.thingelstad.xyz}
    git -C "$source_dir" cat-file -e "$REF^{commit}" 2>/dev/null || {
      echo "vendor-art: $REF is not in $source_dir; fetch the web's main there first" >&2
      exit 1
    }
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    git -C "$source_dir" archive "$REF" public/art | tar -x -C "$tmp"
    rm -rf "$dest"
    mkdir -p "$dest"
    # the contact sheet is for people; the app needs the manifest and the pictures
    cp "$tmp/public/art/manifest.json" "$dest/"
    cp -R "$tmp/public/art/avatars" "$tmp/public/art/bots" "$tmp/public/art/badges" "$dest/"
    check
    ;;
  check) check ;;
  *)
    echo "usage: scripts/vendor-art.sh sync|check" >&2
    exit 2
    ;;
esac
