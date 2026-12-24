// The mixer's URL: one table of the query keys, read on load and written
// back as the panel changes (Mixer.svelte). A key is written only where it
// differs from what the panel would hold without it, and a value the
// catalog or the panel's bounds do not know is ignored: a link is input.
//
// The state here is the panel's raw choices, the layout by name. A new
// choice in the panel goes into linkDefaults and the table;
// tests/link.mjs fails until it does.
import COLOURWAYS from "./colourways.json" with { type: "json" };
import { numericOk, patternGroups, BAND_DENSITIES, BAND_FLORAS, GROWTH_MODES, SLIDERS, STAGE_MODES } from "./state.js";
import { ARCHES, patternDefaults, patternFromQuery } from "./setup.js";

const inProject = (manifest, project) =>
  manifest.filter((p) => ((p.project ?? "article") === "beamer") === (project === "beamer"));

const partDefaults = (meta) => Object.fromEntries(meta.parts);
const wayPalette = (meta, way) => ({ ...partDefaults(meta), ...(way === "original" ? {} : meta.colourways[way]) });
const waySeed = (way) => (COLOURWAYS.find((c) => c.key === way) ?? COLOURWAYS[0]).seed;

// What the panel opens with for a project and a colourway.
export function linkDefaults(meta, manifest, project = "article", way = COLOURWAYS[0].key) {
  const mix = Object.fromEntries(meta.kinds.map(([k, , , d]) => [k, d]));
  // Visitors start on here, so the mixer shows them.
  for (const k of ["bee", "butterfly", "bird", "snail"]) mix[k] = 1;
  return {
    project,
    expression: "flora",
    layout: inProject(manifest, project)[0].layout,
    way,
    seed: waySeed(way),
    mix,
    ornaments: Object.fromEntries(meta.ornaments.flatMap((s) => s.kinds.map(([k, , d]) => [k, d]))),
    palette: wayPalette(meta, way),
    spin: 0,
    // A role nobody has picked stands at the colourway's own ("look").
    pattern: { name: "", ...patternDefaults(meta).defaults, roles: Object.fromEntries(meta.catalog.pattern_roles.map((r) => [r.key, "look"])) },
    band: { width: 12, flora: "vine", density: "dense" },
    stage: { mode: "off", width: 62.4, margin: 12 },
    growth: { mode: "off", duration: 8, fps: 20 },
    letters: { style: "engraved", arch: 20, ink: "black" },
    backdrop: "light",
    gilt: meta.catalog.gilt.default,
    giltenv: meta.catalog.gilt.env,
    giltlook: {},
  };
}

const at = (o, path) => path.split(".").reduce((x, k) => x[k], o);
const put = (o, path, v) => {
  const keys = path.split(".");
  at({ o }, ["o", ...keys.slice(0, -1)].join("."))[keys.at(-1)] = v;
};
const within = (v, min, max) => v.trim() !== "" && Number(v) >= min && Number(v) <= max;
const pairs = (str) => str.split(",").map((kv) => {
  const [k, ...v] = kv.split("=");
  return [k.trim(), v.join("=").trim()];
}).filter(([k, v]) => k && v);

// One value: `parse(text)` answers the value, or undefined to ignore it.
const one = (key, path, parse) => ({
  key,
  write: (s, base) => (at(s, path) === at(base, path) ? null : String(at(s, path))),
  read: (s, text) => { const v = parse(text, s); if (v !== undefined) put(s, path, v); },
});
const oneOf = (key, path, values) => ({ ...one(key, path, (t) => values.find((v) => String(v) === t)), path, values });
const field = (key, path, name) => one(key, path, (t) => (numericOk(name, t) ? Number(t) : undefined));
// A table of values, written as k=v,k=v: only the entries that differ.
const table = (key, path, parse) => ({
  key,
  write: (s, base) => Object.entries(at(s, path)).filter(([k, v]) => v !== at(base, path)[k])
    .map(([k, v]) => `${k}=${v}`).join(",") || null,
  read: (s, text) => {
    for (const [k, t] of pairs(text)) {
      const v = parse(k, t);
      if (v !== undefined) at(s, path)[k] = v;
    }
  },
});
const weights = (key, path, bounds, known) => table(key, path, (k, t) => {
  const b = bounds(k);
  return known(k) && within(t, b.min, b.max) ? Number(t) : undefined;
});

