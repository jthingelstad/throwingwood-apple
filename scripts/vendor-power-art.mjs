// scripts/vendor-power-art.sh sync runs this: node vendor-power-art.mjs <web> <tmp> <dest> <ref>.
// <tmp> holds the web's moves.js (as moves.mjs), style.css, fx.js and hud.js at <ref>.
import { createHash } from "node:crypto";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { pathToFileURL } from "node:url";

const [web, tmp, dest, ref] = process.argv.slice(2);
const require = createRequire(path.join(web, "package.json"));
const { initWasm, Resvg } = require("@resvg/resvg-wasm");
await initWasm(fs.readFileSync(require.resolve("@resvg/resvg-wasm/index_bg.wasm")));

const fail = (what) => {
  console.error(`vendor-power-art: ${what}: the web's file has changed, read it and this script again`);
  process.exit(1);
};

// ---------- the icons ----------
const moves = await import(pathToFileURL(path.join(tmp, "moves.mjs")));
const SIZE = 192; // px: a 48 pt icon at 4x
const icons = {};
const draw = (name, svg) => {
  const whole = svg.replace("<svg ", '<svg xmlns="http://www.w3.org/2000/svg" ');
  const png = new Resvg(whole, { fitTo: { mode: "width", value: SIZE } }).render().asPng();
  fs.writeFileSync(path.join(dest, `${name}.png`), png);
  icons[name] = { path: `${name}.png`, sha256: createHash("sha256").update(png).digest("hex") };
};
for (const id of Object.keys(moves.MOVES)) draw(id, moves.MOVES[id].icon);
// a move the page does not know, and the mark beside an amount: white, to be tinted
draw("bolt", moves.boltSvg());
draw("bolt-plain", moves.boltSvg("#ffffff"));

