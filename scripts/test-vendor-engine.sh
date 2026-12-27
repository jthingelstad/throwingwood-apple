#!/bin/bash
# Exercise sync in disposable source and client checkouts.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export KUBB_ENGINE_SOURCE=$temp/upstream
client=$temp/client
engine=ThrowingWoodKit/Sources/KubbEngine/Engine
golden=ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden
physics=ThrowingWoodKit/Sources/CKubbPhysics/native
tag=v$(jq -r .version "$root/$engine/engine.json")

mkdir -p "$client/scripts" "$client/ThrowingWoodKit" "$KUBB_ENGINE_SOURCE/tests/golden" "$KUBB_ENGINE_SOURCE/native" \
  "$client/$(dirname "$physics")"
cp "$root/scripts/vendor-engine.sh" "$client/scripts/"
cp "$root/ThrowingWoodKit/Package.swift" "$client/ThrowingWoodKit/"
# The client starts on the newest alone, whatever the checkout carries: the older tag
# below is made here, so the real OLDER (a tag this disposable source lacks) and its
# resource line are taken out of the copies.
sed -i.bak -E 's/^OLDER=\(.*\)$/OLDER=()/; s/^DEVELOPMENT=.*/DEVELOPMENT=/' "$client/scripts/vendor-engine.sh"
sed -i.bak 's/, .copy("Engines")//' "$client/ThrowingWoodKit/Package.swift"
rm "$client/scripts/vendor-engine.sh.bak" "$client/ThrowingWoodKit/Package.swift.bak"
grep -q '^OLDER=()$' "$client/scripts/vendor-engine.sh"
! grep -q '.copy("Engines")' "$client/ThrowingWoodKit/Package.swift"
newest_alone() { grep -q 'supportedOlder: \[String\] = \[\]' "$1"; }
cp -R "$root/$engine/." "$KUBB_ENGINE_SOURCE/"
cp "$root/$golden/"{drive.lua,hashes.json} "$KUBB_ENGINE_SOURCE/tests/golden/"
cp "$root/$physics/"* "$KUBB_ENGINE_SOURCE/native/"
cd "$KUBB_ENGINE_SOURCE"
git init -q
snapshot() {
  git add -A
  git -c user.name=Test -c user.email=test@example.invalid -c commit.gpgsign=false commit -qm snapshot
  git -c tag.gpgSign=false tag -f "$tag" >/dev/null
}
snapshot
sync="$client/scripts/vendor-engine.sh"
"$sync" sync
"$sync" check
diff -qr "$root/$engine" "$client/$engine"
diff -qr "$root/$golden" "$client/$golden"
diff -qr "$root/$physics" "$client/$physics"

# Keep recognizable prior data, including the generated list, to catch partial replacement.
echo previous > "$client/$engine/LICENSE"
echo previous > "$client/$golden/drive.lua"
supported=$(dirname "$client/$engine")/Supported.swift
echo previous > "$supported"
cp -R "$client/ThrowingWoodKit" "$temp/before"
expect_failure() {
  if "$sync" sync; then echo "invalid sync unexpectedly succeeded" >&2; exit 1; fi
  diff -qr "$temp/before" "$client/ThrowingWoodKit"
}
rm tests/golden/hashes.json
snapshot
expect_failure
git restore --source=HEAD^ tests/golden/hashes.json
echo modified >> version.lua
snapshot
expect_failure

# Fail the second installation rename after the first has succeeded.
git restore --source=HEAD^ version.lua
snapshot
mkdir "$temp/bin"
cat > "$temp/bin/mv" <<'STUB'
#!/bin/bash
case $1 in */.vendor-engine.sync/fix/golden) exit 1 ;; esac
exec /bin/mv "$@"
STUB
chmod +x "$temp/bin/mv"
PATH="$temp/bin:$PATH" expect_failure
"$sync" sync
"$sync" check
diff -qr "$root/$engine" "$client/$engine"
diff -qr "$root/$golden" "$client/$golden"
diff -qr "$root/$physics" "$client/$physics"
newest_alone "$supported"

