#!/usr/bin/env bash
# The colours of the modes' places that the engine does not have (Baseball's ballpark): the
# web's own, read from its source at one commit and written as data, a section per place.
# None is typed by hand here or in Swift. scripts/vendor-places.mjs says where each is read.
#
#   scripts/vendor-places.sh sync    from the web checkout beside this one (or $WEB_SOURCE)
#   scripts/vendor-places.sh check   the file is what sync wrote (CI; needs no web checkout)
#
# To change a colour change the web's, then move REF.
set -euo pipefail

REF=5f3a432e58e5823c96f1dcb3137e35b7b571b920

root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThrowingWoodKit/Sources/KubbRenderer/Places.json

check() {
  python3 - "$dest" "$REF" <<'PY'
import hashlib, json, sys
m = json.load(open(sys.argv[1]))
own = hashlib.sha256(json.dumps(m["places"], sort_keys=True).encode()).hexdigest()
if m["commit"] != sys.argv[2] or m["sha256"] != own:
    sys.exit("vendor-places: Places.json is not what sync wrote at REF: run scripts/vendor-places.sh sync")
print(f"vendor-places: {', '.join(m['places'])} match (web {m['commit'][:8]})")
PY
}

case "${1:-}" in
  sync)
    web=${WEB_SOURCE:-$root/../throwingwood-web}
    git -C "$web" cat-file -e "$REF^{commit}" 2>/dev/null || {
      echo "vendor-places: $REF is not in $web; fetch the web there first" >&2
      exit 1
    }
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    git -C "$web" archive "$REF" package.json src | tar -x -C "$tmp"
    (cd "$tmp" && node "$root/scripts/vendor-places.mjs") > "$tmp/places.json"
    python3 - "$tmp/places.json" "$dest" "$REF" <<'PY'
import hashlib, json, sys
places = json.load(open(sys.argv[1]))
own = hashlib.sha256(json.dumps(places, sort_keys=True).encode()).hexdigest()
with open(sys.argv[2], "w") as out:
    json.dump({"commit": sys.argv[3], "sha256": own, "places": places}, out, indent=2)
    out.write("\n")
PY
    check
    ;;
  check) check ;;
  *) echo "usage: scripts/vendor-places.sh sync|check" >&2; exit 2 ;;
esac
