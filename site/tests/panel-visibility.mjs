// The mixer's conditions (src/lib/visibility.js) against the measurement
// they read (src/lib/settings-effect.json), both ways and for completeness.
//
//   node site/tests/panel-visibility.mjs
//
// It runs in `just test-site`. The data file is written by
// tools/settings_effect.lua (`just settings-effect --data ...`, minutes for
// the whole sweep); a pattern, hero or key it lacks shows its control and
// fails here, asking for the measurement again.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { shows, SHOWS, LEFT_OUT } from "../src/lib/visibility.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
const data = JSON.parse(readFileSync(join(SITE, "src/lib/settings-effect.json"), "utf8"));
let failures = 0;
const check = (c, m) => { if (!c) { failures++; console.error("FAIL: " + m); } };

const keys = catalog.settings.map((s) => s.key);
const patterns = catalog.patterns.map((p) => p.name);
const heroes = (catalog.settings.find((s) => s.key === "hero")?.values ?? "").split(",").map((v) => v.trim()).filter((v) => v && v !== "none");
const missing = (where) => `missing from src/lib/settings-effect.json: ${where}: run the measurement again (just settings-effect --data site/src/lib/settings-effect.json)`;

// A key, a pattern or a hero the file lacks shows the control, and the file
// must be measured again.
for (const k of keys) {
  const known = patterns.some((p) => data.patterns[p]?.[k] !== undefined);
  if (!known && !LEFT_OUT.has(k)) check(false, missing(`the key ${k}`));
}
for (const p of patterns) check(data.patterns[p] !== undefined, missing(`the pattern ${p}`));
for (const h of heroes) check(data.heroes[h]?.herogilding !== undefined, missing(`the hero ${h}`));

// Both ways, over every pattern and key of the measurement: a measured change
// has its control, and a control a pattern has is a measured change (so a key
// the pattern does not take is hidden, not shown and dead).
const base = { project: "article", expression: "geometry", layout: "left", backdrop: "light", pattern: { name: "", hero: "none" } };
for (const p of patterns) {
  for (const k of keys) {
    const cell = data.patterns[p]?.[k];
    if (cell === undefined) continue;
    const on = shows(k, { ...base, pattern: { name: p, hero: "none" } }, data);
    check(!(cell === 1 && !on), `${k}: changes ${p}, but has no control there`);
    const onlyMode = SHOWS[k] !== undefined;
    check(!(on && cell === 0 && !onlyMode), `${k}: a control on ${p}, but it changes nothing there`);
  }
}
// The hero's gilding against the hero's own measurement.
for (const h of heroes) {
  const on = shows("herogilding", { ...base, pattern: { name: "rosette_lattice", hero: h } }, data);
  check(on === (data.heroes[h]?.herogilding === 1), `herogilding on hero ${h}: control ${on}, measured ${data.heroes[h]?.herogilding}`);
}

if (failures) { console.error(`${failures} failure(s)`); process.exit(1); }
console.log(`panel visibility: ok (${patterns.length} patterns, ${heroes.length} heroes, ${keys.length} keys)`);
