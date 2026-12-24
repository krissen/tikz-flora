import { TITLE_PAGE_LAYOUTS, patternDefaults, finishesFor, glintFor } from "./state.js";

export { patternDefaults, finishesFor, glintFor };

// The \florasetup line for the mixer's effective state (state.js): only
// what differs from the defaults, so it reads like something a person
// would write, and only what applies on the painted page — a flora page
// carries the flora settings, a pattern page the pattern's, whichever
// expression the panel is showing. The line keeps the theme's layout
// plus its stage keys, where the job paints the staged layout. Growth
// is the beamer-floral theme's own key (its growth.md), written only
// for Beamer.
export function setupLine(state, meta) {
  const { layout, paintedLayout = layout, seed, mix = {}, ornaments = {}, palette = {}, spin = 0, gilt, giltenv, giltlook = {}, backdrop, pattern = {}, way = "original", project = "article", pageFlora = true, isPattern = false, growth = null, band = {}, stage = null, titleLayout = TITLE_PAGE_LAYOUTS.has(layout) || layout === "title" } = state ?? {};
  const parts = [`layout=${layout}`, `seed=${seed}`];
  const defaults = Object.fromEntries(meta.kinds.map(([k, , , d]) => [k, d]));
  const changed = Object.entries(mix).filter(([k, v]) => k !== "density" && v !== defaults[k]);
  if (mix.density !== undefined && mix.density !== defaults.density) parts.push(`density=${mix.density}`);
  if (pageFlora && changed.length) parts.push(`mix={${changed.map(([k, v]) => `${k}=${v}`).join(", ")}}`);
  const ornDefaults = Object.fromEntries((meta.ornaments ?? []).flatMap((s) => s.kinds.map(([k, , d]) => [k, d])));
  const orn = Object.entries(ornaments).filter(([k, v]) => v !== ornDefaults[k]);
  if (pageFlora && orn.length) parts.push(`ornaments={${orn.map(([k, v]) => `${k}=${v}`).join(", ")}}`);
  parts.push(...colourParts(palette, meta, way, pattern.roles ?? {}));
  if (spin && Object.values(palette).includes("random")) parts.push(`spin=${spin}`);
  const g = meta.catalog?.gilt;
  if (pageFlora && g && gilt && gilt !== g.default) parts.push(`gilt=${gilt}`);
  if (pageFlora && g && gilt !== "vector") {
    if (giltenv && giltenv !== g.env) parts.push(`giltenv=${giltenv}`);
    const look = Object.entries(giltlook);
    if (look.length) parts.push(`giltlook={${look.map(([k, v]) => `${k}=${v}`).join(", ")}}`);
  }
  if (isPattern) parts.push(...patternParts(pattern, meta));
  // Growth (beamer-floral, not the engine): off writes nothing; timed also
  // carries its duration and frame rate when they are set to a positive
  // number. An emptied field reads back as null, 0 or negative here and
  // writes nothing, like the theme's own positive lengths require.
  const positive = (v) => v !== null && v !== undefined && v !== "" && Number.isFinite(Number(v)) && Number(v) > 0;
  if (project === "beamer" && growth && growth.mode && growth.mode !== "off") {
    parts.push(`growth=${growth.mode}`);
    if (growth.mode === "timed") {
      if (positive(growth.duration)) parts.push(`growth duration=${growth.duration}`);
      if (positive(growth.fps)) parts.push(`growth fps=${growth.fps}`);
    }
  }
  // The theme's stage (beamer-floral, like growth): Beamer only, and only
  // what differs from its defaults (0.39 paperwidth = 62.4mm on 16:9, 12mm).
  // A title layout stages nothing (the theme stages no title page) and
  // its stage controls are hidden, so the line writes no stage there:
  // the line describes the page shown.
  if (project === "beamer" && !titleLayout && stage && stage.mode && stage.mode !== "off") {
    parts.push(`stage=${stage.mode}`);
    if (positive(stage.width) && Number(stage.width) !== 62.4) parts.push(`stage width=${stage.width}mm`);
    if (positive(stage.margin) && Number(stage.margin) !== 12) parts.push(`stage margin=${stage.margin}mm`);
  }
  // The perimeter band's keys, on the painted perimeter layout only
  // (a staged perimeter page is painted as its side, bandless): the
  // width on either kind of page, the flora form and its density on a
  // flora page.
  if (paintedLayout === "perimeter") {
    if (band.width !== undefined && band.width !== 12) parts.push(`perimeterwidth=${band.width}`);
    if (pageFlora) {
      if (band.flora && band.flora !== "vine") parts.push(`perimeterflora=${band.flora}`);
      if (band.density && band.density !== "dense") parts.push(`perimeterdensity=${band.density}`);
    }
  }
  if (backdrop && backdrop !== "light") parts.push(`backdrop=${backdrop}`);
  return `\\florasetup{${parts.join(", ")}}`;
}

