// The mixer's URL (src/lib/link.js): every choice of the panel survives
// state -> URL -> state, a link's invalid values are ignored, and the
// links in use open as before.
//
//   node site/tests/link.mjs
//
// It runs in `just test-site`.
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { linkDefaults, linkTable, readLink, writeLink } from "../src/lib/link.js";
import { setupLine } from "../src/lib/setup.js";
import { BAND_DENSITIES, BAND_FLORAS, effectiveState } from "../src/lib/state.js";

const SITE = join(dirname(fileURLToPath(import.meta.url)), "..");
const json = (f) => JSON.parse(readFileSync(join(SITE, "public/bake", f), "utf8"));
const catalog = json("catalog.json");
const manifest = json("manifest.json");
const meta = {
  kinds: catalog.mix.flatMap((g) => g.kinds.map((k) => [k.key, k.label, k.about, k.default])),
  ornaments: catalog.ornaments.map((s) => ({ kinds: s.kinds.map((k) => [k.key, k.label, k.default]) })),
  parts: catalog.parts.map((p) => [p.key, p.default]),
  colourways: Object.fromEntries(catalog.colourways.map((c) => [c.name, c.inks])),
  catalog,
};

let failures = 0;
const check = (c, m) => { if (!c) { failures++; console.error("FAIL: " + m); } };
const read = (q) => readLink(new URLSearchParams(q), meta, manifest);
const write = (s, search = "") => writeLink(search, s, meta, manifest);

check(write(linkDefaults(meta, manifest)) === "", `the opening state writes ${write(linkDefaults(meta, manifest))}`);
check(isDeepStrictEqual(read(""), linkDefaults(meta, manifest)), "an empty query is not the opening state");

// A value other than the default for every leaf of the state. A new choice
// in linkDefaults has none here and fails until it gets one.
const patternSample = (k) => {
  const row = catalog.settings.find((x) => x.key === k).values;
  const def = linkDefaults(meta, manifest).pattern[k];
  if (/^[\d.]+ to [\d.]+$/.test(row)) return Number(row.match(/[\d.]+/g)[1]);
  return row.split(",").map((v) => v.trim()).find((v) => v && v !== String(def));
};
const samples = {
  project: "book", expression: "geometry", layout: "wreath", way: "summer", seed: 4711, spin: 3, backdrop: "dark",
  gilt: "vector", giltenv: "mirror",
  "pattern.name": "asanoha", "band.width": 20, "band.flora": "corners", "band.density": "sparse",
  "stage.mode": "left", "stage.width": 50.5, "stage.margin": 20,
  "growth.mode": "timed", "growth.duration": 12.5, "growth.fps": 30,
  "letters.style": "outline", "letters.arch": 40, "letters.ink": "kon-peki",
};
const sample = (path) => {
  const [head, k] = path.split(".");
  if (path in samples) return samples[path];
  if (head === "mix") return k === "density" ? 1.7 : 2.75;
  if (head === "ornaments") return 4.5;
  if (head === "palette") return linkDefaults(meta, manifest).palette[k] === "momiji" ? "teal" : "momiji";
  if (path.startsWith("pattern.roles.")) return "momiji";
  if (head === "pattern") return patternSample(k);
  return undefined;
};
const paths = (o, at = []) => Object.entries(o).flatMap(([k, v]) =>
  (v && typeof v === "object" ? paths(v, [...at, k]) : [[...at, k]]));
const with_ = (s, path, v) => {
  const out = structuredClone(s);
  path.slice(0, -1).reduce((x, k) => x[k], out)[path.at(-1)] = v;
  return out;
};

// The gilt look's keys have no default entry in the state; each is a leaf.
const leaves = [...paths(linkDefaults(meta, manifest)), ...catalog.gilt.keys.map((k) => ["giltlook", k.key])];
let all = structuredClone(linkDefaults(meta, manifest));
for (const path of leaves) {
  const name = path.join(".");
  const v = path[0] === "giltlook" ? catalog.gilt.keys.find((k) => k.key === path[1]).max : sample(name);
  if (v === undefined) { check(false, `no sample value for ${name}: add one, and a row to linkTable`); continue; }
  const s = with_(linkDefaults(meta, manifest), path, v);
  // A choice that moves its companions, as the panel would.
  if (name === "way") { const w = read(`way=${v}`); Object.assign(s, { palette: w.palette, seed: w.seed }); }
  if (name === "pattern.name") s.expression = "geometry";
  if (name === "expression") s.pattern.name = "kikko";
  if (name === "project") s.layout = linkDefaults(meta, manifest, v).layout;
  const q = write(s);
  check(q !== "" && isDeepStrictEqual(read(q), s), `${name}=${v} does not survive the round trip (${q})`);
  all = with_(all, path, v);
}
// And all at once, on each project. Flora with a pattern kept aside is the
// one case where `expression` is written.
all.expression = "flora";
for (const project of ["article", "book", "beamer"]) {
  all.project = project;
  const q = write(all);
  check(isDeepStrictEqual(read(q), all), `the whole state does not survive on ${project} (${q})`);
}
check(linkTable(meta, manifest).every((r) => write(all).includes(`${r.key}=`)), "a table row writes nothing for the whole state");

