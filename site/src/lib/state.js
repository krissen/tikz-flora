// The mixer's effective state: the one place that decides what page the
// panel, the \florasetup line and the worker job are talking about. The
// raw choices (the panel's variables) are retained as chosen, so switching
// back restores them; everything downstream — shows() (visibility.js), the
// setup line (setup.js) and the worker job — reads only the effective
// state this module derives from them, never the raw choices.
//
// The effective page is the pattern named in Geometry (Geometry always
// has one: entering it with none named falls back to kikko, so a state
// where none is named yet — the catalog not yet loaded, say — still
// paints a pattern page, never a flora fill), and flora in Flora, where
// the named pattern is retained in the raw choices but not active. The
// painted layout counts the stage (a staged Beamer page is painted as
// its stage's side layout); the line itself keeps the theme's layout
// plus its stage keys.
import { shows } from "./visibility.js";

// The title-page layouts: lettered whole pages, exempt from the stage.
export const TITLE_PAGE_LAYOUTS = new Set(["flank", "wreath", "bouquet", "scrollwork"]);

// The panel's number fields and their bounds, in one table: the field
// handlers in Mixer.svelte and the tests read it, so what a field shows
// is always what the line writes. Bounds come from the rules'
// owners: the seed is a number in the engine (settings.lua's seed
// define; the panel's input bounds 1..99999 stand), growth duration is
// positive and finite and growth fps an integer 1..60 (the theme's
// defines, beamer-floral.lua), stage width and margin are positive
// lengths there (its stage_dimension; the panel's maxima stand). The
// perimeter width is a slider and cannot be emptied; its bounds are
// the slider's.
export const NUMERIC_FIELDS = {
  seed: { min: 1, max: 99999, integer: true },
  stageWidth: { min: 1, max: 100, integer: false },
  stageMargin: { min: 1, max: 40, integer: false },
  growthDuration: { min: 1, max: 60, integer: false },
  growthFps: { min: 1, max: 60, integer: true },
  perimeterWidth: { min: 4, max: 40, integer: true },
};

// The choices the panel's buttons and the link share. The band's two are
// band.lua's FLORAS and DENSITIES; stage and growth are the theme's.
export const BAND_FLORAS = ["vine", "pinwheel", "corners"];
export const BAND_DENSITIES = ["dense", "open", "sparse"];
export const STAGE_MODES = [["off", "Off"], ["right", "Right"], ["left", "Left"]];
export const GROWTH_MODES = [["off", "Off"], ["overlays", "Overlays"], ["timed", "Timed"]];

// The bounds of the weight sliders, for the panel and the link.
export const SLIDERS = {
  density: { min: 0.2, max: 2 },
  mix: { min: 0, max: 3 },
  ornament: { min: 0, max: 5 },
};

// `v` as a number-field entry stands if it is finite, inside the
// field's bounds, and whole where the field takes no fraction.
export function numericOk(field, v) {
  const spec = NUMERIC_FIELDS[field];
  if (!spec || v === null || v === undefined || String(v).trim() === "") return false;
  const n = Number(v);
  if (!Number.isFinite(n) || n < spec.min || n > spec.max) return false;
  return !spec.integer || Number.isInteger(n);
}

const partDefaults = (meta) => meta?.parts
  ? Object.fromEntries(meta.parts.map((p) => Array.isArray(p) ? [p[0], p[1]] : [p.key, p.default]))
  : {};
const kindDefaults = (meta) => meta?.kinds
  ? Object.fromEntries(meta.kinds.map((k) => [k[0], k[3]]))
  : {};
const ornDefaults = (meta) => meta?.ornaments
  ? Object.fromEntries(meta.ornaments.flatMap((s) => s.kinds.map((k) => Array.isArray(k) ? [k[0], k[2]] : [k.key, k.default])))
  : {};

// The palette parts a pattern page carries: the chosen colourway's inks
// (the package's own for "original", which colourParts then writes as no
// colourway part at all). The flora palette choices stay in the raw
// state, unwritten and unpainted, while a pattern fills the page.
const wayInks = (meta, way) => ({
  ...partDefaults(meta),
  ...(way && way !== "original" ? (meta?.colourways?.[way] ?? {}) : {}),
});

