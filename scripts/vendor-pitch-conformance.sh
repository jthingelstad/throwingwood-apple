#!/usr/bin/env bash
# The pitch protocol's conformance fixtures: the web's backend/pitch-server/conformance/,
# wire exchanges recorded from the real pitch server, copied byte for byte at one commit
# of the web's main (its conformance/README.md says how they are made and read).
# ConformanceTests in KubbPitchTests replays every scenario through PitchClient.
#
#   scripts/vendor-pitch-conformance.sh sync    copy the folder at REF from the web checkout
#                                               beside this one (or $WEB_SOURCE), read from
#                                               the commit's tree, never the working tree
#   scripts/vendor-pitch-conformance.sh check   pin.json names REF, every file it names is
#                                               there with its sha256, and nothing else is
#                                               (CI; needs no web checkout)
#
# Never edit the files here: a protocol change updates them in the web first, then move REF.
set -euo pipefail

# the web commit whose backend/pitch-server/conformance/ is vendored
REF=6f37e41f819bf2e75ce4ec6f1528963b05c61c25

root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThrowingWoodKit/Tests/KubbPitchTests/Fixtures/conformance

check() {
  python3 - "$dest" "$REF" <<'PY'
import hashlib, json, os, sys
dest, ref = sys.argv[1], sys.argv[2]
bad = []
try:
    pin = json.load(open(os.path.join(dest, "pin.json")))
except (OSError, ValueError) as e:
    print(f"vendor-pitch-conformance: no readable pin.json ({e}); run sync")
    sys.exit(1)
if pin.get("ref") != ref:
    bad.append(f"pin.json is for {pin.get('ref')}, the script's REF is {ref}; run sync")
files = pin.get("files") or {}
if not any(name.endswith(".json") for name in files):
    bad.append("pin.json names no scenario")
for name, want in files.items():
    p = os.path.join(dest, name)
    if not os.path.isfile(p):
        bad.append(f"missing {name}")
    elif hashlib.sha256(open(p, "rb").read()).hexdigest() != want:
        bad.append(f"changed {name}")
for entry in os.listdir(dest):
    if entry != "pin.json" and entry not in files:
        bad.append(f"not in pin.json: {entry}")
if bad:
    print("vendor-pitch-conformance: the fixtures are not the web's", *bad[:20], sep="\n  ")
    sys.exit(1)
print(f"vendor-pitch-conformance: {sum(n.endswith('.json') for n in files)} scenarios match the web at {ref[:8]}")
PY
}

case "${1:-}" in
  sync)
    source_dir=${WEB_SOURCE:-$root/../throwingwood-web}
    git -C "$source_dir" cat-file -e "$REF^{commit}" 2>/dev/null || {
      echo "vendor-pitch-conformance: $REF is not in $source_dir; fetch the web's main there first" >&2
      exit 1
    }
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    git -C "$source_dir" archive "$REF" backend/pitch-server/conformance | tar -x -C "$tmp"
    rm -rf "$dest"
    mkdir -p "$dest"
    cp "$tmp"/backend/pitch-server/conformance/* "$dest/"
    python3 - "$dest" "$REF" <<'PY'
import hashlib, json, os, sys
dest, ref = sys.argv[1], sys.argv[2]
files = {n: hashlib.sha256(open(os.path.join(dest, n), "rb").read()).hexdigest() for n in sorted(os.listdir(dest))}
with open(os.path.join(dest, "pin.json"), "w") as f:
    json.dump({"ref": ref, "source": "jthingelstad/throwingwood-web backend/pitch-server/conformance", "files": files}, f, indent=2)
    f.write("\n")
PY
    check
    ;;
  check) check ;;
  *)
    echo "usage: scripts/vendor-pitch-conformance.sh sync|check" >&2
    exit 2
    ;;
esac
