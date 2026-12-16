// When a control shows in the mixer: conditions over the state, each with
// the reason it can be read in the engine (lua/flora/). A control is
// hidden only where the engine cannot use the key in that state, for a
// reason that holds at every size and seed; otherwise it shows — a
// control seen without effect on this page is the lesser fault. The
// measurement (tools/settings_effect.lua --sample, site/tests/withheld.mjs)
// is the check on these conditions, not their source. An unknown key
// shows, so a new engine key is reachable before it is classified.
//
// `ctx` is the effective state (state.js): the layout that is painted
// (the stage counted), the active pattern (empty on a flora page), and
// the panel's expression, which only the Pattern control itself reads:
//   { project: "article" | "book" | "beamer",
//     expression: "flora" | "geometry",
//     layout: a layout name, backdrop: "light" | "dark",
//     pattern: { name, hero, edge }, randomInk: whether an ink is random }
// `data.patterns` is the catalog's per-pattern key lists (reads, glint):
// what each pattern's painter can use, from the engine's own tables.

const hasPattern = (c) => c.pattern.name !== "";
const hasHero = (c) => c.pattern.hero && c.pattern.hero !== "none";

// The conditions the engine is not about. Nothing else is decided here.
export const SHOWS = {
  // Growth is the beamer-floral theme's key, not the engine's.
  growth: (c) => c.project === "beamer",
  // Left out of the panel on purpose (site/README.md): free text, a
  // compile's cache, a print resolution, the baked page's furniture.
  tune: () => false,
  cache: () => false,
  giltdpi: () => false,
  header: () => false,
};

// The keys a pattern's painter reads (pattern.lua's PATTERN keys and the
// pattern's name itself); per-pattern availability is the catalog's reads.
const PATTERN_KEYS = new Set([
  "pattern",
  "edge", "hero", "outer", "scale", "patternpalette", "saturation", "finish",
  "bands", "ground", "ends", "panels", "starfill", "gapfill", "alternate",
  "glint", "herogilding", "deviant", "stray", "lighten", "bandwidth",
  "joint", "cellcolour",
]);
// Flora's keys, which the pattern branch never reaches (compose.lua paints
// the pattern instead of the flora, ornaments and all).
const FLORA_KEYS = new Set(["mix", "visitors", "ornaments", "gilt", "giltenv", "giltlook"]);

// Whether a control shows.
export function shows(key, ctx, data) {
  const cond = SHOWS[key];
  if (cond) return cond(ctx);
  const hasP = hasPattern(ctx);
  // The spin picks new random inks: it is for a random ink only
  // (mix.lua's resolve reads spin only to re-pick random parts).
  if (key === "spin") return Boolean(ctx.randomInk);
  // The Pattern pick lives in Geometry (its own section there).
  if (key === "pattern") return ctx.expression === "geometry";
  if (PATTERN_KEYS.has(key)) {
    // No pattern, no pattern keys: pattern.lua is reached only with one
    // (compose.lua), so its keys change nothing on a flora page.
    if (!hasP) return false;
    // The hero disc is not painted in a perimeter band (pattern.lua
    // paints it only outside the band).
    if ((key === "hero" || key === "herogilding") && ctx.layout === "perimeter") return false;
    if (key === "herogilding") return hasHero(ctx);
    // Saturation, lighten and the lines finish reach the hero motif's
    // colours even where the pattern's own fills bypass them
    // (pattern.lua's role shares and lines flag, on the hero colours),
    // and likewise the guilloche band, which is painted in the role
    // colours round the text (pattern.lua's band_ink on its cell inks).
    if ((key === "saturation" || key === "lighten" || key === "finish")
      && (hasHero(ctx) || ctx.pattern.edge === "guilloche")) return true;
    // Per-pattern availability from the catalog's reads (the engine's
    // own tables: touches gates, painter choices).
    const reads = data?.patterns?.find((p) => p.name === ctx.pattern.name)?.reads;
    return !reads || reads.includes(key);
  }
  // Flora's keys under a pattern: the pattern branch paints no flora.
  if (FLORA_KEYS.has(key) && hasP) return false;
  // The perimeter band's keys live on the perimeter layout only
  // (frames.band / pattern.lua's band); its flora form and density are
  // the flora band's (compose.lua's flora_band), never a pattern's.
  if (key === "perimeterwidth") return ctx.layout === "perimeter";
  if (key === "perimeterflora" || key === "perimeterdensity")
    return ctx.layout === "perimeter" && !hasP;
  // Palette: in Flora every part paints. Under a pattern, blooms,
  // leaves and sprays still derive the pattern's roles when no
  // colourway is chosen (pattern.lua's M.roles) — reachable there
  // through the roles themselves, so the parts stay hidden (the same
  // effect by another visible control). With no pattern chosen the
  // page is flora and every part paints.
  if (key === "palette") return !hasP;
  return true;
}

// The keys left out of the panel on purpose, not for lack of effect.
export const LEFT_OUT = new Set(["tune", "cache", "giltdpi", "header"]);
