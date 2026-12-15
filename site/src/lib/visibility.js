// When a control shows in the mixer, read from the measurement.
//
// A control shows unless the measurement says the setting changed nothing in
// the state the mixer is in. The measurement (src/lib/settings-effect.json)
// is written by tools/settings_effect.lua (`just settings-effect`,
// docs/testing.md): a line per context - a pattern, a layout, a slide, a dark
// page, a hero, a flora page - with the modes it stands for and, for every
// setting, 1 changed the page or 0 did not. So a pattern or a key the catalog
// gains is measured once and never needs a change here.
//
// A state not measured, or a key, pattern or hero not measured, shows the
// control: better a control that does nothing than a setting nobody can
// reach. site/tests/panel-visibility.mjs fails for a catalog entry the file
// lacks, asking for the measurement again - and the tool can measure a
// single new pattern (`just settings-effect --patterns NAME`).
//
// `ctx` is the mixer's state as this module reads it:
//   { project: "article" | "book" | "beamer",
//     expression: "flora" | "geometry",
//     layout: a layout name, backdrop: "light" | "dark",
//     pattern: { name, hero }, randomInk: whether an ink is random }

const hasPattern = (c) => c.pattern.name !== "";
const hasHero = (c) => c.pattern.hero && c.pattern.hero !== "none";

// The conditions the measurement is not about. Nothing else is decided here.
export const SHOWS = {
  // Growth is the beamer-floral theme's key, not the engine's.
  growth: (c) => c.project === "beamer",
  // Left out of the panel on purpose (site/README.md): free text, a
  // compile's cache, a print resolution.
  tune: () => false,
  cache: () => false,
  giltdpi: () => false,
};

// The fields of the measurement a state is matched on.
function fields(ctx) {
  return {
    project: ctx.project,
    expression: ctx.expression,
    layout: ctx.layout,
    backdrop: ctx.backdrop,
    pattern: ctx.pattern.name,
    hero: ctx.pattern.hero ?? "none",
    randomInk: ctx.randomInk ? 1 : 0,
  };
}

// Whether a control shows: the few conditions above, then the measurement of
// this state (a hero's gilding is the hero's, measured on the image).
export function shows(key, ctx, data) {
  const cond = SHOWS[key];
  if (cond) return cond(ctx);
  if (key === "herogilding") {
    return hasPattern(ctx) && hasHero(ctx) && data?.heroes?.[ctx.pattern.hero]?.herogilding !== 0;
  }
  const f = fields(ctx);
  const at = (data?.contexts ?? []).find((x) => Object.entries(f).every(([k, v]) => x[k] === v));
  const cell = at?.keys?.[key];
  return cell === undefined || cell !== 0;
}

// The keys left out of the panel on purpose, not for lack of effect.
export const LEFT_OUT = new Set(["tune", "cache", "giltdpi"]);
