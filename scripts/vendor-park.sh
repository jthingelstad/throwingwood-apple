#!/usr/bin/env bash
# The ballpark's colours (Baseball Kubb): the web's src/modes/baseball/paint.js (and the two
# ballpark.js writes itself) at one commit, read by Node and written as data. Nothing is typed by hand here or in Swift.
#
#   scripts/vendor-park.sh sync    from the web checkout beside this one (or $WEB_SOURCE)
#   scripts/vendor-park.sh check   the file is what sync wrote (CI; needs no web checkout)
#
# To change a colour change the web's, then move REF.
set -euo pipefail

REF=5264f2270856c4bf09523bd1c4f17d95061f66d5

root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThrowingWoodKit/Sources/KubbRenderer/Ballpark.json

check() {
  python3 - "$dest" "$REF" <<'PY'
import hashlib, json, sys
m = json.load(open(sys.argv[1]))
own = hashlib.sha256(json.dumps(m["park"], sort_keys=True).encode()).hexdigest()
if m["commit"] != sys.argv[2] or m["sha256"] != own:
    sys.exit("vendor-park: Ballpark.json is not what the web has at REF: run scripts/vendor-park.sh sync")
print(f"vendor-park: {len(m['park'])} colours match (web {m['commit'][:8]})")
PY
}

case "${1:-}" in
  sync)
    web=${WEB_SOURCE:-$root/../throwingwood-web}
    git -C "$web" cat-file -e "$REF^{commit}" 2>/dev/null || git -C "$web" fetch -q origin
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    git -C "$web" archive "$REF" package.json src | tar -x -C "$tmp"
    (cd "$tmp" && node --input-type=module -e '
      import { readFileSync } from "node:fs";
      const { PARK, PAPER, INK } = await import(process.cwd() + "/src/modes/baseball/paint.js");
      // two are written where they are used: the lamps, and the cells of the scoreboard
      const code = readFileSync("src/modes/baseball/ballpark.js", "utf8");
      const only = (name) => {
        const body = code.split(`\nfunction ${name}(`)[1].split("\n}\n")[0];
        const found = [...new Set(body.match(/#[0-9a-f]{6}/g))];
        if (found.length !== 1) throw new Error(`${name}: ${found}`);
        return found[0];
      };
      process.stdout.write(JSON.stringify({ ...PARK, paper: PAPER, ink: INK, bulb: only("lights"), cell: only("board") }));') > "$tmp/park.json"
    python3 - "$tmp/park.json" "$dest" "$REF" <<'PY'
import hashlib, json, sys
park = json.load(open(sys.argv[1]))
own = hashlib.sha256(json.dumps(park, sort_keys=True).encode()).hexdigest()
out = {"source": "src/modes/baseball/paint.js", "commit": sys.argv[3], "sha256": own, "park": park}
open(sys.argv[2], "w").write(json.dumps(out, indent=2) + "\n")
PY
    check
    ;;
  check) check ;;
  *) echo "usage: scripts/vendor-park.sh sync|check" >&2; exit 2 ;;
esac
