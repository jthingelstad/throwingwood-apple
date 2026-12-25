#!/usr/bin/env bash
# Power Kubb's look, from the web at one commit: the moves' icons and the bolt
# (src/modes/power/moves.js draws them as SVG; here each is that SVG as a PNG), and the
# colours of the meter's tray, the aiming of a move and the moves on the pitch
# (src/modes/power/style.css, fx.js and hud.js), and the Forge's colours and sizes
# (src/modes/power/forge.js PAINT and tune, src/render/palette.js TEAM). Nothing here is
# drawn or typed by hand.
#
#   scripts/vendor-power-art.sh sync    read the web's files at REF from the web checkout
#                                       beside this one (or $WEB_SOURCE, with its packages
#                                       installed: the SVG is drawn by its resvg) and write
#                                       ThrowingWoodKit/Sources/KubbRenderer/PowerArt
#   scripts/vendor-power-art.sh check   every file look.json names is there with its
#                                       sha256, and nothing else is (CI; needs no web checkout)
#
# Never edit the files in PowerArt: change the web, then move REF and sync.
set -euo pipefail

# the web commit whose Power Kubb is vendored
REF=5264f2270856c4bf09523bd1c4f17d95061f66d5

root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThrowingWoodKit/Sources/KubbRenderer/PowerArt

check() {
  python3 - "$dest" <<'PY'
import hashlib, json, os, sys
dest = sys.argv[1]
look = json.load(open(os.path.join(dest, "look.json")))
named, bad = {"look.json"}, []
for name, icon in look["icons"].items():
    named.add(icon["path"])
    p = os.path.join(dest, icon["path"])
    if not os.path.isfile(p):
        bad.append(f"missing {icon['path']}")
    elif hashlib.sha256(open(p, "rb").read()).hexdigest() != icon["sha256"]:
        bad.append(f"changed {icon['path']}")
for f in os.listdir(dest):
    if f not in named:
        bad.append(f"not in look.json: {f}")
if bad:
    print("vendor-power-art: the art is not the web's", *bad, sep="\n  ")
    sys.exit(1)
print(f"vendor-power-art: {len(look['icons'])} icons and {len(look['colors'])} colours of the web at {look['web'][:8]}")
PY
}

case "${1:-}" in
  sync)
    source_dir=${WEB_SOURCE:-$root/../throwingwood-web}
    git -C "$source_dir" cat-file -e "$REF^{commit}" 2>/dev/null || {
      echo "vendor-power-art: $REF is not in $source_dir; fetch the web's main there first" >&2
      exit 1
    }
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    for f in moves.js style.css fx.js hud.js forge.js; do
      git -C "$source_dir" show "$REF:src/modes/power/$f" > "$tmp/$f"
    done
    git -C "$source_dir" show "$REF:src/render/palette.js" > "$tmp/palette.js"
    # the icons need none of the game's words: its translate module is stood in for
    cat > "$tmp/translate.mjs" <<'JS'
export const phrase = (s) => s;
export const sentence = (strings, ...values) => String.raw({ raw: strings }, ...values);
export const wordTable = (table) => table;
export const wordRows = (rows) => rows;
JS
    sed 's#"../../game/translate.js"#"./translate.mjs"#' "$tmp/moves.js" > "$tmp/moves.mjs"
    rm -rf "$dest"
    mkdir -p "$dest"
    node "$root/scripts/vendor-power-art.mjs" "$source_dir" "$tmp" "$dest" "$REF"
    check
    ;;
  check) check ;;
  *)
    echo "usage: scripts/vendor-power-art.sh sync|check" >&2
    exit 2
    ;;
esac
