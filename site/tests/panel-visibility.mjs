// The mixer's visibility conditions (src/lib/visibility.js) against the
// catalog they are built from (public/bake/catalog.json): one case per
// condition, the sweep that every catalog key has a control or a stated
// reason, and the catalog's per-pattern reads against the engine's keys.
//
//   node site/tests/panel-visibility.mjs
//
// It runs in `just test-site`. The conditions are read from the engine
// (compose.lua's pattern branch, pattern.lua's reads, the touches gates),
// not fitted to a measurement; the withheld proof
// (site/tests/withheld.mjs over tools/settings_effect.lua --sample) is
// the check that no hidden control has an effect at real sizes.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { shows, LEFT_OUT } from "../src/lib/visibility.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
const data = { patterns: catalog.patterns };
let failures = 0;
const check = (c, m) => { if (!c) { failures++; console.error("FAIL: " + m); } };

const keys = catalog.settings.map((s) => s.key);

// The sweep: every catalog key has a control in the panel or stands in
// LEFT_OUT with its reason in visibility.js. The panel's keys are read
// from the panel itself (Mixer.svelte, which the build compiles), not
// from a list kept here: every shows() gate the template calls, the
// pattern-key loop over the catalog's keys, the Fill select, the mix
// sliders (the visitors among them), the layout radios, the spin button
// and the growth section. A control taken out of the panel drops its key
// here and fails until it returns or is given a stated reason. A new
// catalog key (joint90, cellcolour2, …) fails the same way until the
// panel carries it or LEFT_OUT does.
const mixerSource = readFileSync(join(SITE, "src/lib/Mixer.svelte"), "utf8");
const PANEL_KEYS = new Set([...mixerSource.matchAll(/\bon\("([a-z]+)"\)/g)].map((m) => m[1]));
if (/\{#each pat\.keys/.test(mixerSource) && /\bon\(k\)/.test(mixerSource))
  for (const k of catalog.pattern_keys.map((p) => p.key)) PANEL_KEYS.add(k);
if (/bind:value=\{pattern\.name\}/.test(mixerSource)) PANEL_KEYS.add("pattern");
if (/bind:value=\{mix\[k\]\}/.test(mixerSource)) PANEL_KEYS.add("visitors");
if (/name="layout"/.test(mixerSource)) PANEL_KEYS.add("layout");
if (/Spin random inks/.test(mixerSource)) PANEL_KEYS.add("spin");
if (/class="growth"/.test(mixerSource)) PANEL_KEYS.add("growth");
for (const k of keys)
  check(LEFT_OUT.has(k) || PANEL_KEYS.has(k), `the key ${k} has no control in the panel and no reason: give it one`);

// The catalog's reads name only real keys, and its glint modes only real
// glint values.
const glintValues = new Set((catalog.settings.find((s) => s.key === "glint")?.values ?? "").split(",").map((v) => v.trim()));
for (const p of catalog.patterns) {
  for (const k of p.reads ?? []) check(keys.includes(k), `${p.name}: reads lists ${k}, not a catalog key`);
  for (const m of p.glint ?? []) check(glintValues.has(m), `${p.name}: glint lists ${m}, not a glint value`);
  check((p.reads ?? []).includes("glint") === (p.glint ?? []).length > 1, `${p.name}: glint reads and glint modes disagree`);
}

// One case per condition. Coordinates: project/expression left out where
// the condition does not read them.
const C = (over) => ({
  project: "article", expression: "geometry", layout: "left", backdrop: "light",
  pattern: { name: "kikko", hero: "none" }, randomInk: false, ...over,
});
const cases = [
  // pattern keys: no pattern, no control (compose.lua's pattern branch)
  ["edge", C({ expression: "flora", pattern: { name: "", hero: "none" } }), false],
  ["edge", C({}), true],
  ["pattern", C({ expression: "flora", pattern: { name: "", hero: "none" } }), false],
  ["pattern", C({ pattern: { name: "", hero: "none" } }), true],
  // per-pattern reads from the catalog
  ["panels", C({ pattern: { name: "sikku_kolam", hero: "none" } }), true],
  ["panels", C({ pattern: { name: "kikko", hero: "none" } }), false],
  ["starfill", C({ pattern: { name: "khatam", hero: "none" } }), true],
  ["starfill", C({ pattern: { name: "kikko", hero: "none" } }), false],
  ["joint", C({ pattern: { name: "cosmatesque", hero: "none" } }), true],
  ["joint", C({ pattern: { name: "kikko", hero: "none" } }), false],
  ["cellcolour", C({ pattern: { name: "cosmatesque", hero: "none" } }), true],
  ["cellcolour", C({ pattern: { name: "truchet", hero: "none" } }), false],
  ["deviant", C({ pattern: { name: "celtic_knot", hero: "none" } }), false],
  ["deviant", C({ pattern: { name: "kikko", hero: "none" } }), true],
  ["stray", C({ pattern: { name: "sikku_kolam", hero: "none" } }), false],
  // saturation/lighten: the hero motif carries them where fills bypass them
  ["saturation", C({ pattern: { name: "asanoha", hero: "none" } }), true], // reads it (dark pages), so always shown
  ["saturation", C({ pattern: { name: "asanoha", hero: "rose" } }), true],
  ["lighten", C({ pattern: { name: "overlapping_circles", hero: "rose" } }), true],
  ["lighten", C({ pattern: { name: "overlapping_circles", hero: "none" } }), false],
  ["finish", C({ pattern: { name: "celtic_knot", hero: "rose" } }), true],
  ["finish", C({ pattern: { name: "celtic_knot", hero: "none" } }), false],
  // the guilloche band is painted in the role colours, so the same keys
  // reach it where the fills bypass them, with no hero present
  ["saturation", C({ pattern: { name: "truchet", hero: "none", edge: "guilloche" } }), true],
  ["saturation", C({ pattern: { name: "truchet", hero: "none", edge: "cell" } }), false],
  ["lighten", C({ pattern: { name: "overlapping_circles", hero: "none", edge: "guilloche" } }), true],
  ["finish", C({ pattern: { name: "celtic_knot", hero: "none", edge: "guilloche" } }), true],
  // hero/herogilding: not in a perimeter band; gilding needs a hero
  ["hero", C({ layout: "perimeter" }), false],
  ["hero", C({}), true],
  ["herogilding", C({ pattern: { name: "kikko", hero: "rose" } }), true],
  ["herogilding", C({ pattern: { name: "kikko", hero: "none" } }), false],
  ["herogilding", C({ layout: "perimeter", pattern: { name: "kikko", hero: "rose" } }), false],
  // flora's keys under a pattern
  ["mix", C({}), false],
  ["mix", C({ expression: "flora", pattern: { name: "", hero: "none" } }), true],
  ["visitors", C({}), false],
  ["ornaments", C({}), false],
  ["gilt", C({}), false],
  ["giltenv", C({}), false],
  ["giltlook", C({}), false],
  // the band's keys
  ["perimeterwidth", C({ layout: "perimeter" }), true],
  ["perimeterwidth", C({}), false],
  ["perimeterflora", C({ expression: "flora", layout: "perimeter", pattern: { name: "", hero: "none" } }), true],
  ["perimeterflora", C({ layout: "perimeter" }), false],
  ["perimeterdensity", C({ expression: "flora", layout: "perimeter", pattern: { name: "", hero: "none" } }), true],
  ["perimeterdensity", C({ expression: "flora", pattern: { name: "", hero: "none" } }), false],
  // seed and density paint in both expressions (the pattern grows from
  // the seed; density is the distance to text under a pattern)
  ["seed", C({}), true],
  ["density", C({}), true],
  ["seed", C({ expression: "flora", pattern: { name: "", hero: "none" } }), true],
  ["density", C({ expression: "flora", pattern: { name: "", hero: "none" } }), true],
  // spin needs a random ink
  ["spin", C({ randomInk: true }), true],
  ["spin", C({}), false],
  // palette: flora's parts; under a pattern the roles carry the effect
  ["palette", C({ expression: "flora", pattern: { name: "", hero: "none" } }), true],
  ["palette", C({}), false],
  ["palette", C({ pattern: { name: "", hero: "none" } }), true],
  // left out on purpose, growth only in Beamer
  ["header", C({}), false],
  ["tune", C({}), false],
  ["cache", C({}), false],
  ["giltdpi", C({}), false],
  ["growth", C({ project: "beamer" }), true],
  ["growth", C({}), false],
  // an unknown key shows (reachable before it is classified)
  ["somefuturekey", C({}), true],
];
for (const [k, ctx, want] of cases) {
  const on = shows(k, ctx, data);
  check(on === want, `${k} in ${JSON.stringify(ctx)}: control ${on}, want ${want}`);
}

if (failures) { console.error(`${failures} failure(s)`); process.exit(1); }
console.log(`panel visibility: ok (${keys.length} keys, ${catalog.patterns.length} patterns, ${cases.length} condition cases)`);