const catalogPatterns = (meta) => meta?.catalog?.patterns ?? meta?.patterns ?? [];

// The groups (tags shared by two or more patterns), with their members.
// An opt-in pattern is picked by its own name or the symbol group only
// (patterns.lua), so other groups neither list nor count it.
export function patternGroups(patterns) {
  const by = {};
  for (const p of patterns) for (const t of p.tags) if (!p.opt_in || t === "symbol") (by[t] ??= []).push(p.name);
  return Object.entries(by).filter(([t, m]) => m.length > 1 && !patterns.some((p) => p.name === t)).sort(([a], [b]) => a.localeCompare(b));
}

// The pattern and group members a name can pick (the Mixer's own listing:
// an opt-in pattern belongs to its own name and to symbol only).
const membersOf = (name, meta) => catalogPatterns(meta).filter(
  (p) => p.name === name || (p.tags?.includes(name) && (!p.opt_in || name === "symbol")));

// The pattern settings the catalog describes, `Settings.PATTERN`'s keys in
// catalog order: `keys`; each key's `defaults` value; `choices`, the values
// of a key that lists them (edge, hero, outer); and `range`, `[min, max]`,
// for a key that takes a number (scale, 1 being a pattern's own size).
export function patternDefaults(meta) {
  const keys = (meta?.catalog?.pattern_keys ?? []).map((k) => k.key);
  const defaults = Object.fromEntries((meta?.catalog?.pattern_keys ?? []).map((k) => [k.key, k.default]));
  const choices = {}, range = {};
  for (const k of keys) {
    const row = meta.catalog.settings.find((x) => x.key === k)?.values ?? "";
    if (/^[\d.]+ to [\d.]+$/.test(row)) range[k] = row.match(/[\d.]+/g).map(Number);
    else choices[k] = row.split(",").map((v) => v.trim()).filter(Boolean);
  }
  return { keys, defaults, choices, range };
}

// The finishes the mixer offers for a pattern or group `name`: those every
// pattern the name can pick takes (catalog.patterns[].finishes; lacquer
// only on the patterns that name it). With no pattern chosen every finish
// is offered (the controls are off).
export function finishesFor(name, choices, meta) {
  const members = membersOf(name, meta);
  if (members.length === 0) return choices;
  return choices.filter((v) => members.every((p) => !p.finishes || p.finishes.includes(v)));
}

// The glint values a pattern can use (catalog patterns[].glint, from the
// touches module's gates): a mode is offered where some pattern the name
// can pick takes it, as finishesFor.
export function glintFor(name, choices, meta) {
  const members = membersOf(name, meta);
  if (members.length === 0) return choices;
  const allowed = new Set(members.flatMap((p) => p.glint ?? []));
  return choices.filter((v) => v === "off" || allowed.has(v));
}

