// When a control shows in the mixer, from the measurement.
//
// A control shows unless the measurement says the setting changed nothing in
// the state the mixer is in. The measurement (src/lib/settings-effect.json)
// is written by tools/settings_effect.lua (`just settings-effect`,
// docs/testing.md) and has two parts:
//
//   reference   R(expression, page kind, layout)[key]: one reference content
//               per expression (kikko for Geometry, plain flora for Flora),
//               every layout, both page kinds (A4 or slide; Book is A4).
//   contexts    P(pattern)[key]: one line per pattern (and the other measured
//               states), on A4, layout left.
//
// The rule: if R for the state differs from R(expression, A4, left), the page
// has decided the key - answer R for the state. Otherwise answer P(pattern).
// So perimeterwidth, 0 on a pattern page, still shows in a band where R turns
// it on, while a key the band turns off is off there. A key, pattern or hero
// not measured shows the control (better a control that does nothing than a
// setting nobody can reach); site/tests/panel-visibility.mjs fails for a
// catalog entry the file lacks and asks for the measurement again.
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

// Whether a control shows.
export function shows(key, ctx, data) {
  const cond = SHOWS[key];
  if (cond) return cond(ctx);
  // The spin picks new random inks: it is for a random ink only.
  if (key === "spin") return Boolean(ctx.randomInk);
  // A hero's gilding is the hero's, measured on the image.
  if (key === "herogilding") return hasPattern(ctx) && hasHero(ctx) && data?.heroes?.[ctx.pattern.hero]?.herogilding !== 0;
  const project = ctx.project === "beamer" ? "beamer" : "article";
  const at = (expression, kind, layout) => (data?.reference ?? []).find((x) => x.expression === expression && x.project === kind && x.layout === layout);
  // The cells are numbers, 0 or 1 (a JSON table).
  const cell = (v) => (v === undefined ? undefined : Number(v));
  const here = cell(at(ctx.expression, project, ctx.layout)?.keys?.[key]);
  const base = cell(at(ctx.expression, "article", "left")?.keys?.[key]);
  if (here !== undefined && here !== base) return here === 1;
  // On a dark page away from the plain one, a key the reference row turns
  // on in this layout stays on: measured on dark pages (saturation and
  // lighten on asanoha's slide layouts, stray on overlapping_circles'
  // wreath), where the plain dark page itself leaves them off.
  if (ctx.backdrop === "dark" && here === 1 && ctx.layout !== "left") return true;
  // P(pattern), its plain page on A4 (dark contexts on a dark page); for
  // Flora the reference is all there is. Where the pattern's cells were
  // measured over every mode (data.patterns), the verdict there stands in
  // for the plain page's cell: 1 if any mode changed the page, 0 only if
  // every mode measured zero.
  const plainCell = (name, key) => {
    const plain = (data?.contexts ?? []).find((x) => x.pattern === name && x.layout === "left" && x.expression === "geometry" && x.backdrop === ctx.backdrop && x.hero === "none" && x.randomInk === 0);
    const verdict = data?.patterns?.[name]?.[ctx.backdrop]?.[key];
    return verdict !== undefined ? verdict : cell(plain?.keys?.[key]);
  };
  // A flora state with no reference row of its own (a random ink) is its measured context.
  const f = { project: ctx.project, expression: ctx.expression, layout: ctx.layout, backdrop: ctx.backdrop, pattern: ctx.pattern.name, hero: ctx.pattern.hero ?? "none", randomInk: ctx.randomInk ? 1 : 0 };
  const exact = (data?.contexts ?? []).find((x) => Object.entries(f).every(([k, v]) => x[k] === v));
  const p = ctx.pattern.name === "" ? cell(here ?? exact?.keys?.[key]) : plainCell(ctx.pattern.name, key);
  return p === undefined || p !== 0;
}

// The keys left out of the panel on purpose, not for lack of effect.
export const LEFT_OUT = new Set(["tune", "cache", "giltdpi"]);
