// Draws withheld states for tools/settings_effect.lua --sample <list>: the
// states are random (project, expression, layout, pattern, hero, backdrop,
// stage, edge), and per state only the keys the visibility rule HIDES are
// listed — the proof needs only those painted exhaustively (a hidden
// control with an effect must not exist). The effective state
// (src/lib/state.js) over visibility.js is the authority; nothing of the
// rule is copied here.
//
//   node site/tests/sample-states.mjs --seed 21 --count 96 --out build/proof/states21.tsv
//   texlua tools/settings_effect.lua --sample build/proof/states21.tsv \
//     --realsize --out build/proof/proof21.tsv
//   node site/tests/withheld.mjs build/proof/proof21.tsv
//
// Left out of the list: the panel's left-out keys (tune, cache, giltdpi,
// header) and growth, the beamer-floral theme's key, which the painter
// does not paint (the preview always shows the finished page). The Lua
// side skips pattern keys on flora pages by the reference rows' shortcut
// and names them in its output.
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { shows, LEFT_OUT } from "../src/lib/visibility.js";
import { effectiveState } from "../src/lib/state.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const opt = (name, dflt) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] ? args[i + 1] : dflt;
};
const seed = Number(opt("seed", "21"));
const count = Number(opt("count", "96"));
const out = opt("out", "build/proof/states.tsv");

const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
const meta = { catalog };
const data = { patterns: catalog.patterns };
const keys = catalog.settings.map((s) => s.key).filter((k) => !LEFT_OUT.has(k) && k !== "growth");
const layouts = catalog.layouts.map((l) => l.name);
const patterns = catalog.patterns.map((p) => p.name);
const heroes = ["none", ...(catalog.settings.find((s) => s.key === "hero")?.values ?? "").split(",").map((v) => v.trim()).filter((v) => v && v !== "none")];
const EDGES = ["dissolve", "cell", "border", "guilloche"];
// The groups the mixer lists (a tag shared by two or more patterns, no
// pattern of that name; an opt-in pattern only in its own name and symbol).
const groups = (() => {
  const by = {};
  for (const p of catalog.patterns) for (const t of p.tags) if (!p.opt_in || t === "symbol") (by[t] ??= []).push(p.name);
  return Object.entries(by).filter(([t, m]) => m.length > 1 && !patterns.includes(t)).map(([t]) => t);
})();

// mulberry32: a small seeded RNG, so a proof run is reproducible.
let a = seed >>> 0;
const rnd = () => {
  a = (a + 0x6d2b79f5) | 0;
  let t = Math.imul(a ^ (a >>> 15), 1 | a);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const pick = (xs) => xs[Math.floor(rnd() * xs.length)];

const idOf = (s) => [s.project, s.expression, s.layout, s.pattern, s.hero, s.backdrop, s.stage, s.edge].join("\t");
const states = new Map();
const add = (s) => states.set(idOf(s), s);
while (states.size < count) {
  const project = pick(["article", "book", "beamer"]);
  const expression = pick(["flora", "geometry"]);
  const layout = pick(layouts);
  // Geometry sometimes has the flora fill (no pattern), sometimes a group.
  const pattern = expression === "geometry"
    ? (rnd() < 0.15 ? "-" : pick([...patterns, ...groups]))
    : "-";
  const hero = expression === "geometry" && pattern !== "-" ? pick(heroes) : "none";
  const backdrop = rnd() < 0.5 ? "light" : "dark";
  const stage = project === "beamer" && rnd() < 0.35 ? pick(["left", "right"]) : "-";
  const edge = expression === "geometry" && pattern !== "-" && rnd() < 0.35 ? pick(EDGES) : "-";
  add({ project, expression, layout, pattern, hero, backdrop, stage, edge });
}
// Scrollwork must be among the states (it is the heavy class).
if (![...states.values()].some((s) => s.layout === "scrollwork")) {
  add({ project: "beamer", expression: "flora", layout: "scrollwork", pattern: "-", hero: "none", backdrop: "dark", stage: "-", edge: "-" });
}
// The new and changed patterns must be among them too (cosmatesque with
// its hero and joint/cellcolour, stars_4_6_12, truchet's ends).
for (const s of [
  ...["cosmatesque", "stars_4_6_12"].flatMap((pattern) =>
    ["article", "beamer"].flatMap((project) =>
      ["left", "perimeter", "wreath"].map((layout) => ({
        project, expression: "geometry", layout, pattern,
        hero: pattern === "cosmatesque" ? "cosmatesque" : "none", backdrop: "light", stage: "-", edge: "-",
      })))),
  ...["article", "beamer"].flatMap((project) =>
    ["left", "perimeter"].map((layout) => ({
      project, expression: "geometry", layout, pattern: "truchet", hero: "none", backdrop: "dark", stage: "-", edge: "-",
    }))),
]) add(s);
// The cases the random draw can miss: Geometry with the flora fill, a
// staged page, the guilloche edge, and a group name.
for (const s of [
  { project: "article", expression: "geometry", layout: "left", pattern: "-", hero: "none", backdrop: "light", stage: "-", edge: "-" },
  { project: "book", expression: "geometry", layout: "surround", pattern: "-", hero: "none", backdrop: "dark", stage: "-", edge: "-" },
  { project: "beamer", expression: "geometry", layout: "perimeter", pattern: "-", hero: "none", backdrop: "light", stage: "right", edge: "-" },
  { project: "beamer", expression: "geometry", layout: "perimeter", pattern: "kikko", hero: "rosette", backdrop: "light", stage: "right", edge: "-" },
  { project: "beamer", expression: "flora", layout: "left", pattern: "-", hero: "none", backdrop: "dark", stage: "left", edge: "-" },
  { project: "article", expression: "geometry", layout: "left", pattern: "truchet", hero: "none", backdrop: "light", stage: "-", edge: "guilloche" },
  { project: "beamer", expression: "geometry", layout: "perimeter", pattern: "celtic_knot", hero: "none", backdrop: "dark", stage: "right", edge: "guilloche" },
  { project: "article", expression: "geometry", layout: "left", pattern: "overlapping_circles", hero: "none", backdrop: "light", stage: "-", edge: "guilloche" },
  { project: "article", expression: "geometry", layout: "left", pattern: "japanese", hero: "none", backdrop: "light", stage: "-", edge: "-" },
]) add(s);

const lines = ["project\texpression\tlayout\tpattern\thero\tbackdrop\tstage\tedge\tkey"];
for (const s of states.values()) {
  const eff = effectiveState({
    project: s.project, expression: s.expression, layout: s.layout, backdrop: s.backdrop,
    pattern: { name: s.pattern === "-" ? "" : s.pattern, hero: s.hero, edge: s.edge === "-" ? "dissolve" : s.edge },
    stage: { mode: s.stage === "-" ? "off" : s.stage },
  }, meta);
  for (const k of keys) if (!shows(k, eff.ctx, data)) lines.push(`${idOf(s)}\t${k}`);
}
mkdirSync(dirname(join(process.cwd(), out)), { recursive: true });
writeFileSync(out, lines.join("\n") + "\n");
console.log(`sample-states: ${states.size} states, ${lines.length - 1} hidden keys listed -> ${out}`);
