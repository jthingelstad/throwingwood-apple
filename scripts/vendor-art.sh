#!/usr/bin/env bash
# The avatars, the bots' avatars (3.0, web #403) and badge icons (Throwing Wood 2.1.2): the
# web's public/art/, renders of the engine's own pieces and scenes, copied byte for byte at one commit of the web's main.
#
#   scripts/vendor-art.sh sync    copy public/art/ at REF from the web checkout beside this
#                                 one (or $WEB_SOURCE) into ThrowingWoodKit's KubbRenderer/Art
#   scripts/vendor-art.sh check   every file the manifest names is there with its sha256,
#                                 and nothing else is (CI; needs no web checkout)
#
# The wood chip's pictures (public/art/emotes/chips/) come the same way at CHIPS, into Art/chips.
#
# Never edit the files here: the web renders them (tools/render-art.mjs), then move REF.
set -euo pipefail

# the web commit whose public/art/ is vendored
REF=87c493b6ceca4086892b0d3d6aad68e9f851ad38
# the web commit whose public/art/emotes/chips/ is vendored
CHIPS=06cc3bed34366831a5fb0889556ee4bc73d0533a

root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThrowingWoodKit/Sources/KubbRenderer/Art

check() {
  python3 - "$dest" <<'PY'
import hashlib, json, os, sys
dest = sys.argv[1]
m = json.load(open(os.path.join(dest, "manifest.json")))
named = {"manifest.json", "chips/index.json"}
bad = []
for item in m["avatars"] + m.get("bots", []) + m["badges"]:
    for size, f in item["files"].items():
        named.add(f["path"])
        p = os.path.join(dest, f["path"])
        if not os.path.isfile(p):
            bad.append(f"missing {f['path']}")
        elif hashlib.sha256(open(p, "rb").read()).hexdigest() != f["sha256"]:
            bad.append(f"changed {f['path']}")
chips = [s for i in json.load(open(os.path.join(dest, "chips", "index.json")))["icons"] for s in i["sizes"]]
for s in chips:
    rel = "chips/" + s["asset"]
    named.add(rel)
    p = os.path.join(dest, rel)
    if not os.path.isfile(p):
        bad.append(f"missing {rel}")
    elif hashlib.sha256(open(p, "rb").read()).hexdigest() != s["sha256"]:
        bad.append(f"changed {rel}")
for d, _, files in os.walk(dest):
    for f in files:
        rel = os.path.relpath(os.path.join(d, f), dest)
        if rel not in named:
            bad.append(f"not in the manifest: {rel}")
if bad:
    print("vendor-art: the art is not the web's", *bad[:20], sep="\n  ")
    sys.exit(1)
print(f"vendor-art: {len(m['avatars'])} avatars, {len(m.get('bots', []))} bot avatars, {len(m['badges'])} badge icons, {len(chips)} chip pictures, {len(named) - 2} files match the manifest (engine {m['engine']})")
PY
}

case "${1:-}" in
  sync)
    source_dir=${WEB_SOURCE:-$root/../throwingwood-web}
    for commit in "$REF" "$CHIPS"; do
      git -C "$source_dir" cat-file -e "$commit^{commit}" 2>/dev/null || {
        echo "vendor-art: $commit is not in $source_dir; fetch the web there first" >&2
        exit 1
      }
    done
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    git -C "$source_dir" archive "$REF" public/art | tar -x -C "$tmp"
    rm -rf "$tmp/public/art/emotes/chips"
    git -C "$source_dir" archive "$CHIPS" public/art/emotes/chips | tar -x -C "$tmp"
    rm -rf "$dest"
    mkdir -p "$dest"
    # the contact sheet is for people; the app needs the manifest and the pictures
    cp "$tmp/public/art/manifest.json" "$dest/"
    cp -R "$tmp/public/art/avatars" "$tmp/public/art/bots" "$tmp/public/art/badges" "$tmp/public/art/emotes/chips" "$dest/"
    check
    ;;
  check) check ;;
  *)
    echo "usage: scripts/vendor-art.sh sync|check" >&2
    exit 2
    ;;
esac
