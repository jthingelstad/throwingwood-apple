// The matches behind the App Store pictures (tools/store-pictures.sh, docs/store/PICTURES.md):
// each one played ahead here, by the engine this app carries, to the moment a picture wants,
// then saved as the app saves a match. Invented names, fixed seeds, no recorded games.
//
//   node tools/store-scenes.mjs <web checkout> <folder> [name ...]
//
// The web checkout gives only the Lua host (src/engine/index.js). <folder>/<name>.json is a
// match the app picks up where it stands; `auto` ones have the computer make the next throw,
// so what it does is the same on every run.
import { mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { webFile } from "./web-file.mjs";

const [web, out, ...only] = process.argv.slice(2);
if (!web || !out) throw Error("usage: store-scenes.mjs <web checkout> <folder> [name ...]");
const { Engine } = await import(pathToFileURL(webFile(join(resolve(web), "src/engine/index.js"))));
const engines = fileURLToPath(new URL("../ThrowingWoodKit/Sources/KubbEngine/Engines/", import.meta.url));
const newest = readdirSync(engines).filter((n) => /^\d+\.\d+$/.test(n))
  .sort((a, b) => a.localeCompare(b, "en", { numeric: true })).at(-1);
const dir = join(engines, newest);
const files = Object.keys(JSON.parse(readFileSync(join(dir, "engine.json"))).files);
const sources = Object.fromEntries(files.map((p) => [p.slice(0, -4), readFileSync(join(dir, p), "utf8")]));
const engine = await Engine.create({ sources, client: "store pictures" });

const PLAYER = "Brave Birch";
const start = { year: 2026, month: 12, day: 23, hour: 9, min: 41 };

function setup({ variant, scene, game, seed }) {
  const level = "beginner";
  const bot = engine.call("names.botName", { level, n: 1 }).name;
  const options = {
    mode: "match", seed, first: "A", cpu: ["A", "B"], computer: level, start,
    teams: {
      A: { name: PLAYER, players: [{ name: PLAYER, level: "pro" }] },
      B: { name: bot, players: [{ name: bot, level }] },
    },
  };
  if (variant) options.variant = variant;
  if (scene) options.scene = scene;
  if (game) {
    options.game = game;
    options.variantOptions = { game };
    if (game === "many")
      options.variantOptions.players = [{ name: PLAYER, cpu: true, level: "pro" }].concat(
        Array.from({ length: 7 }, (_, i) => ({ name: engine.call("names.botName", { level, n: i + 1 }).name, cpu: true, level })));
  }
  return options;
}

// Each throw of a whole match: the save before it, whose it is and what it did.
function* throws(options) {
  engine.newMatch(options);
  let before = engine.snapshot();
  let need = engine.need();
  for (let i = 0; i < 40000 && need.kind !== "over"; i++) {
    const { action } = engine.frame({ dt: 0.1 });
    if (!action) continue;
    const after = engine.need();
    yield { before, need, action, events: after.variant?.events ?? [], last: after.last, variant: need.variant };
    before = engine.snapshot();
    need = after;
  }
}

// A race has no turns: everybody throws as its clock runs.
function* moments(options) {
  engine.newMatch(options);
  for (let now = -3000; now < 300000; now += 500) {
    engine.cpuPlay({ now });
    const need = engine.need();
    if (need.kind === "over") return;
    yield { before: engine.snapshot(), now, variant: need.variant };
  }
}

const has = (t, kind, more = () => true) => t.events.some((e) => e.kind === kind && more(e));
const mine = (t) => t.need.side === "A" && baton(t);
const baton = (t) => t.action.type === "throw" && t.action.how === "baton";
const down = (t) => Number(/^(\d+) DOWN/.exec(t.last?.short ?? "")?.[1] ?? 0);
const SCENES = {
  // the player to throw
  park: { of: { scene: "day" }, at: (t) => t.need.turn >= 2 && mine(t) },
  baseball: { of: { variant: "baseball" }, at: (t) => t.variant.inning >= 3 && mine(t) },
  power: { of: { variant: "power", scene: "forge" }, at: (t) => mine(t) && t.variant.moves.filter((m) => m.ok).length >= 4 },
  race: { of: { variant: "speed", scene: "speedway", game: "kingrace" }, race: true, at: (t) => t.variant.lanes.A.left === 2 },
  many: { of: { variant: "speed", scene: "speedway", game: "many" }, race: true, at: (t) => t.now > 45000 && t.variant.lanes.A.standing >= 2 },
  // the computer's throw, the same every time
  "race-run": { of: { variant: "speed", scene: "speedway", game: "kingrace" }, race: true, auto: true, at: (t) => t.variant.lanes.A.left === 2 },
  "many-run": { of: { variant: "speed", scene: "speedway", game: "many" }, race: true, auto: true, at: (t) => t.now > 45000 },
  "baseball-run": { of: { variant: "baseball" }, auto: true, at: (t) => t.variant.inning > 1 && has(t, "run", (e) => e.side === "A") },
  "power-bomb": { of: { variant: "power", scene: "forge" }, auto: true, at: (t) => baton(t) && t.variant.armed === "bomb" && has(t, "earn", (e) => e.why === "field") },
};
for (const scene of ["day", "beach", "night", "tournament", "court", "snow", "bw", "neon", "mars"])
  SCENES["double-" + scene] = { of: { scene }, auto: true, at: (t) => mine(t) && down(t) >= 2 };

// The computer played side A up to here; the picture has a person throw.
function handOver(save) {
  save.opts.cpu = ["B"];
  const me = save.opts.variantOptions?.players?.[0];
  if (me) delete me.cpu;
  const lane = save.lanes?.A;
  if (!lane) return;
  lane.opts.cpu = [];
  delete lane.opts.teams.A.players[0].cpu;
  delete lane.save.lineup.A[0].cpu;
}

mkdirSync(out, { recursive: true });
for (const [name, want] of Object.entries(SCENES)) {
  if (only.length && !only.includes(name)) continue;
  let found = null;
  for (let seed = 7; seed < 19 && !found; seed++)
    for (const t of (want.race ? moments : throws)(setup({ ...want.of, seed })))
      if (want.at(t)) { found = { t, seed }; break; }
  if (!found) throw Error(`${name}: no such moment in twelve matches`);
  const save = JSON.parse(found.t.before);
  if (!want.auto) handOver(save);
  const text = JSON.stringify(save);
  engine.restore(text); // refuses a match the app could not open
  if (!want.auto && engine.need().cpu) throw Error(`${name}: the computer still holds the throw`);
  writeFileSync(join(out, name + ".json"), text);
  console.log(`${name}: seed ${found.seed}${found.t.action ? `, ${JSON.stringify(found.t.last)}` : `, ${found.t.now / 1000} s in`}`);
}
process.exit(0);
