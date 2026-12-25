// Where a web source file is, by either name: the web's src/ and backend/ became TypeScript
// in December 2026 (its docs/TYPES.md), so x.js, x.mjs and x.jsx are now x.ts and x.tsx. A
// checkout from before the change still has the old names.
import { existsSync } from "node:fs";

export function webFile(file) {
  const typed = [file.replace(/\.m?js$/, ".ts"), file.replace(/\.jsx$/, ".tsx")];
  return [file, ...typed].find((name) => existsSync(name)) ?? file;
}