// ---------- the colours ----------
const css = fs.readFileSync(path.join(tmp, "style.css"), "utf8");
const fx = fs.readFileSync(path.join(tmp, "fx.js"), "utf8");
const hud = fs.readFileSync(path.join(tmp, "hud.js"), "utf8");
const rules = [...css.matchAll(/([^{}]+)\{([^{}]*)\}/g)].map((m) => [
  m[1].replace(/\/\*[\s\S]*?\*\//g, "").replace(/\s+/g, " ").trim(),
  m[2],
]);
const prop = (selector, name) => {
  const rule = rules.find(([s]) => s === selector) ?? fail(`no rule ${selector}`);
  const m = rule[1].match(new RegExp(`(?:^|[;\\s])${name}\\s*:\\s*([^;]+);`)) ?? fail(`no ${name} in ${selector}`);
  return m[1].replace(/\s+/g, " ").trim();
};
// "#16130f", "rgb(58 40 50 / 0.96)" or "rgba(22, 19, 15, 0.84)" as [r, g, b, a]
const color = (text) => {
  const hex = text.match(/^#([0-9a-f]{6})$/i);
  if (hex) return [0, 2, 4].map((i) => parseInt(hex[1].slice(i, i + 2), 16)).concat(1);
  const n = text.match(/^rgba?\(([^)]+)\)$/)?.[1].split(/[\s,/]+/).filter(Boolean).map(Number);
  if (!n || n.length < 3 || n.some(Number.isNaN)) fail(`not a colour: ${text}`);
  return [n[0], n[1], n[2], n[3] ?? 1];
};
const all = (text) => [...text.matchAll(/#[0-9a-f]{6}\b|rgba?\([^)]+\)/gi)].map((m) => color(m[0]));
const js = (source, pattern, what) => source.match(pattern) ?? fail(what);
const held = ".pw-row:not([disabled]):is(:hover, :focus-visible, .held)";
const pick = js(fx, /T\.at\.ok\s*\?\s*"([^"]+)"\s*:\s*"([^"]+)"/, "the pick's colours");
const colors = {
  ink: color(prop(".pw", "color")),
  paper: color(prop(".pw-word", "color")),
  me: color(prop(".pw", "--pw-me")),
  them: color(prop(".pw", "--pw-them")),
  row: color(prop(".pw-row", "background")),
  rowWords: color(prop(".pw-row", "color")),
  rowSmall: color(prop(".pw-row small", "color")),
  rowOff: color(prop(".pw-row[disabled]", "background")),
  rowHeld: color(prop(held, "background")),
  rowHeldWords: color(prop(held, "color")),
  price: color(prop(".pw-price b", "color")),
  priceOff: color(prop(".pw-row[disabled] .pw-price b", "color")),
  spend: color(prop(".pw-spend", "background")),
  spendOpen: color(prop(".pw-dock.open .pw-spend", "background")),
  tip: color(prop(".pw-tip", "background")),
  tipWords: color(prop(".pw-tip", "color")),
  cancel: color(prop(".pw-cancel", "background")),
  area: color(js(fx, /polyPath\(ctx, half\);\s*ctx\.clip\(\);\s*ctx\.fillStyle = "([^"]+)"/, "the lit ground")[1]),
  pickOk: color(pick[1]),
  pickBad: color(pick[2]),
  gold: color(js(fx, /const GOLD = "([^"]+)"/, "GOLD")[1]),
  shield: color(js(fx, /const SHIELD = "([^"]+)"/, "SHIELD")[1]),
  rock: color(js(fx, /const ROCK = "([^"]+)"/, "ROCK")[1]),
  smoke: color(js(fx, /const SMOKE = "([^"]+)"/, "SMOKE")[1]),
  // a bomb's scorch on the floor, and the stones it throws out
  scorch: color(js(fx, /LIFE\.scorch;[\s\S]*?ctx\.fillStyle = "([^"]+)";\s*ctx\.beginPath\(\);\s*groundCircle/, "the scorch")[1]),
  stone: color(js(fx, /\/\/ stones thrown out[\s\S]*?ctx\.fillStyle = "([^"]+)"/, "the stones")[1]),
  // where a boulder will come down, and a shield's glass
  ghost: color(js(fx, /if \(color === INK\) \{\s*ctx\.fillStyle = "([^"]+)"/, "the boulder's place")[1]),
  shieldGlass: color(js(fx, /path\(1\);\s*ctx\.fillStyle = "([^"]+)"/, "the shield's glass")[1]),
};
const shade = all(prop(".pw-shade", "background"));
if (shade.length !== 3) fail("the shade's three stops");
const fire = all(js(fx, /const FIRE = \[([^\]]+)\]/, "FIRE")[1]);

// ---------- the numbers of the meter's moments ----------
const tune = {};
const block = js(hud, /export const tune = \{([\s\S]*?)\n\};/, "tune")[1];
for (const m of block.matchAll(/^\s*(\w+): ([\d.]+),/gm)) tune[m[1]] = Number(m[2]);
for (const k of ["stagger", "rise", "fly", "ease", "got", "call", "look", "pick"]) if (!(k in tune)) fail(`tune.${k}`);

// an amount's type by how much it is
const sizes = {};
for (const m of js(block, /size: \{([^}]+)\}/, "tune.size")[1].matchAll(/(\d+): ([\d.]+)/g)) sizes[m[1]] = Number(m[2]);
if (!Object.keys(sizes).length) fail("tune.size");

// how long each moment on the pitch lasts
const life = {};
for (const m of js(fx, /export const LIFE = \{([\s\S]*?)\n\};/, "LIFE")[1].matchAll(/^\s*(\w+): ([\d.]+),/gm)) life[m[1]] = Number(m[2]);
for (const k of ["blast", "broke", "stood", "landed", "fall", "scorch"]) if (!(k in life)) fail(`LIFE.${k}`);

// ---------- the Forge ----------
// forge.js's PAINT and tune as they are written, the ink of the place, the furnace's empty
// window, and the two sides' colours (render/palette.js TEAM) on its crown and banners.
// Every colour is a list, in the web's order.
const forgeJs = fs.readFileSync(path.join(tmp, "forge.js"), "utf8");
const palette = fs.readFileSync(path.join(tmp, "palette.js"), "utf8");
const literal = (source, name) =>
  new Function(`return (${js(source, new RegExp(`export const ${name} = (\\{[\\s\\S]*?\\n\\});`), name)[1]})`)();
const P = literal(forgeJs, "PAINT");
const list = (v, what) => {
  const all = [].concat(v ?? fail(what));
  if (!all.length || all.some((c) => typeof c !== "string")) fail(what);
  return all.map(color);
};
const teams = js(palette, /export const TEAM = \{([\s\S]*?)\n\};/, "TEAM")[1];
const team = (s) => {
  const m = teams.match(new RegExp(`${s}: \\{ fill: "([^"]+)", deep: "([^"]+)"`)) ?? fail(`TEAM.${s}`);
  return [color(m[1]), color(m[2])];
};
function forged() {
  const block = (name) => js(forgeJs, new RegExp(`const ${name} = (\\{[\\s\\S]*?\\n\\});`), name)[1];
  const IRON = new Function(`return (${block("IRON")})`)();
  const known = Object.keys(IRON).sort().join();
  if (known !== "bands,detailPaint,kingMark,kingWood,name,wood") fail(`IRON has ${known}`);
  const line = js(forgeJs, /const LINE = "([^"]+)"/, "LINE")[1];
  const lit = (name) => new Function("LINE", `return (${js(forgeJs, new RegExp(`const ${name} = (\\{[^}]*\\});`), name)[1]})`)(line);
  const EDGE = lit("EDGE"), POST = lit("POST");
  const [, bandB, deepB] = js(forgeJs, /B: \{ \.\.\.EDGE, band: "([^"]+)", bandDeep: "([^"]+)" \}/, "SIDE.B");
  js(forgeJs, /A: \{ \.\.\.EDGE, band: TEAM\.A\.fill, bandDeep: TEAM\.A\.deep \}/, "SIDE.A");
  const paint = block("FORGE_PAINT");
  const stake = new Function(`return (${js(paint, /stake: (\{[^}]*\})/, "FORGE_PAINT.stake")[1]})`)();
  const tones = (t) => Object.fromEntries(Object.entries(t).map(([k, v]) => [k, color(v)]));
  return {
    wood: tones(IRON.wood),
    king: tones(IRON.kingWood),
    stake: tones(stake),
    colors: {
      kingMark: color(IRON.kingMark),
      ink: color(js(paint, /\n  ink: "([^"]+)"/, "FORGE_PAINT.ink")[1]),
      edge: color(EDGE.ink),
      bevel: color(EDGE.bevel),
      post: color(POST.ink),
      postBevel: color(POST.bevel),
      shadow: color(js(forgeJs, /shadowFill: "([^"]+)"/, "shadowFill")[1]),
      bandA: team("A")[0],
      bandDeepA: team("A")[1],
      bandB: color(bandB),
      bandDeepB: color(deepB),
    },
    bands: IRON.bands.map((b) => ({ from: b.from, to: b.to, color: color(b.paint) })),
  };
}
const forge = {
  colors: {
    pitch: list(P.ground?.pitch, "ground.pitch"),
    rough: list(P.ground?.rough, "ground.rough"),
    speck: list(P.ground?.speck, "ground.speck"),
    haze: list(P.ground?.haze, "ground.haze"),
    back: list(P.ground?.sky, "ground.sky"),
    line: list(P.ground?.line, "ground.line"),
    sky: list([P.sky?.top, P.sky?.low], "sky"),
    cloud: list(P.cloud, "cloud"),
    lava: list(P.lava, "lava"),
    basalt: list(P.basalt, "basalt"),
    glow: list(P.glow, "glow"),
    crater: list(P.crater, "crater"),
    iron: list(P.iron, "iron"),
    ember: list(P.ember, "ember"),
    fireA: list(P.fire?.A, "fire.A"),
    fireB: list(P.fire?.B, "fire.B"),
    ink: list(js(forgeJs, /const LINE = "([^"]+)"/, "LINE")[1], "LINE"),
    window: list(js(forgeJs, /inked\(ctx, arch, "([^"]+)", null, 0\)/, "the furnace's window")[1], "window"),
    teamA: team("A"),
    teamB: team("B"),
  },
  tune: literal(forgeJs, "tune"),
  // the forged iron: IRON (the kubbs, the king, the seam where the fire shows) and FORGE_PAINT
  // (the stakes, the outlines), with each side's own band
  iron: forged(),
};
for (const k of ["floor", "rim", "wall", "points", "embers", "furnace"])
  if (typeof forge.tune[k] !== "number") fail(`forge tune.${k}`);
for (const [k, n] of [["sky", 2], ["cloud", 2], ["lava", 3], ["basalt", 3], ["glow", 2], ["crater", 2], ["iron", 3], ["fireA", 3], ["fireB", 3]])
  if (forge.colors[k].length !== n) fail(`the Forge's ${k}`);

const look = { web: ref, size: SIZE, icons, colors, shade, fire, tune, sizes, life, forge };
fs.writeFileSync(path.join(dest, "look.json"), JSON.stringify(look, null, 1) + "\n");
