// The pattern-cell measurement (ORDER #19): P(pattern) was measured on one
// page (A4, left, no hero), and a zero there was read as the pattern's
// verdict everywhere. The cells where P is 0 but the reference row is 1
// (saturation, lighten, mix, finish, glint, deviant, stray on five
// patterns) are painted here over every layout, both page kinds, both
// backdrops and three heroes (none, rose, rosette), so the data file can
// carry the verdict the measurement supports: a zero stands only where
// every mode measures zero.
//
//   node site/tests/pattern-cells.mjs --list --out .grunt-tmp/cells.tsv
//   texlua tools/settings_effect.lua --sample .grunt-tmp/cells.tsv \
//     --scale 1 --out .grunt-tmp/cells_painted.tsv
//   node site/tests/pattern-cells.mjs --build .grunt-tmp/cells_painted.tsv \
//     --out .grunt-tmp/cells_settings.tsv
//   texlua tools/settings_effect.lua --from <tables>,.grunt-tmp/cells_settings.tsv \
//     --data site/src/lib/settings-effect.json
//
// The list is in sample-states.mjs form (state x key), split it in two
// halves to run two processes at once (nice -n 10 texlua ...).
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const has = (a) => args.includes(a);
const opt = (name, dflt) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] ? args[i + 1] : dflt;
};

const data = JSON.parse(readFileSync(join(SITE, "src/lib/settings-effect.json"), "utf8"));
const catalog = JSON.parse(readFileSync(join(SITE, "public/bake/catalog.json"), "utf8"));
const KEYS = ["saturation", "lighten", "mix", "finish", "glint", "deviant", "stray"];
const PATTERNS = ["asanoha", "celtic_knot", "overlapping_circles", "truchet", "sikku_kolam"];
const HEROES = ["none", "rose", "rosette"];
const KINDS = ["article", "slide"];

// The cells: P(pattern, backdrop)[key] = 0 while R(geometry, article, left)[key] = 1.
const base = data.reference.find((x) => x.name === "ref/geometry/A4/left");
const plain = (name, bd) => data.contexts.find((x) => x.pattern === name && x.layout === "left" && x.expression === "geometry" && x.backdrop === bd && x.hero === "none" && x.randomInk === 0);
const cells = [];
for (const p of PATTERNS) for (const bd of ["light", "dark"]) for (const k of KEYS)
  if (plain(p, bd)?.keys?.[k] === 0 && base.keys[k] === 1) cells.push({ pattern: p, backdrop: bd, key: k });

if (has("--list")) {
  const layouts = catalog.layouts.map((l) => l.name);
  const lines = ["project\texpression\tlayout\tpattern\thero\tbackdrop\tkey"];
  const byState = new Map();
  for (const c of cells) {
    for (const kind of KINDS) for (const layout of layouts) for (const hero of HEROES) {
      const project = kind === "slide" ? "beamer" : "article";
      const id = [project, "geometry", layout, c.pattern, hero, c.backdrop].join("\t");
      if (!byState.has(id)) byState.set(id, []);
      byState.get(id).push(c.key);
    }
  }
  for (const [id, ks] of byState) for (const k of [...new Set(ks)]) lines.push(`${id}\t${k}`);
  const out = opt("out", ".grunt-tmp/cells.tsv");
  writeFileSync(out, lines.join("\n") + "\n");
  console.log(`pattern-cells: ${cells.length} cells, ${byState.size} states, ${lines.length - 1} paints listed -> ${out}`);
} else if (has("--build")) {
  // Painted rows -> a settings table of pm/ contexts for --from.
  const text = readFileSync(opt("build"), "utf8").trim().split("\n");
  const [head, ...rows] = text.map((l) => l.split("\t"));
  const col = Object.fromEntries(head.map((h, i) => [h, i]));
  const at = (r, k) => r[col[k]];
  const ctxs = new Map();
  for (const r of rows) {
    if (at(r, "mode") === "flora-shortcut" || at(r, "changed") === "T") continue;
    const kind = at(r, "project") === "beamer" ? "slide" : "article";
    const name = `pm/${at(r, "pattern")}/${kind}/${at(r, "layout")}/${at(r, "backdrop")}/${at(r, "hero")}`;
    if (!ctxs.has(name)) ctxs.set(name, {});
    ctxs.get(name)[at(r, "key")] = at(r, "changed");
  }
  const names = [...ctxs.keys()];
  const out = opt("out", ".grunt-tmp/cells_settings.tsv");
  const lines = ["setting\t" + names.join("\t") + "\ts"];
  for (const k of KEYS) lines.push(k + "\t" + names.map((n) => ctxs.get(n)[k] ?? "?").join("\t") + "\t0");
  writeFileSync(out, lines.join("\n") + "\n");
  console.log(`pattern-cells: ${names.length} pm contexts -> ${out}`);
} else {
  console.error("pattern-cells: --list or --build <painted.tsv>");
  process.exit(2);
}
