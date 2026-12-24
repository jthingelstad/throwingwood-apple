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
# The game modes' pictures on Home (the web's modes.jsx and src/modes/*) come at HOME_REF, into
# Art/home, with home.json: their order, base colours and the scenery's numbers as the web's
# source has them. SVGs, which `VectorArt` draws at the size a screen asks for. The pictures
# beside Baseball's rules are drawn as PNGs by the web's resvg, so a sync needs the web
# checkout's packages installed.
#
# Never edit the files here: the web renders them (tools/render-art.mjs), then move REF.
set -euo pipefail

# the web commit whose public/art/ is vendored
REF=5264f2270856c4bf09523bd1c4f17d95061f66d5
# the web commit whose public/art/emotes/chips/ is vendored
CHIPS=06cc3bed34366831a5fb0889556ee4bc73d0533a
# the web commit whose Home pictures are vendored
HOME_REF=5264f2270856c4bf09523bd1c4f17d95061f66d5

root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThrowingWoodKit/Sources/KubbRenderer/Art

check() {
  python3 - "$dest" <<'PY'
import hashlib, json, os, sys
dest = sys.argv[1]
m = json.load(open(os.path.join(dest, "manifest.json")))
named = {"manifest.json", "chips/index.json", "home/home.json"}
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
look = json.load(open(os.path.join(dest, "home", "home.json")))
home = look["modes"]
for s in [mode[k] for mode in home for k in ("art", "scenery")] + look["rules"]:
    rel = "home/" + s["file"]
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
print(f"vendor-art: {len(m['avatars'])} avatars, {len(m.get('bots', []))} bot avatars, {len(m['badges'])} badge icons, {len(chips)} chip pictures, {len(home)} modes on Home, {len(named) - 3} files match the manifest (engine {m['engine']})")
PY
}

home() {
  python3 - "$1" "$dest/home" "$HOME_REF" <<'PY'
import hashlib, json, os, re, shutil, sys
web, dest, commit = sys.argv[1:]
def read(path): return open(os.path.join(web, path)).read()
def one(pattern, text):
    found = re.findall(pattern, text)
    assert len(found) == 1, (pattern, found)
    return found[0]
os.makedirs(dest)
def copy(path, name):
    shutil.copyfile(os.path.join(web, path), os.path.join(dest, name))
    return {"file": name, "sha256": hashlib.sha256(open(os.path.join(dest, name), "rb").read()).hexdigest()}
base = r'base: "(#[0-9a-f]{6})"'
modes = [{"id": "kubb", "base": one(base, read("src/ui/look/modes.jsx")),
          "art": copy("src/ui/look/kubb-mode.svg", "kubb.svg"),
          "scenery": copy("src/ui/look/kubb-home-background.svg", "kubb-scenery.svg")}]
# Kubb first, then the web's own order
for id in re.findall(r'^  (\w+): \(\) => import\("\./\w+/index\.js"\)', read("src/modes/index.js"), re.M):
    modes.append({"id": id, "base": one(base, read(f"src/modes/{id}/index.js")),
                  "art": copy(f"src/modes/{id}/art.svg", f"{id}.svg"),
                  "scenery": copy(f"src/modes/{id}/home-background.svg", f"{id}-scenery.svg")})
css = read("src/styles/game/modes.css")
def number(name, unit): return float(one(rf"  --{name}: ([0-9.]+){unit};", css))
look = {"dim": number("dim", "%") / 100, "saturation": number("saturation", "%") / 100,
        "fade": number("fade-time", "s"), "tall": number("tall", "%") / 100, "fadeFrom": number("fade-from", "%") / 100,
        "over": one(r'\.lk-scenery-layer::after \{\s*content: "";\s*background: (#[0-9a-f]{6});', css)}
with open(os.path.join(dest, "home.json"), "w") as f:
    json.dump({"commit": commit, "look": look, "modes": modes}, f, indent=2)
    f.write("\n")
PY
}

case "${1:-}" in
  sync)
    source_dir=${WEB_SOURCE:-$root/../throwingwood-web}
    for commit in "$REF" "$CHIPS" "$HOME_REF"; do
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
    mkdir "$tmp/home"
    git -C "$source_dir" archive "$HOME_REF" src/ui/look src/modes src/styles/game | tar -x -C "$tmp/home"
    home "$tmp/home"
    node "$root/scripts/vendor-rules-art.mjs" "$source_dir" "$tmp/home/src/modes/baseball/how.js" "$dest/home"
    check
    ;;
  check) check ;;
  *)
    echo "usage: scripts/vendor-art.sh sync|check" >&2
    exit 2
    ;;
esac
