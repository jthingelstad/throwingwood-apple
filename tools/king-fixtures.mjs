// The king-in-the-way checkpoints (engine 1.13.0, kubb-engine docs/SESSION.md "The king
// out of the line"), made under the web's VM with this app's pinned Lua, the way the
// engine's own tests/lua/session/test_kingline.lua makes its positions: Team B (the
// computer, as in a match against it on this app) fells one of Team A's kubbs with a
// made-up result and misses with the rest, Team A (the person) throws it in to the place
// named (A's view frame), and the snapshot is taken at A's first baton.
//
//   node tools/king-fixtures.mjs <web checkout>
//
//   behind.json  one field kubb just past the king, which no line can reach clear of it:
//                need.setup.kingInLine and aim.kingInLine true from the start
//   aside.json   one field kubb straight behind the king, 5.5 m out: the stance offered
//                stands off the kubb's axis along the line, so the king is out of it
//   clear.json   one field kubb on the left, 1.2 m out: the aim offered is clear, and a
//                stance walked to the far right puts the king in the line
//   kid-behind.json  behind.json in a Kid match (against the Kid computer)
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { resolve, join } from "node:path";
import { pathToFileURL, fileURLToPath } from "node:url";
import { webFile } from "./web-file.mjs";
const root = fileURLToPath(new URL("../", import.meta.url));
const web = resolve(process.argv[2] ?? "../throwingwood-web");
const { Engine } = await import(
  pathToFileURL(webFile(join(web, "src/engine/index.js")))
);
const dir = join(root, "ThrowingWoodKit/Sources/KubbEngine/Engine");
const manifest = JSON.parse(readFileSync(join(dir, "engine.json")));
const sources = Object.fromEntries(Object.keys(manifest.files).map(p => [
  p.slice(0, -4), readFileSync(join(dir, p), "utf8"),
]));
const engine = await Engine.create({ sources });
const output = join(root, "ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/king");
mkdirSync(output, { recursive: true });
await engine.lua.doString(`
  function kingFixture(rx, ry, level)
    local session, cmatch = tw.web.session, tw.match
    local s = session.new(session.sceneOptions {
      mode = "match", seed = 3, raising = "auto", first = "B", cpu = "B", scene = "day",
      start = { year = 2026, month = 12, day = 2, hour = 10, min = 0 },
      teams = { A = { name = "Mighty Maple", players = { { name = "Mighty Maple" } } },
        B = { name = "Computer", players = { { name = "Computer", level = level ~= "kid" and level or nil } } } },
      computer = level == "kid" and "kid" or nil })
    local function throwIt(toppled, rest)
      local res = { toppled = toppled, kingToppled = false, touched = {}, bodies = {} }
      if rest then
        local h = math.sqrt(0.5)
        res.bodies[s.setup.kubb] = { x = rest[1], y = rest[2], z = 0.04, qw = h, qx = h, qy = 0, qz = 0 }
      end
      cmatch.resolve(s.m, res, false)
      s:advance()
    end
    throwIt({ "a1" })
    for _ = 1, 20 do
      if s.setup.kind == "toss" then break end
      throwIt({})
    end
    throwIt({}, { rx, ry })
    assert(s.setup.kind == "baton" and s.setup.side == "A", "Team A's batons")
    return s:snapshot()
  end
`);
const make = engine.lua.global.get("kingFixture");
for (const [name, x, y, level] of [["behind", 0.02, 4.25, "club"], ["aside", 0, 5.5, "club"], ["clear", -1.2, 5.5, "club"],
  ["kid-behind", 0.02, 4.25, "kid"]]) {
  const snap = make(x, y, level);
  // the snapshot restores, and says what it should
  engine.restore(snap);
  const need = engine.call("need"), aim = engine.call("aim").aim;
  console.log(name, "kid", need.kid, "setup.kingInLine", need.setup?.kingInLine, "aim.kingInLine", aim.kingInLine,
    "stance", aim.thrower.x.toFixed(3), aim.thrower.set, "circle", aim.marker.x.toFixed(3), aim.marker.y.toFixed(3));
  writeFileSync(join(output, name + ".json"), snap);
}
engine.lua.global.close();
