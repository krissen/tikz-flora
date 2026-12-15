// When a control shows in the mixer, as data: one table, not ifs in the
// components.
//
// A key with no condition shows. What a pattern or a hero does with a key is
// not written here: it is measured by tools/settings_effect.lua (`just
// settings-effect`, docs/testing.md) and read from settings-effect.json, so
// a pattern or key the catalog gains is measured once and never needs a
// change here. A pattern, hero or key the file lacks shows the control -
// better a control that does nothing than a setting nobody can reach - and
// site/tests/panel-visibility.mjs fails, asking for the measurement again.
//
// This module answers only what the measurement is not about: the project,
// the expression, the layout, the backdrop and whether a hero is chosen.
//
// `ctx` is the mixer's state as the conditions read it:
//   { project: "article" | "book" | "beamer",
//     expression: "flora" | "geometry",
//     layout: a layout name, backdrop: "light" | "dark",
//     pattern: { name, hero, ... } }        // name "" is flora

const hasPattern = (c) => c.pattern.name !== "";
const flora = (c) => c.expression === "flora";
const hasHero = (c) => c.pattern.hero && c.pattern.hero !== "none";

export const SHOWS = {
  // A hero's gilding is the hero's, not the pattern's.
  herogilding: (c) => hasPattern(c) && hasHero(c),
  // The band's keys: only in the perimeter layout, the flora's only there.
  perimeterwidth: (c) => c.layout === "perimeter",
  perimeterdensity: (c) => c.layout === "perimeter" && flora(c),
  perimeterflora: (c) => c.layout === "perimeter" && flora(c),
  // The frame's room: a slide's frame title, or a title page.
  header: (c) => c.project === "beamer" || flora(c),
  // Growth is the beamer-floral theme's, shown for both expressions.
  growth: (c) => c.project === "beamer",
  // Flora's own keys: none of them changed a pattern page.
  mix: flora,
  visitors: flora,
  ornaments: flora,
  gilt: flora,
  giltenv: flora,
  giltlook: flora,
  // Deliberately not in the panel (site/README.md): free text, a compile's
  // cache, a print resolution.
  tune: () => false,
  cache: () => false,
  giltdpi: () => false,
};

// Whether a control shows: a key with a mode condition (project, expression,
// layout, backdrop, hero) follows it; herogilding also needs the hero's own
// measurement; every other key follows the measurement (settings-effect.json)
// of this pattern. A missing entry shows.
export function shows(key, ctx, data) {
  const cond = SHOWS[key];
  if (cond) return cond(ctx) && (key !== "herogilding" || data?.heroes?.[ctx.pattern.hero]?.herogilding !== 0);
  const measured = data?.patterns?.[ctx.pattern.name]?.[key];
  return measured === undefined || measured !== 0;
}

// The keys left out of the panel on purpose, not for lack of effect.
export const LEFT_OUT = new Set(["tune", "cache", "giltdpi"]);