// A choice the panel holds but linkDefaults does not is missed above, so the
// panel's own $state is read too: these are not choices. Each choice must
// also be taken from the link and written from the panel, under its own
// name (the layout, an index there, apart).
const NOT_LINKED = new Set(["linked", "meta", "allPages", "status", "busy", "loading", "progress", "copied"]);
const mixer = readFileSync(join(SITE, "src/lib/Mixer.svelte"), "utf8");
const held = [...mixer.matchAll(/let (\w+) = \$state(?:\.raw)?\(/g)].map((m) => m[1]);
const choices = Object.keys(linkDefaults(meta, manifest));
for (const name of held)
  check(NOT_LINKED.has(name) || choices.includes(name), `the panel's ${name} is not in linkDefaults`);
check(held.length > NOT_LINKED.size, "the panel's $state was not found");
const names = (re) => (mixer.match(re)?.[1] ?? "").split(",").map((x) => x.trim()).filter(Boolean);
const taken = names(/\(\{([^}]*)\} = link\);/);
const written = names(/\$state\.snapshot\(\{([^}]*)\}\), meta, allPages\)/);
check(/layout = pages\.findIndex\(\(p\) => p\.layout === link\.layout\)/.test(mixer), "the panel does not take the link's layout");
for (const name of choices) {
  if (name === "layout") check(written.includes("layout: pages[layout].layout"), "the panel does not write its layout");
  else {
    check(taken.includes(name), `the panel does not take the link's ${name}`);
    check(written.includes(name), `the panel does not write its ${name}`);
  }
}

// Every value of the listed choices, and the engine's band lists among them.
for (const row of linkTable(meta, manifest).filter((r) => r.values)) {
  for (const v of row.values) {
    const got = read(`${row.key}=${v}`);
    check(row.path.split(".").reduce((x, k) => x[k], got) === v && isDeepStrictEqual(read(write(got)), got), `${row.key}=${v} does not survive the round trip`);
  }
}
for (const [key, list] of [["perimeterflora", BAND_FLORAS], ["perimeterdensity", BAND_DENSITIES]]) {
  const engine = catalog.settings.find((x) => x.key === key).values.split(",").map((v) => v.trim());
  check(isDeepStrictEqual(list, engine), `${key}: the panel offers ${list}, the engine takes ${engine}`);
}

// Every listed value of the colourways, patterns and groups.
for (const c of catalog.colourways) check(read(`way=${c.name}`).way === c.name, `way=${c.name} is not read`);
for (const p of catalog.patterns) check(read(`pattern=${p.name}`).pattern.name === p.name, `pattern=${p.name} is not read`);

// Invalid and unknown values leave the opening state.
for (const q of ["project=memo", "way=nonesuch", "way=__proto__", "way=toString", "layout=nonesuch", "expression=x",
  "seed=0", "seed=1e9", "seed=abc", "seed=1.5", "seed=%20", "mix=rose", "mix=nonesuch=1", "mix=__proto__=1,constructor=2",
  "mix=density=9", "ornaments=moon=6", "ornaments=moon=-1", "palette=hero=nonesuch", "palette=nope=momiji",
  "spin=-1", "perimeterwidth=3", "perimeterflora=x", "stage=up", "stagewidth=101", "stagemargin=0", "growth=on",
  "growthfps=1.5", "letterstyle=x", "letterarch=33", "letterink=x", "backdrop=x", "gilt=x", "giltenv=x",
  "giltlook=bogus=1,grain=99", "giltlook=grain=",
  "pattern=&patternpalette=band=gold:9", "patternpalette=band=momiji:", "patternpalette=band=momiji:..:..",
  "patternpalette=band=gold:9.9.9", "patternpalette=band=paper:0.5", "patternpalette=band=look:0.5",
  "patternpalette=band=momiji:2", "patternpalette=band=momiji:0.5:", "patternpalette=band=none", "edge=nonesuch", "scale=99", "patternpalette=band=nonsense,foo=gold",
  "nonesuch=1", "%=%&&=", "seed="]) {
  let got;
  try { got = read(q); } catch (e) { check(false, `?${q} throws: ${e.message}`); continue; }
  check(isDeepStrictEqual(got, linkDefaults(meta, manifest)), `?${q} changes the state`);
}