// The colour parts of the \florasetup line for a mixer palette and its
// pattern roles: the colourway chosen, by name (it is state, not guessed from
// the inks, and it stays when an ink or role is changed), then only the
// palette parts and roles that differ from it. original names no colourway,
// only what differs from the package's own. The worker's preview parses
// these same parts (settings.lua's pattern_preview), so a colourway's pattern
// roles reach the preview as they reach the downloaded document.
export function colourParts(palette, meta, way = "original", roles = {}) {
  const partDefaults = Object.fromEntries(meta.parts);
  const named = way && way !== "original" ? way : null;
  const wayInks = { ...partDefaults, ...(named ? meta.colourways[named] : {}) };
  const pal = Object.entries(palette).filter(([k, v]) => v !== wayInks[k]);
  const parts = [];
  if (named) parts.push(`colourway=${named}`);
  if (pal.length) parts.push(`palette={${pal.map(([k, v]) => `${k}=${v}`).join(", ")}}`);
  const wayRoles = meta.catalog?.colourways?.find((c) => c.name === (named ?? "original"))?.pattern ?? {};
  // "look" is the picker's untouched value: the colourway's own role.
  // "random" is never written for a role: the engine takes no random
  // ink in patternpalette, so a stray one would only break the line.
  const rl = Object.entries(roles).filter(([k, v]) => v !== "look" && v !== "random" && v !== wayRoles[k]);
  if (rl.length) parts.push(`patternpalette={${rl.map(([k, v]) => `${k}=${v}`).join(", ")}}`);
  return parts;
}

// The pattern keys of a mixer state, `{ name, edge, hero, outer, scale }`: a
// pattern (or group) name, and the catalog's pattern keys (settings.lua's
// Settings.PATTERN, as catalog.pattern_keys), written only when they differ
// from their defaults. Flora, with no name, has none. Going through the
// catalog's list, a new pattern key reaches the line without being named here.
export function patternParts(state = {}, meta) {
  if (!state.name) return [];
  const s = patternDefaults(meta);
  const parts = [`pattern=${state.name}`];
  for (const k of s.keys) if (state[k] !== undefined && state[k] !== s.defaults[k]) parts.push(`${k}=${state[k]}`);
  return parts;
}

// The worker job for the effective state (state.js), minus what only the
// Mixer knows (the baked spec text, the page number, the picture width):
// the painted layout, and the same pattern and colour parts the setup
// line writes, so the preview paints what the line downloads. Keys the
// effective state dropped are absent here too.
export function jobFromState(state, meta) {
  return {
    layout: state.paintedLayout ?? state.layout,
    seed: state.seed,
    mix: state.mix ?? {},
    ornaments: state.ornaments ?? {},
    palette: state.palette ?? {},
    spin: state.spin ?? 0,
    gilt: state.gilt ?? "raster",
    giltenv: state.giltenv ?? "studio",
    giltlook: Object.entries(state.giltlook ?? {}).map(([k, v]) => `${k}=${v}`).join(", "),
    backdrop: state.backdrop ?? "light",
    band: state.band ?? { width: 12, flora: "vine", density: "dense" },
    pattern: state.isPattern ? patternParts(state.pattern ?? {}, meta).join(", ") : "",
    colours: colourParts(state.palette ?? {}, meta, state.way ?? "original", state.pattern?.roles ?? {}).join(", "),
  };
}

// A mixer state's pattern keys from a URL's query (?pattern=asanoha&edge=cell
// &hero=rosette&outer=margin&scale=1.5): each key that names one of its
// catalog values, or a number inside its range, and none else.

