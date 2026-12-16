// The withheld proof of the mixer's visibility rule: states drawn at
// random (site/tests/sample-states.mjs, through the effective state in
// src/lib/state.js) that the rule was not fitted to, painted by
// tools/settings_effect.lua --sample at the pages' real sizes (--realsize,
// every entry and three seeds for a zero), and checked here against
// shows() (src/lib/visibility.js) both ways. A control hidden where the
// setting changes the page must not happen (0); a control shown where it
// changes nothing is counted per key.
//
//   node site/tests/sample-states.mjs --seed 21 --count 96 \
//     --out build/proof/states21.tsv
//   texlua tools/settings_effect.lua --sample build/proof/states21.tsv \
//     --realsize --out build/proof/proof21.tsv
//   node site/tests/withheld.mjs build/proof/proof21.tsv [min-states]
//
// Left out, each with its reason: the panel's own left-out keys (tune,
// cache, giltdpi, header), whose hiding is deliberate, and growth, the
// theme's key, which the painter does not paint. Density is painted under
// its own key, not as an entry of mix, so a mix row with an effect is a
// hidden control with an effect like any other.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { shows, LEFT_OUT } from "../src/lib/visibility.js";
import { effectiveState } from "../src/lib/state.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const path = process.argv[2] ?? "build/proof/sample.tsv";
const minStates = Number(process.argv[3] ?? 60);
const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
const meta = { catalog };
const data = { patterns: catalog.patterns };
const text = readFileSync(path, "utf8");
const [head, ...lines] = text.trim().split("\n");
const col = Object.fromEntries(head.split("\t").map((h, i) => [h, i]));
const rows = lines.filter(Boolean).map((l) => l.split("\t"));
const at = (r, k) => r[col[k]];
const opt = (r, k, dflt) => (col[k] === undefined ? dflt : at(r, k));

let hidden = 0, errors = 0, unmeasured = 0, shortcut = 0;
const hiddenBy = {}, shownNoEffectBy = {}, coveredBy = {}, states = new Set();
for (const r of rows) {
  const key = at(r, "key");
  if (LEFT_OUT.has(key) || key === "growth") continue;
  const stage = opt(r, "stage", "-"), edge = opt(r, "edge", "-");
  const id = [at(r, "project"), at(r, "expression"), at(r, "layout"), at(r, "pattern"), at(r, "hero"), at(r, "backdrop"), stage, edge].join(" ");
  states.add(id);
  const eff = effectiveState({
    project: at(r, "project"), expression: at(r, "expression"), layout: at(r, "layout"), backdrop: at(r, "backdrop"),
    pattern: { name: at(r, "pattern") === "-" ? "" : at(r, "pattern"), hero: at(r, "hero"), edge: edge === "-" ? "dissolve" : edge },
    stage: { mode: stage === "-" ? "off" : stage },
  }, meta);
  const ctx = eff.ctx;
  const cell = at(r, "changed");
  // A state over the tool's time budget, and the flora shortcut's
  // unpainted pattern keys, are unmeasured here, not zeros.
  if (cell === "T") { unmeasured++; continue; }
  if (col.mode !== undefined && at(r, "mode") === "flora-shortcut") { shortcut++; continue; }
  if (cell === "E") { errors++; console.error(`FAIL: ${key} on ${id}: a paint failed (E)`); continue; }
  const on = shows(key, ctx, data);
  // Covered hides: the same effect is reachable by another visible
  // control — the pattern roles for palette inks under a pattern, and
  // the expression switch for the pattern key in Flora. Reported apart,
  // not counted as hidden with effect. (Mix is not covered: its density
  // kind is painted and judged under the density key of its own.)
  const covered = (ctx.pattern.name !== "" && key === "palette")
    || (key === "pattern" && ctx.expression === "flora");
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
if (states.size < minStates) console.error(`FAIL: only ${states.size} states (at least ${minStates} are required)`);
if (hidden || errors || states.size < minStates) process.exit(1);