# The previous release's engine beside the newest (docs/ENGINES.md): an older tag made
# here, the same Lua with only its version changed, one minor below.
expect_check_failure() {
  if "$sync" check >/dev/null 2>&1; then echo "check unexpectedly passed: $1" >&2; exit 1; fi
}
version=${tag#v}
major=${version%%.*}
rest=${version#*.}
minor=${rest%%.*}
old_mm=$major.$((minor - 1))
old=v$old_mm.9
sed -i '' -E "s/^local VERSION <const> = \"[^\"]+\"/local VERSION <const> = \"$old_mm.9\"/" version.lua
grep -q "\"$old_mm.9\"" version.lua
jq --arg v "$old_mm.9" --arg h "$(shasum -a 256 version.lua | cut -d' ' -f1)" \
  '.version = $v | .files["version.lua"] = $h' engine.json > engine.json.new
mv engine.json.new engine.json
git add -A
git -c user.name=Test -c user.email=test@example.invalid -c commit.gpgsign=false commit -qm older
git -c tag.gpgSign=false tag "$old"
set_older() { sed -i '' -E "s/^OLDER=\(.*\)$/OLDER=($*)/" "$sync"; grep -q "^OLDER=($*)$" "$sync"; }
package=$client/ThrowingWoodKit/Package.swift
older_engine=$(dirname "$client/$engine")/Engines/$old_mm
older_golden=$(dirname "$client/$golden")/engines/$old_mm/golden

# OLDER without the Engines resource in Package.swift is refused, changing nothing.
set_older "$old"
cp -R "$client/ThrowingWoodKit/." "$temp/before/"
expect_failure
sed -i '' 's/resources: \[.copy("Engine")\]/resources: [.copy("Engine"), .copy("Engines")]/' "$package"
grep -q '.copy("Engines")' "$package"
"$sync" sync
"$sync" check
grep -q "\"$old_mm.9\"" "$older_engine/version.lua"
[[ $(jq -r .tag "$older_golden/pin.json") == "$old" ]]
grep -q "\[\"$old_mm\"\]" "$supported"
diff -qr "$root/$engine" "$client/$engine"

# A vendored older file edited, an older folder OLDER does not name, a stale list.
echo edited >> "$older_engine/core/tw.lua"
expect_check_failure "an edited older engine"
git -C "$KUBB_ENGINE_SOURCE" show "$old:core/tw.lua" > "$older_engine/core/tw.lua"
"$sync" check
mkdir -p "$(dirname "$older_engine")/0.1"
expect_check_failure "an older engine OLDER does not name"
rmdir "$(dirname "$older_engine")/0.1"
cp "$supported" "$temp/supported"
echo "// stale" >> "$supported"
expect_check_failure "a stale Supported.swift"
cp "$temp/supported" "$supported"
"$sync" check

# OLDER is the previous release's engine alone.
set_older "$old $old"
expect_check_failure "two older engines"
set_older "$tag"
expect_check_failure "OLDER on TAG's minor"
set_older "$old"

# A built bundle carries the two engines as vendored and nothing else.
bundle=$temp/app/Game.app/ThrowingWoodKit_KubbEngine.bundle
mkdir -p "$bundle/Engines"
cp -R "$client/$engine" "$bundle/Engine"
cp -R "$older_engine" "$bundle/Engines/$old_mm"
"$sync" check-artifact "$temp/app"
mkdir "$bundle/Engines/0.1"
if "$sync" check-artifact "$temp/app" 2>/dev/null; then echo "an unpinned engine in a bundle passed" >&2; exit 1; fi
rmdir "$bundle/Engines/0.1"
echo edited >> "$bundle/Engines/$old_mm/version.lua"
if "$sync" check-artifact "$temp/app" >/dev/null 2>&1; then echo "an edited older engine in a bundle passed" >&2; exit 1; fi

# Back to the newest alone: the older engine and its corpus go.
set_older ""
sed -i '' 's/, .copy("Engines")//' "$package"
"$sync" sync
"$sync" check
[[ ! -e $older_engine && ! -e $(dirname "$older_golden") ]]
newest_alone "$supported"