// In reading order: the project decides the layouts, the colourway the
// inks and seed the later keys change.
export function linkTable(meta, manifest) {
  const pat = patternDefaults(meta);
  const names = [...meta.catalog.patterns.map((p) => p.name), ...patternGroups(meta.catalog.patterns).map(([t]) => t)];
  const inks = [...meta.catalog.inks, ...meta.catalog.ink_groups.map((g) => g.name), "look", "random"];
  const kinds = new Set(meta.kinds.map((k) => k[0]));
  const orns = new Set(meta.ornaments.flatMap((s) => s.kinds.map((k) => k[0])));
  const gilt = meta.catalog.gilt;
  return [
    { ...oneOf("project", "project", ["article", "book", "beamer"]), write: (s) => (s.project === "article" ? null : s.project) },
    {
      key: "way",
      write: (s) => (s.way === COLOURWAYS[0].key ? null : s.way),
      read: (s, way) => {
        if (way !== "original" && !Object.hasOwn(meta.colourways, way)) return;
        Object.assign(s, { way, palette: wayPalette(meta, way), seed: waySeed(way) });
      },
    },
    one("layout", "layout", (t, s) => inProject(manifest, s.project).find((p) => p.layout === t)?.layout),
    {
      // Without the key, a named pattern means Geometry.
      key: "expression",
      write: (s) => (s.expression === (s.pattern.name ? "geometry" : "flora") ? null : s.expression),
      read: (s, t) => { if (t === "flora" || t === "geometry") s.expression = t; },
    },
    {
      key: "pattern",
      write: (s) => s.pattern.name || null,
      // An unknown name opens on Flora.
      read: (s, t) => { if (names.includes(t)) s.pattern.name = t; else s.expression = "flora"; },
    },
    // The pattern's keys and roles are checked by patternFromQuery.
    ...pat.keys.map((k) => one(k, `pattern.${k}`, (t) => patternFromQuery(new URLSearchParams({ [k]: t }), meta)[k])),
    {
      ...table("patternpalette", "pattern.roles"),
      read: (s, t) => Object.assign(s.pattern.roles, patternFromQuery(new URLSearchParams({ patternpalette: t }), meta).roles),
    },
    field("seed", "seed", "seed"),
    weights("mix", "mix", (k) => (k === "density" ? SLIDERS.density : SLIDERS.mix), (k) => kinds.has(k)),
    weights("ornaments", "ornaments", () => SLIDERS.ornament, (k) => orns.has(k)),
    table("palette", "palette", (k, v) => (meta.parts.some((p) => p[0] === k) && inks.includes(v) ? v : undefined)),
    one("spin", "spin", (t) => (/^\d{1,6}$/.test(t) ? Number(t) : undefined)),
    field("perimeterwidth", "band.width", "perimeterWidth"),
    oneOf("perimeterflora", "band.flora", BAND_FLORAS),
    oneOf("perimeterdensity", "band.density", BAND_DENSITIES),
    oneOf("stage", "stage.mode", STAGE_MODES.map(([k]) => k)),
    field("stagewidth", "stage.width", "stageWidth"),
    field("stagemargin", "stage.margin", "stageMargin"),
    oneOf("growth", "growth.mode", GROWTH_MODES.map(([k]) => k)),
    field("growthduration", "growth.duration", "growthDuration"),
    field("growthfps", "growth.fps", "growthFps"),
    oneOf("letterstyle", "letters.style", meta.catalog.letters.styles.map((x) => x.name)),
    oneOf("letterarch", "letters.arch", ARCHES.map(([deg]) => deg)),
    oneOf("letterink", "letters.ink", ["black", ...meta.catalog.inks]),
    oneOf("backdrop", "backdrop", ["light", "dark"]),
    oneOf("gilt", "gilt", gilt.modes),
    oneOf("giltenv", "giltenv", gilt.looks.map((l) => l.name)),
    table("giltlook", "giltlook", (k, t) => {
      const spec = gilt.keys.find((x) => x.key === k);
      return spec && within(t, spec.min, spec.max) ? Number(t) : undefined;
    }),
  ];
}

// The panel's state for a query.
export function readLink(query, meta, manifest) {
  const rows = linkTable(meta, manifest);
  let s = linkDefaults(meta, manifest);
  s.expression = null;
  for (const row of rows) {
    const text = query.get(row.key);
    if (text === null || text === "") continue;
    row.read(s, text);
    // The project's own first layout, unless the link names one.
    if (row.key === "project") s.layout = linkDefaults(meta, manifest, s.project).layout;
  }
  s.expression ??= s.pattern.name ? "geometry" : "flora";
  if (s.expression === "geometry" && !s.pattern.name) s.pattern.name = "kikko";
  return s;
}

// `search` with the table's keys set to the state; other keys (?renderer=)
// are kept.
export function writeLink(search, state, meta, manifest) {
  const query = new URLSearchParams(search);
  const base = linkDefaults(meta, manifest, state.project, state.way);
  for (const row of linkTable(meta, manifest)) {
    const text = row.write(state, base);
    if (text === null) query.delete(row.key);
    else query.set(row.key, text);
  }
  // = , : need no escaping in a query, and a link reads better without.
  const out = query.toString().replace(/%3D/g, "=").replace(/%2C/g, ",").replace(/%3A/g, ":");
  return out && `?${out}`;
}
