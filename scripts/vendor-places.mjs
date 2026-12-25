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
};

const out = {};
for (const [name, read] of Object.entries(places)) out[name] = await read();
process.stdout.write(JSON.stringify(out));
