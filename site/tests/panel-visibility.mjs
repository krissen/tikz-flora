// The mixer's controls (src/lib/visibility.js) against the measurement they
// read (src/lib/settings-effect.json), every context and every key, both
// ways, and the measurement's completeness.
//
//   node site/tests/panel-visibility.mjs
//
// It runs in `just test-site`. The data file is written by
// tools/settings_effect.lua (`just settings-effect --data ...`, minutes for
// the whole sweep; `--patterns NAME` measures one). Exempt are only the keys
// the panel leaves out on purpose, each with its reason.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { shows, LEFT_OUT } from "../src/lib/visibility.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
const data = JSON.parse(readFileSync(join(SITE, "src/lib/settings-effect.json"), "utf8"));
let failures = 0;
const check = (c, m) => { if (!c) { failures++; console.error("FAIL: " + m); } };

const keys = catalog.settings.map((s) => s.key);
const patterns = catalog.patterns.map((p) => p.name);
const heroes = (catalog.settings.find((s) => s.key === "hero")?.values ?? "").split(",").map((v) => v.trim()).filter((v) => v && v !== "none");
const missing = (where) => `missing from src/lib/settings-effect.json: ${where}: run the measurement again (just settings-effect --data site/src/lib/settings-effect.json)`;

// Every row is measured under one rule (all entries, three seeds for a
// zero); a row from an older rule is refused, so a stale measurement can
// never pass quietly. Remeasure with tools/settings_effect.lua --zeros.
check(data.rule === 2, `the data file's rule is ${data.rule}: run the measurement again (just settings-effect)`);
for (const at of [...(data.contexts ?? []), ...(data.reference ?? [])])
  check(at.rule === 2, `the row ${at.name} was measured under rule ${at.rule}: remeasure it (tools/settings_effect.lua --zeros)`);

// Only these are left out of the comparison, each with its reason.
const EXEMPT = new Map([
  ...[...LEFT_OUT].map((k) => [k, "not in the panel (site/README.md)"]),
  ["growth", "the beamer-floral theme's key, not the engine's"],
  ["header", "the baked page's furniture: the preview's text is baked in, so a header control could not show its effect"],
]);

// Every catalog key with an effect has a control in the panel, or stands
// here with its reason: a new key (joint, cellcolour, …) fails this test
// until it gets one or the other. The list is the panel's controls.
const PANEL_KEYS = new Set([
  "layout", "seed", "mix", "density", "visitors", "palette", "colourway", "spin",
  "ornaments", "gilt", "giltenv", "giltlook", "backdrop", "pattern", "edge",
  "hero", "outer", "scale", "patternpalette", "saturation", "finish", "bands",
  "ground", "ends", "panels", "starfill", "gapfill", "alternate", "glint",
  "herogilding", "deviant", "stray", "lighten", "bandwidth", "perimeterwidth",
  "perimeterdensity", "perimeterflora",
]);
for (const k of keys)
  check(EXEMPT.has(k) || PANEL_KEYS.has(k), `the key ${k} has no control in the panel and no reason: give it one`);

// A key, a pattern or a hero the file lacks shows the control, and the file
// must be measured again.
for (const p of patterns) check(data.contexts.some((x) => x.pattern === p), missing(`the pattern ${p}`));
for (const h of heroes) check(data.heroes[h]?.herogilding !== undefined, missing(`the hero ${h}`));
for (const k of keys) {
  if (EXEMPT.has(k)) continue;
  check(data.contexts.some((x) => x.keys?.[k] !== undefined), missing(`the key ${k}`));
}