// The effective state for the raw mixer choices `raw` (project, expression,
// layout, backdrop, pattern, seed, mix, ornaments, palette, spin, gilt,
// giltenv, giltlook, band, stage, growth, way), with `meta` the worker's
// meta (or a test's stand-in for it) when available.
export function effectiveState(raw = {}, meta = null) {
  const project = raw.project ?? "article";
  const expression = raw.expression ?? "flora";
  const layout = raw.layout ?? "left";
  const backdrop = raw.backdrop ?? "light";
  const stage = { mode: "off", ...(raw.stage ?? {}) };
  const titleLayout = TITLE_PAGE_LAYOUTS.has(layout) || layout === "title";
  const staged = project === "beamer" && !!stage.mode && stage.mode !== "off" && !titleLayout;
  const paintedLayout = staged ? stage.mode : layout;

  const rawPattern = raw.pattern ?? {};
  const patternName = expression === "geometry" ? (rawPattern.name || "kikko") : "";
  const isPattern = patternName !== "";
  const pageFlora = !isPattern;

  const way = raw.way ?? "original";
  const palette = pageFlora ? { ...(raw.palette ?? {}) } : { ...wayInks(meta, way) };
  const randomInk = Object.values(palette).includes("random");

  const ctx = {
    project, expression, layout: paintedLayout, backdrop,
    pattern: {
      name: patternName,
      hero: isPattern ? (rawPattern.hero ?? "none") : "none",
      edge: isPattern ? (rawPattern.edge ?? "dissolve") : "dissolve",
    },
    randomInk,
  };
  const data = { patterns: catalogPatterns(meta) };

  // The pattern keys that apply on this page: the ones shows() keeps for
  // the active pattern, and for the pattern-dependent choices (finish,
  // glint) a value the pattern is offered — a finish or glint left over
  // from another pattern is neither written nor painted here, though the
  // raw choice remains for when the user switches back.
  const pat = patternDefaults(meta);
  const offered = { ...pat.choices };
  if (offered.finish) offered.finish = finishesFor(patternName, offered.finish, meta);
  if (offered.glint) offered.glint = glintFor(patternName, offered.glint, meta);
  const keys = pat.keys.length ? pat.keys : Object.keys(rawPattern).filter((k) => k !== "name" && k !== "roles");
  const pattern = { name: patternName, roles: isPattern ? { ...(rawPattern.roles ?? {}) } : {} };
  if (isPattern) {
    for (const k of keys) {
      const v = rawPattern[k];
      if (v === undefined) continue;
      if (!shows(k, ctx, data)) continue;
      if (offered[k] && !offered[k].includes(String(v)) && String(v) !== String(pat.defaults[k])) continue;
      pattern[k] = v;
    }
  }

  // Flora's tables on a pattern page fall back to their defaults: the
  // pattern branch paints none of them. Density is the exception: on a
  // pattern page it is the distance-to-text setting the field reads.
  const rawMix = raw.mix ?? {};
  const mix = pageFlora ? { ...rawMix } : { ...kindDefaults(meta), density: rawMix.density ?? kindDefaults(meta).density ?? 1 };
  const ornaments = pageFlora ? { ...(raw.ornaments ?? {}) } : { ...ornDefaults(meta) };

  const rawBand = raw.band ?? {};
  const band = paintedLayout !== "perimeter"
    ? { width: 12, flora: "vine", density: "dense" }
    : {
      width: rawBand.width ?? 12,
      flora: pageFlora ? (rawBand.flora ?? "vine") : "vine",
      density: pageFlora ? (rawBand.density ?? "dense") : "dense",
    };

  const giltDefault = meta?.catalog?.gilt?.default ?? "raster";
  const envDefault = meta?.catalog?.gilt?.env ?? "studio";
  const gilt = pageFlora ? (raw.gilt ?? giltDefault) : giltDefault;
  const giltenv = pageFlora ? (raw.giltenv ?? envDefault) : envDefault;
  // Gilt look keys the catalog does not list for the look in use, values
  // outside their ranges, and a window foot not below its top
  // (gilt_look.lua) are dropped here (a link can carry them): written to the
  // line or the job they would fail in the engine's own parser.
  const giltKeys = meta?.catalog?.gilt?.keys;
  const giltlook = {};
  if (pageFlora) {
    for (const [k, v] of Object.entries(raw.giltlook ?? {})) {
      const spec = giltKeys?.find((x) => x.key === k);
      if (giltKeys && (!spec || (spec.look && spec.look !== giltenv) || !Number.isFinite(Number(v)) || Number(v) < spec.min || Number(v) > spec.max)) continue;
      giltlook[k] = v;
    }
    const window = (k) => Number(giltlook[k] ?? giltKeys?.find((x) => x.key === k)?.defaults[giltenv]);
    if (giltenv === "studio" && window("window_foot") >= window("window_top")) {
      delete giltlook.window_foot;
      delete giltlook.window_top;
    }
  }
  // An emptied or nonsense seed never reaches the line as null: the
  // panel keeps its last valid value (the number-field handlers), and
  // this fallback covers any other path into the state.
  const seed = numericOk("seed", raw.seed) ? Number(raw.seed) : 11;

  return {
    project, expression, layout, paintedLayout, backdrop, staged, titleLayout,
    patternName, isPattern, pageFlora, pattern,
    seed, mix, ornaments, palette,
    spin: randomInk ? (raw.spin ?? 0) : 0,
    gilt, giltenv, giltlook, band, way,
    stage, growth: raw.growth ? { ...raw.growth } : (raw.growth ?? null),
    ctx, randomInk,
    // Setting every palette part to a random ink changes the painted
    // page only where the palette itself paints (a flora page).
    randomiseHasEffect: pageFlora,
  };
}
