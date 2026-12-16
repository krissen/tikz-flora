// Draws withheld states for tools/settings_effect.lua --sample <list>: the
// states are random (project, expression, layout, pattern, hero, backdrop),
// and per state only the keys the visibility rule HIDES are listed — the
// proof needs only those painted exhaustively (a hidden control with an
// effect must not exist). visibility.js is the authority; nothing of the
// rule is copied here.
//
//   node site/tests/sample-states.mjs --seed 21 --count 96 --out .grunt-tmp/states21.tsv
//   texlua tools/settings_effect.lua --sample .grunt-tmp/states21.tsv \
//     --scale 0.5 --out .grunt-tmp/proof21.tsv
//   node site/tests/withheld.mjs .grunt-tmp/proof21.tsv
//
// Left out of the list, as in withheld.mjs: the panel's left-out keys and
// herogilding (decided by the heroes' image measurement). The Lua side
// skips pattern keys on flora states by the reference rows' shortcut and
// names them in its output.
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { shows, LEFT_OUT } from "../src/lib/visibility.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const opt = (name, dflt) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] ? args[i + 1] : dflt;
};
const seed = Number(opt("seed", "21"));
const count = Number(opt("count", "96"));
const out = opt("out", ".grunt-tmp/states.tsv");

const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
const data = { patterns: catalog.patterns };
const keys = catalog.settings.map((s) => s.key).filter((k) => !LEFT_OUT.has(k) && k !== "herogilding" && k !== "growth");
const layouts = catalog.layouts.map((l) => l.name);
const patterns = catalog.patterns.map((p) => p.name);
const heroes = ["none", ...(catalog.settings.find((s) => s.key === "hero")?.values ?? "").split(",").map((v) => v.trim()).filter((v) => v && v !== "none")];

// mulberry32: a small seeded RNG, so a proof run is reproducible.
let a = seed >>> 0;
const rnd = () => {
  a = (a + 0x6d2b79f5) | 0;
  let t = Math.imul(a ^ (a >>> 15), 1 | a);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const pick = (xs) => xs[Math.floor(rnd() * xs.length)];

const states = new Map();
while (states.size < count) {
  const project = pick(["article", "book", "beamer"]);
  const expression = pick(["flora", "geometry"]);
  const layout = pick(layouts);
  const pattern = expression === "geometry" ? pick(patterns) : "-";
  const hero = expression === "geometry" ? pick(heroes) : "none";
  const backdrop = rnd() < 0.5 ? "light" : "dark";
  states.set([project, expression, layout, pattern, hero, backdrop].join("\t"), { project, expression, layout, pattern, hero, backdrop });
}
// Scrollwork must be among the states (it is the heavy class).
if (![...states.values()].some((s) => s.layout === "scrollwork")) {
  const s = { project: "beamer", expression: "flora", layout: "scrollwork", pattern: "-", hero: "none", backdrop: "dark" };
  states.set([s.project, s.expression, s.layout, s.pattern, s.hero, s.backdrop].join("\t"), s);
}
// The new and changed patterns must be among them too (cosmatesque with
// its hero and joint/cellcolour, stars_4_6_12, truchet's ends).
for (const s of [
  ...["cosmatesque", "stars_4_6_12"].flatMap((pattern) =>
    ["article", "beamer"].flatMap((project) =>
      ["left", "perimeter", "wreath"].map((layout) => ({
        project, expression: "geometry", layout, pattern,
        hero: pattern === "cosmatesque" ? "cosmatesque" : "none", backdrop: "light",
      })))),
  ...["article", "beamer"].flatMap((project) =>
    ["left", "perimeter"].map((layout) => ({
      project, expression: "geometry", layout, pattern: "truchet", hero: "none", backdrop: "dark",
    }))),
]) states.set([s.project, s.expression, s.layout, s.pattern, s.hero, s.backdrop].join("\t"), s);

const lines = ["project\texpression\tlayout\tpattern\thero\tbackdrop\tkey"];
for (const s of states.values()) {
  const ctx = { project: s.project, expression: s.expression, layout: s.layout, backdrop: s.backdrop, pattern: { name: s.pattern === "-" ? "" : s.pattern, hero: s.hero }, randomInk: false };
  for (const k of keys) if (!shows(k, ctx, data)) lines.push(`${s.project}\t${s.expression}\t${s.layout}\t${s.pattern}\t${s.hero}\t${s.backdrop}\t${k}`);
}
writeFileSync(out, lines.join("\n") + "\n");
console.log(`sample-states: ${states.size} states, ${lines.length - 1} hidden keys listed -> ${out}`);
