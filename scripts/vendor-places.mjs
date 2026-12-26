// scripts/vendor-places.sh runs this in a copy of the web at one commit. It prints every
// place's colours: what the web's own module exports, and the few it writes where it uses them.
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const load = (file) => import(pathToFileURL(file));
/** The one colour written inside a top-level function of a file. */
const only = (file, name) => {
  const body = readFileSync(file, "utf8").split(`\nfunction ${name}(`)[1]?.split("\n}\n")[0] ?? "";
  const found = [...new Set(body.match(/#[0-9a-f]{6}\b/gi) ?? [])];
  if (found.length !== 1) throw new Error(`vendor-places: ${file} ${name}: ${found}; read the web's file and this script again`);
  return found[0];
};

/** The colours written inside a method of a class, in their order. */
const within = (file, name) => {
  const body = readFileSync(file, "utf8").split(`\n  ${name}(`)[1]?.split("\n  }\n")[0] ?? "";
  return body.match(/#[0-9a-f]{6}\b/gi) ?? [];
};

// A new place is a new entry here, and a `Decodable` in Swift read with `Places.read`.
const places = {
  async ballpark() {
    const { PARK, PAPER, INK, FIRST_WOOD } = await load("src/modes/baseball/paint.js");
    const file = "src/modes/baseball/ballpark.js";
    return { ...PARK, paper: PAPER, ink: INK, bulb: only(file, "lights"), cell: only(file, "board"), first: FIRST_WOOD };
  },
  // Kubb 99: the lanes' colours, and the tints of a field that is full or nearly full
  async kubb99() {
    const { RIVALS, MINE } = await load("src/modes/speed/many-view.js");
    const file = "src/modes/speed/field.js";
    const tints = [...readFileSync(file, "utf8").matchAll(/left <= 0 \? "(#[0-9a-f]{6})" : "(#[0-9a-f]{6})"/g)];
    if (tints.length !== 1) throw new Error(`vendor-places: ${file}: ${tints.length} tints; read the web's file and this script again`);
    return { mine: MINE, rivals: RIVALS, full: tints[0][1], nearly: tints[0][2] };
  },
  // the little map in the dark: the ground of each kind, in Camping and in Techno
  async maps() {
    const { NIGHT_SKIN, NEON_SKIN } = await load("src/render/palette.js");
    return { night: NIGHT_SKIN.hud.mapGround, neon: NEON_SKIN.hud.mapGround };
  },
  // the throw with the hand: what the web's drawing is painted with and its outlines (its
  // angles and sizes are HandOverlay.swift's), the dot where the last throw first touched,
  // and THROW's two faces
  async hand() {
    const { WOOD } = await load("src/render/palette.js");
    const { hudTune } = await load("src/render/throw-hud.js");
    const file = "src/render/throw-hand.js";
    globalThis.Path2D ??= class { constructor(d) { this.d = d; } };
    const { handTune: t, grip } = await load(file);
    // every fill of the grip, in its order: a path, and a colour or a blend's three
    const fills = (held, depth) => {
      const found = [];
      const c = new Proxy({}, {
        get: (own, key) => key in own ? own[key] : key === "createLinearGradient"
          ? () => { const across = []; return { across, addColorStop: (_, color) => across.push(color) }; }
          : key === "fill" ? (p) => p && found.push({ d: p.d, paint: own.fillStyle })
          : key === "fillRect" ? () => found.push({ rect: true, paint: own.fillStyle }) : () => {},
      });
      grip(c, { ink: t.ink, mono: false, held, depth });
      return found;
    };
    const need = (ok, what) => { if (!ok) throw new Error(`vendor-places: hand: ${what}; read the web's file and this script again`); };
    const own = fills(null, true);
    need(own.length === 15, `${own.length} fills`); // arm, four fingers, thumb and sleeve with their shades, cuff
    const part = (list, i) => ({ d: list[i].d, by: list[i + 1].d });
    const wood = fills("baton", true).slice(2, -13);
    const under = wood.at(-1).paint.match(/^rgba\((\d+),(\d+),(\d+),(\.\d+)\)$/)?.slice(1).map(Number);
    const lines = wood.find((f) => f.paint === WOOD.grain);
    need(wood.at(-1).rect && under && lines, "the wood");
    const fingers = readFileSync(file, "utf8").match(/for \(const \[y, l, r\] of \[([^;]*?)\]\) \{/)?.[1];
    need(fingers, "the fingers");
    const css = readFileSync("src/styles/game/hud.css", "utf8");
    const face = (rule) => (css.split(`.look-hint[data-hand="${rule} {`)[1]?.split("}")[0].match(/#[0-9a-f]{3,6}\b/gi) ?? [])
      .map((c) => c.length === 4 ? "#" + [...c.slice(1)].map((v) => v + v).join("") : c);
    const button = { baton: face('throw"]::after'), stripes: face('power"]') };
    need(button.baton.length === 2 && button.stripes.length === 2, "THROW's faces");
    const [fill, edge, ...rest] = within("src/game/game.js", "drawHandContact");
    need(edge && !rest.length, "the dot");
    const { shade, top, light, endShade, end, grain, bevel, ring } = WOOD;
    return {
      contact: { fill, edge }, ink: t.ink, release: hudTune.release, good: t.good, bad: t.bad,
      skin: { across: own[0].paint.across, shade: t.skinShade },
      sleeve: { across: own[12].paint.across, shade: t.sleeveShade },
      wood: {
        shade, top, light, endShade, end, ring, grain, bevel,
        under: "#" + under.slice(0, 3).map((v) => v.toString(16).padStart(2, "0")).join(""), underAlpha: under[3],
        lines: lines.d,
      },
      parts: {
        arm: part(own, 0), thumb: part(own, 10), sleeve: part(own, 12), cuff: { d: own[14].d },
        baton: part(fills("baton", false), 2), kubb: part(fills("kubb", false), 2),
      },
      fingers: JSON.parse(`[${fingers.replace(/,\s*$/, "")}]`),
      button,
    };
  },
};

const out = {};
for (const [name, read] of Object.entries(places)) out[name] = await read();
process.stdout.write(JSON.stringify(out));
