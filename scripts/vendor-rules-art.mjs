// scripts/vendor-art.sh sync runs this: node vendor-rules-art.mjs <web> <how.js> <dest>.
// The pictures beside Baseball Kubb's rules, which the web's src/modes/baseball/how.js holds
// as SVG with strokes: each as a PNG, 72 pt wide at 4x, named in home.json's "rules".
import { createHash } from "node:crypto";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";

const [web, source, dest] = process.argv.slice(2);
const require = createRequire(path.join(web, "package.json"));
const { initWasm, Resvg } = require("@resvg/resvg-wasm");
await initWasm(fs.readFileSync(require.resolve("@resvg/resvg-wasm/index_bg.wasm")));

const js = fs.readFileSync(source, "utf8");
const open = js.match(/`<svg viewBox="\$\{box\}" ([^>]*)>\$\{inner\}<\/svg>`/)?.[1];
const drawn = [...js.matchAll(/svg\(\s*"([\d ]+)",\s*`([^`]*)`,?\s*\)/g)];
if (!open || drawn.length !== 4 || drawn.some((d) => d[2].includes("${"))) {
  console.error("vendor-art: baseball/how.js has changed, read it and vendor-rules-art.mjs again");
  process.exit(1);
}
const rules = drawn.map(([, box, inner], i) => {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${box}" ${open}>${inner}</svg>`;
  const png = new Resvg(svg, { fitTo: { mode: "width", value: 288 } }).render().asPng();
  const file = `baseball-rule-${i + 1}.png`;
  fs.writeFileSync(path.join(dest, file), png);
  return { file, sha256: createHash("sha256").update(png).digest("hex") };
});
const list = path.join(dest, "home.json");
const home = JSON.parse(fs.readFileSync(list, "utf8"));
fs.writeFileSync(list, JSON.stringify({ ...home, rules }, null, 2) + "\n");