export function patternFromQuery(query, meta) {
  const s = patternDefaults(meta);
  const state = { name: query.get("pattern") ?? "", ...s.defaults, roles: {} };
  // The pattern roles, as the line writes them: ?patternpalette=band=gold,core=paper.
  // A role or ink the catalog does not know is skipped, like a bad pattern
  // key: written to the line it would break the document (and the
  // preview's palette resolution) instead of opening the mixer. A role
  // takes no random ink either (the engine refuses it there).
  const roleKeys = new Set((meta.catalog?.pattern_roles ?? []).map((r) => r.key));
  const roleValues = new Set([
    ...(meta.catalog?.inks ?? []),
    ...(meta.catalog?.ink_groups ?? []).map((g) => g.name),
  ]);
  // The forms are settings.lua's: an ink or group bare, :L, :L:share or
  // ::share (L and share 0 to 1); look, paper, gold and, for the ground,
  // none only bare.
  const bare = new Set(["look", "paper", "gold"]);
  const unit = (t) => /^\+?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?$/i.test(t) && Number(t) <= 1;
  for (const kv of (query.get("patternpalette") ?? "").split(",")) {
    const [k, v] = kv.split("=").map((x) => x.trim());
    if (!k || !v || !roleKeys.has(k)) continue;
    const [base, ...rest] = v.split(":");
    const formed = rest.length === 0 || (rest.length === 1 && unit(rest[0]))
      || (rest.length === 2 && (rest[0] === "" || unit(rest[0])) && unit(rest[1]));
    if (roleValues.has(base) ? formed : !rest.length && (bare.has(base) || (base === "none" && k === "ground"))) state.roles[k] = v;
  }
  for (const k of s.keys) {
    const v = query.get(k);
    if (v === null) continue;
    if (s.choices[k]?.includes(v)) state[k] = v;
    else if (s.range[k] && v.trim() !== "" && Number(v) >= s.range[k][0] && Number(v) <= s.range[k][1]) state[k] = Number(v);
  }
  return state;
}

// Page margins that leave the flora room, by layout.
const GEOMETRY = {
  left: "a4paper,left=5.5cm,right=2cm,top=3.5cm,bottom=3.5cm",
  right: "a4paper,left=2cm,right=5.5cm,top=3.5cm,bottom=3.5cm",
  split: "a4paper,twoside,inner=2cm,outer=5.5cm,top=3.5cm,bottom=3.5cm",
  centered: "a4paper,left=4.6cm,right=4.6cm,top=3.5cm,bottom=3.5cm",
  title: "a4paper,margin=3.2cm,top=5cm",
  surround: "a4paper,margin=3.2cm",
  perimeter: "a4paper,margin=3.2cm",
  flank: "a4paper,margin=2.5cm",
  wreath: "a4paper,margin=2.5cm",
  bouquet: "a4paper,margin=2.5cm",
  scrollwork: "a4paper,margin=2.5cm",
};

// The title-page layouts after engraved title pages: a whole title page,
// lettered with \floraletters, with the text on the next page (state.js
// owns the set; re-exported here for the mixer's imports).
export const TITLE_PAGES = TITLE_PAGE_LAYOUTS;

// The arches the mixer offers for the lettering, in degrees, each baked
// (just site-bake).
export const ARCHES = [[0, "Straight"], [20, "Gentle arch"], [40, "Strong arch"]];

// \floraletters options for the mixer's lettering choice.
export function letterOptions({ style = "engraved", arch = 20, ink = "black" } = {}) {
  return `style=${style}, arch=${arch}` + (ink && ink !== "black" ? `, ink=${ink}` : "");
}

// A whole document that compiles with LuaLaTeX beside the unzipped
// package and shows the mixer's settings on its first page; a title-page
// layout's title is lettered as `letters` asks.
// `ground` ("#rrggbb"), for a dark backdrop, is also given the page and
// its text is set light, so the document compiles as the mixer shows it.
export function documentFor(line, layout, letters, ground, project = "article") {
  const body = TITLE_PAGES.has(layout)
    ? [
      "\\thispagestyle{empty}",
      "\\vspace*{\\fill}",
      "\\begin{floratitle}",
      "\\centering",
      `{\\fontsize{40}{46}\\selectfont\\floraletters[${letterOptions(letters)}]{FLORILEGIUM}\\par}`,
      "\\vspace{1em}",
      "{\\large\\itshape Of leaves, after Vitruvius and Asa Gray\\par}",
      "\\end{floratitle}",
      "\\vspace*{\\fill}",
      "\\clearpage",
      "\\floraoff",
      "\\section{A first garden}",
      "",
    ].join("\n")
    : layout === "title"
      ? "\\begin{floratitle}\n\\centering\n{\\Huge\\scshape Florilegium\\par}\n\\end{floratitle}\n"
      : "\\section{A first garden}\n";
  return [
    "% Save as main.tex beside tikzflora.sty and lua/, then run: lualatex main",
    project === "book" ? "\\documentclass[11pt,twoside]{book}" : "\\documentclass[11pt]{article}",
    `\\usepackage[${GEOMETRY[layout] ?? GEOMETRY.left}]{geometry}`,
    "\\usepackage{tikzflora}",
    line,
    ...(ground ? [`\\pagecolor[HTML]{${ground.replace("#", "").toUpperCase()}}\\color{white}`] : []),
    "",
    "\\begin{document}",
    body.trimEnd(),
    "The framework of the leaf consists of wood, a fibrous and tough",
    "material which runs from the stem through the leaf-stalk into the",
    "blade, where it spreads out to form the ribs and veins.",
    "\\end{document}",
    "",
  ].join("\n");
}
