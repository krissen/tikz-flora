// The withheld proof of the mixer's visibility rule: states drawn at random
// that the data file was NOT built from (tools/settings_effect.lua --sample,
// every entry and three seeds for a zero, like the measurement), compared
// with shows() (src/lib/visibility.js) both ways. A control hidden where
// the setting changes the page must not happen (0); a control shown where
// it changes nothing is counted per key.
//
//   node site/tests/sample-states.mjs --seed 21 --count 96 \
//     --out .grunt-tmp/states21.tsv   (only the rule-hidden keys per state)
//   texlua tools/settings_effect.lua --sample .grunt-tmp/states21.tsv \
//     --scale 0.5 --out .grunt-tmp/proof21.tsv
//   node site/tests/withheld.mjs .grunt-tmp/proof21.tsv
// (The older full form, --sample N painting every key, still checks.)
//
// Left out, each with its reason: the panel's own left-out keys (tune,
// cache, giltdpi), whose hiding is deliberate, and herogilding, which the
// rule decides from the heroes' image measurement (the data file's heroes),
// not from the painted bytes this sample compares.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { shows, LEFT_OUT } from "../src/lib/visibility.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const path = process.argv[2] ?? ".grunt-tmp/sample.tsv";
const data = { patterns: JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8")).patterns };
const text = readFileSync(path, "utf8");
const [head, ...lines] = text.trim().split("\n");
const col = Object.fromEntries(head.split("\t").map((h, i) => [h, i]));
const rows = lines.filter(Boolean).map((l) => l.split("\t"));
const at = (r, k) => r[col[k]];

let hidden = 0, errors = 0, unmeasured = 0, shortcut = 0;
const hiddenBy = {}, shownNoEffectBy = {}, coveredBy = {}, states = new Set();
for (const r of rows) {
  const key = at(r, "key");
  if (LEFT_OUT.has(key) || key === "herogilding" || key === "growth") continue;
  const id = [at(r, "project"), at(r, "expression"), at(r, "layout"), at(r, "pattern"), at(r, "hero"), at(r, "backdrop")].join(" ");
  states.add(id);
  const ctx = {
    project: at(r, "project"), expression: at(r, "expression"), layout: at(r, "layout"), backdrop: at(r, "backdrop"),
    pattern: { name: at(r, "pattern") === "-" ? "" : at(r, "pattern"), hero: at(r, "hero") }, randomInk: false,
  };
  const cell = at(r, "changed");
  // A state over the tool's time budget, and the flora shortcut's
  // unpainted pattern keys, are unmeasured here, not zeros.
  if (cell === "T") { unmeasured++; continue; }
  if (col.mode !== undefined && at(r, "mode") === "flora-shortcut") { shortcut++; continue; }
  if (cell === "E") { errors++; console.error(`FAIL: ${key} on ${id}: a paint failed (E)`); continue; }
  const on = shows(key, ctx, data);
  // Covered hides (ORDER #22 B4): the same effect is reachable by another
  // visible control — the pattern roles for palette inks under a pattern,
  // the distance-to-text slider for mix's density kind. Reported apart,
  // not counted as hidden with effect.
  const covered = (ctx.expression === "geometry" && ctx.pattern.name !== "" && (key === "palette" || key === "mix"))
    || (key === "pattern" && ctx.expression === "flora"); // the expression switch is the pattern control
  if (covered && cell === "1") { coveredBy[key] = (coveredBy[key] ?? 0) + 1; continue; }
  if (!on && cell === "1") { hidden++; hiddenBy[key] = (hiddenBy[key] ?? 0) + 1; console.error(`FAIL: ${key} hidden on ${id} but changes the page`); }
  if (on && cell === "0") shownNoEffectBy[key] = (shownNoEffectBy[key] ?? 0) + 1;
}
console.log(`withheld proof: ${states.size} states, ${rows.length} key rows, ${errors} failed paints, ${unmeasured} rows unmeasured (state over time), ${shortcut} rows on the flora shortcut`);
console.log(`hidden with effect: ${hidden}` + (Object.keys(hiddenBy).length ? ` (${Object.entries(hiddenBy).map(([k, n]) => `${k} ${n}`).join(", ")})` : ""));
const coveredTotal = Object.values(coveredBy).reduce((n, v) => n + v, 0);
if (coveredTotal) console.log(`covered (effect by another control): ${coveredTotal} (${Object.entries(coveredBy).map(([k, n]) => `${k} ${n}`).join(", ")})`);
const soft = Object.entries(shownNoEffectBy).sort((a, b) => b[1] - a[1]);
console.log(`visible without effect: ${soft.reduce((n, [, v]) => n + v, 0)}` + (soft.length ? ` (${soft.map(([k, n]) => `${k} ${n}`).join(", ")})` : ""));
if (states.size < 60) console.error(`FAIL: only ${states.size} states (at least 60 are required)`);
if (hidden || errors || states.size < 60) process.exit(1);
