// Folds the sample days with the site's JS sim and compares the summary with parity.txt, which the Swift tests check too.
// node docs/village/parity.mjs           compare (exit 1 on a difference)
// node docs/village/parity.mjs --write   rewrite parity.txt
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { paritySummary } from "./sim.js";

const path = fileURLToPath(new URL("parity.txt", import.meta.url));
const actual = paritySummary();
if (process.argv.includes("--write")) {
  writeFileSync(path, actual);
  console.log(`Wrote ${actual.trim().split("\n").length} lines to parity.txt`);
  process.exit(0);
}
const expected = readFileSync(path, "utf8");
const a = actual.split("\n"), e = expected.split("\n");
let bad = 0;
for (let i = 0; i < Math.max(a.length, e.length); i++) {
  if (a[i] === e[i]) continue;
  if (++bad <= 5) console.log(`line ${i + 1}\n  js:      ${a[i]}\n  fixture: ${e[i]}`);
}
const lines = a.filter(Boolean);
console.log(lines.slice(0, 4).join("\n"));
console.log(bad ? `${bad} lines differ from parity.txt` : `parity ok: ${lines.length} lines match parity.txt`);
process.exit(bad ? 1 : 0);