// The pattern cells measured over every mode (pm/ contexts): the verdict
// in the data file (data.patterns) must be 1 exactly where some mode
// measured a change, 0 exactly where every measured mode measured none.
{
  const recomputed = {};
  for (const at of data.contexts) {
    if (!at.name.startsWith("pm/")) continue;
    const [, pattern, , , backdrop] = at.name.split("/");
    for (const [k, v] of Object.entries(at.keys ?? {})) {
      if (v !== 0 && v !== 1) continue;
      recomputed[pattern] ??= {};
      recomputed[pattern][backdrop] ??= {};
      recomputed[pattern][backdrop][k] = Math.max(recomputed[pattern][backdrop][k] ?? 0, v);
    }
  }
  for (const [pattern, byBd] of Object.entries(recomputed)) {
    for (const [bd, byKey] of Object.entries(byBd)) {
      for (const [k, v] of Object.entries(byKey))
        check(data.patterns?.[pattern]?.[bd]?.[k] === v, `patterns verdict ${pattern}/${bd}/${k} is ${data.patterns?.[pattern]?.[bd]?.[k]}, the pm modes give ${v}`);
    }
  }
}

// Every context of the measurement, every key, both ways: a measured change
// has its control, and a control has a measured change. (The pm/ contexts
// are checked by verdict above instead: a zero there is one mode's, and
// the rule answers from the verdict over all modes.)
const ctxOf = (at) => ({ project: at.project, expression: at.expression, layout: at.layout, backdrop: at.backdrop, pattern: { name: at.pattern, hero: at.hero }, randomInk: at.randomInk === 1 });
for (const at of data.contexts) {
  if (at.name.startsWith("pm/")) continue;
  const ctx = ctxOf(at);
  for (const k of keys) {
    if (EXEMPT.has(k)) continue;
    const cell = at.keys?.[k];
    if (cell === undefined) continue;
    // Where the pattern's verdict over every mode stands (data.patterns),
    // the plain page's cell is one mode's measurement and the verdict is
    // checked above instead.
    if (at.layout === "left" && at.hero === "none" && data.patterns?.[at.pattern]?.[at.backdrop]?.[k] !== undefined) continue;
    const on = shows(k, ctx, data);
    check(on === (cell === 1), `${k} on ${at.name}: control ${on}, measured ${cell}`);
  }
}
// One case per patterned-cell key (ORDER #19): states the plain page's
// zero used to hide. Each fails on the rule before the verdicts (a228b9a):
// the light ones hidden by P(pattern), the dark verdict-zero ones shown
// by the old dark branch.
{
  const cases = [
    // [key, project, layout, pattern, hero, backdrop, shown]
    ["saturation", "beamer", "bouquet", "overlapping_circles", "rose", "light", true],
    ["lighten", "beamer", "bouquet", "overlapping_circles", "rose", "light", true],
    ["stray", "beamer", "bouquet", "overlapping_circles", "rose", "light", true],
    ["finish", "article", "left", "celtic_knot", "rosette", "light", true],
    ["glint", "beamer", "surround", "sikku_kolam", "none", "dark", false],
    ["deviant", "beamer", "surround", "sikku_kolam", "none", "dark", false],
    ["mix", "beamer", "surround", "celtic_knot", "none", "dark", false],
  ];
  for (const [k, project, layout, pattern, hero, backdrop, want] of cases) {
    const on = shows(k, { project, expression: "geometry", layout, backdrop, pattern: { name: pattern, hero }, randomInk: false }, data);
    check(on === want, `${k} on ${project}/${layout}/${pattern}/${hero}/${backdrop}: control ${on}, want ${want}`);
  }
}

// The hero's gilding against each hero's own measurement.
for (const h of heroes) {
  const on = shows("herogilding", { project: "article", expression: "geometry", layout: "left", backdrop: "light", pattern: { name: "rosette_lattice", hero: h } }, data);
  check(on === (data.heroes[h]?.herogilding === 1), `herogilding on hero ${h}: control ${on}, measured ${data.heroes[h]?.herogilding}`);
}

if (failures) { console.error(`${failures} failure(s)`); process.exit(1); }
console.log(`panel visibility: ok (${data.contexts.length} contexts, ${patterns.length} patterns, ${heroes.length} heroes, ${keys.length} keys)`);