// Every value a link can carry, at its bounds, is one the engine takes in
// the line it gives.
const queries = [""];
for (const c of catalog.colourways) queries.push(`way=${c.name}`);
for (const p of catalog.patterns) queries.push(`pattern=${p.name}`);
for (const k of catalog.pattern_keys.map((x) => x.key)) {
  const row = catalog.settings.find((x) => x.key === k).values;
  const values = /^[\d.]+ to [\d.]+$/.test(row) ? row.match(/[\d.]+/g) : row.split(",").map((v) => v.trim()).filter(Boolean);
  for (const p of catalog.patterns) for (const v of values) queries.push(`pattern=${p.name}&hero=rosette&${k}=${v}`);
}
const inkNames = [...catalog.inks, ...catalog.ink_groups.map((g) => g.name)];
for (const role of catalog.pattern_roles) {
  for (const v of [...inkNames, "paper", "gold", "none", "momiji:0", "momiji:1", "momiji:.5:1", "momiji::0", "blue:1e-1"])
    queries.push(`pattern=kikko&patternpalette=${role.key}=${v}`);
}
for (const part of catalog.parts) for (const v of [...inkNames, "look", "random"]) queries.push(`palette=${part.key}=${v}&spin=999999`);
for (const k of meta.kinds.map((x) => x[0])) for (const v of k === "density" ? [0.2, 2] : [0, 3]) queries.push(`mix=${k}=${v}`);
for (const s of catalog.ornaments) for (const k of s.kinds) queries.push(`ornaments=${k.key}=0`, `ornaments=${k.key}=5`);
for (const env of catalog.gilt.looks.map((l) => l.name)) {
  for (const k of catalog.gilt.keys) queries.push(`giltenv=${env}&giltlook=${k.key}=${k.min}`, `giltenv=${env}&giltlook=${k.key}=${k.max}`);
}
queries.push("giltlook=window_foot=0.5,window_top=0.2", "giltlook=window_foot=0.3,window_top=0.3", "seed=1", "seed=99999",
  "layout=perimeter&perimeterwidth=4&perimeterflora=corners&perimeterdensity=sparse", "layout=perimeter&perimeterwidth=40");
// The theme's own keys (beamer-floral) are not the engine's.
const engineLine = (q) => setupLine(effectiveState(read(q), meta), meta)
  .replace(/^\\florasetup\{(.*)\}$/, "$1").replace(/, (growth|stage)[a-z ]*=[^,}]*/g, "");
const refused = execFileSync("texlua", [join("site", "tests", "link_parse.lua")], {
  cwd: join(SITE, ".."), input: queries.map(engineLine).join("\n") + "\n", encoding: "utf8", timeout: 60000,
}).trim().split("\n").filter(Boolean);
check(refused.length === 0, `the engine refuses ${refused.length} of ${queries.length} lines:\n${refused.slice(0, 15).join("\n")}`);

// The links in use.
check(read("way=summer").seed === 83 && read("way=summer").way === "summer", "?way=summer does not open summer");
check(read("layout=wreath").layout === "wreath", "?layout=wreath does not open the wreath");
check(read("project=beamer").project === "beamer", "?project=beamer does not open Beamer");
check(read("pattern=truchet").expression === "geometry", "?pattern=truchet does not open Geometry");
check(read("expression=geometry&pattern=nonesuch").expression === "flora", "an unknown ?pattern= does not open on Flora");
check(read("expression=geometry").pattern.name === "kikko", "Geometry with no pattern does not open on kikko");
check(read("expression=flora&pattern=kikko").expression === "flora", "Flora does not keep its pattern aside");
check(write(read("way=summer")) === "?way=summer", `?way=summer is rewritten as ${write(read("way=summer"))}`);
check(write(read("way=ember&seed=abc"), "?way=ember&seed=abc&renderer=canvas2d") === "?renderer=canvas2d", "defaults and invalid values are not dropped, or another key is");

if (failures) { console.error(`link: ${failures} failure(s)`); process.exit(1); }
console.log(`link: ok (${leaves.length} choices)`);
