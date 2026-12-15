-- The perimeter band (band.lua, pattern.lua's M.perimeter_band): cells moved about
-- the paper's centre paint what they painted before, moved; the band's
-- invariants hold over every pattern, width, paper, edge and backdrop
-- (tests/pattern_perimeter.lua), and each of them fails when the engine is
-- broken the way it guards against; an edge the page leaves out is the
-- pattern's own in a band, and edge=dissolve written out is not; and the
-- band's keys leave every other layout as it was.
-- The suite is split over tests/test_pattern_perimeter_1.lua .. _4.lua: each
-- runs run(part, parts), its share of the matrix's patterns and of the
-- mutations, and part 1 the checks too small to weigh (tests/split.lua).
local H = dofile("tests/helper.lua")
local Patterns = require("flora.patterns")
local Pattern = require("flora.pattern")
local Paint = require("flora.paint")
local Compose = require("flora.compose")
local Rng = require("flora.rng")

-- What each item weighs, in CPU seconds (just test-times, 2026-11): a
-- pattern's share of the matrix (and of the checks that run for every
-- pattern), and each mutation.
local WEIGHTS = {
  { "pattern:asanoha", 54 }, { "pattern:celtic_knot", 108 }, { "pattern:greek_crosses", 32 }, { "pattern:hexagram_lattice", 35 },
  { "pattern:khatam", 36 }, { "pattern:kikko", 24 }, { "pattern:overlapping_circles", 21 }, { "pattern:penrose_rhombs", 34 },
  { "pattern:rosette_lattice", 84 }, { "pattern:seigaiha", 17 }, { "pattern:shippo", 24 }, { "pattern:sikku_kolam", 163 },
  { "pattern:stars_8_4", 36 }, { "pattern:truchet", 28 },
  { "pattern:stars_4_6_12", 30 }, { "pattern:cosmatesque", 45 },
  { "mutant:no keep", 18 }, { "mutant:no text holes", 23 }, { "mutant:cut off the band", 23 }, { "mutant:crooked cut", 22 },
  { "mutant:off centre", 23 }, { "mutant:rows off the edge", 23 }, { "mutant:top cut", 22 }, { "mutant:rule over the text", 1 },
  { "mutant:own width per side", 1 }, { "mutant:no room to dissolve", 1 }, { "mutant:cells for the width asked", 1 },
  { "mutant:most rows", 2 }, { "mutant:narrow panel", 2 }, { "mutant:warn twice", 6 },
}

return function(part, parts)
local S = dofile("tests/split.lua").new(part, parts, WEIGHTS)

-- The numbers in a painter's output, for comparing two drawings.
local function numbers(s)
  local out = {}
  for n in s:gmatch("-?%d+%.?%d*") do out[#out + 1] = tonumber(n) end
  return out
end

local function same(a, b, tol)
  if #a ~= #b then return false, string.format("%d numbers against %d", #a, #b) end
  for i = 1, #a do
    if math.abs(a[i] - b[i]) > tol then return false, string.format("number %d: %g against %g", i, a[i], b[i]) end
  end
  return true
end

-- Every cell of pattern p painted (its lines and the cell) with the map
-- `fn` on every coordinate.
local function paint_cells(p, cells, fn)
  local pt = Paint.new({ backend = "pdf" })
  local base = Pattern.role_inks(Rng.new(3), p, {})
  local ink = Pattern.band_ink(Pattern.cell_inks(base, 1), p, {}, 1, 1)
  pt:frame(fn)
  for _, c in ipairs(cells) do
    c.construct(pt, c, ink)
    c.paint(pt, c, ink)
  end
  pt:frame(nil)
  return pt:body()
end

local function env_of(p)
  return { x0 = -40, y0 = -30, x1 = 160, y1 = 120, size = p.scale, rng = Rng.new(7), opts = {}, style = {} }
end

local ox, oy = 37.25, -11.5
for _, p in ipairs(Patterns.list) do
  if S.mine("pattern:" .. p.name) then
  local moved = Pattern.shift_cells(p.cells(env_of(p)), ox, oy)
  local a = paint_cells(p, p.cells(env_of(p)), function(x, y) return x + ox, y + oy end)
  local b = paint_cells(p, moved, function(x, y) return x, y end)
  local ok, why = same(numbers(a), numbers(b), 2e-3)
  H.check(ok, p.name .. ": moved cells paint differently: " .. tostring(why))
  -- Moving one drawing leaves the module's own tables where they were.
  local c = paint_cells(p, p.cells(env_of(p)), function(x, y) return x + ox, y + oy end)
  H.check(a == c, p.name .. ": moving cells changed a later drawing")
  end
end

local Band = require("flora.band")
local B = dofile("tests/pattern_perimeter.lua")

-- The repeats the whole rows are sized by: kikko's honeycomb repeats
-- every three sides along x and every sqrt(3) sides along y.
local function pattern(name)
  for _, p in ipairs(Patterns.list) do if p.name == name then return p end end
end
if S.once("periods") then
  local px, py = Pattern.periods(pattern("kikko"))
  H.check(px and math.abs(px - 3 * pattern("kikko").scale) < 1e-3, "kikko's repeat along x: " .. tostring(px))
  H.check(py and math.abs(py - math.sqrt(3) * pattern("kikko").scale) < 1e-3, "kikko's repeat along y: " .. tostring(py))
end

-- The matrix.
local verbose = os.getenv("FLORA_MATRIX_VERBOSE")
local mine, nmine = {}, 0
for _, p in ipairs(Patterns.list) do
  if S.mine("pattern:" .. p.name) then mine[p.name] = true; nmine = nmine + 1 end
end
local cells, failures = B.run({ patterns = mine })
if verbose then print(string.format("band: %d cells, %d failures (part %d of %d)", cells, #failures, part, parts)) end
S.check(H, cells == nmine * ((#B.WIDTHS * #B.PAPERS + #B.NARROW) * #B.EDGES + 1) * #B.BACKDROPS, "band cells: " .. cells)
for i, f in ipairs(failures) do
  if i > 40 then break end
  H.check(false, string.format("band %s: %s: %s", f[1], f[2], f[3]))
end

-- Each invariant fails when the engine is broken as it guards against: on
-- a smaller sweep, with one of the band's functions replaced.
local SMALL = { patterns = { kikko = true, asanoha = true, stars_8_4 = true, greek_crosses = true },
  widths = { 12 }, papers = { B.PAPERS[1] }, backdrops = { "light" } }
local function mutant(name, fn, replacement, invariant, opts)
  if not S.mine("mutant:" .. name) then return end
  local orig = Pattern[fn]
  Pattern[fn] = replacement(orig)
  local _, fails = B.run(opts or SMALL)
  Pattern[fn] = orig
  local n = 0
  for _, f in ipairs(fails) do if f[1] == invariant then n = n + 1 end end
  H.check(n > 0, string.format("mutation %s: the %s invariant does not fail", name, invariant))
end
-- The field measured against nothing: the cells come into the text.
mutant("no keep", "measure", function(orig) return function(shapes, reach, f, is_hero)
  local g = {}
  for k, v in pairs(f) do g[k] = v end
  g.keep = {}
  return orig(shapes, reach, g, is_hero)
end end, "text")
-- edge=border cut along the inner rectangle alone, not round the text.
mutant("no text holes", "band_holes", function() return function(band) return { band.I } end end, "text")
-- edge=border cut along a rectangle 3 pt larger than the inner one.
mutant("cut off the band", "band_holes", function(orig) return function(band, keep, gap)
  local out = orig(band, keep, gap)
  local I = out[1]
  out[1] = { I[1] - 3, I[2] - 3, I[3] + 3, I[4] + 3 }
  return out
end end, "width")
mutant("crooked cut", "band_holes", function(orig) return function(band, keep, gap)
  local out = orig(band, keep, gap)
  local I = out[1]
  out[1] = { I[1] + 2, I[2], I[3], I[4] }
  return out
end end, "straight")
-- The lattice moved off the paper's centre.
mutant("off centre", "shift_cells", function(orig) return function(cs, dx, dy) return orig(cs, dx + 2, dy) end end, "gaps")
-- Whole rows laid a third of a repeat off the inner edge.
mutant("rows off the edge", "row_phase", function(orig) return function(p, size, w, period, along)
  local at, share = orig(p, size, w, period, along)
  return at - period / 3, share
end end, "rows")
-- The band's field stopping 60 pt below the paper's top.
mutant("top cut", "band_top", function() return function(_, Hh) return Hh - 60 end end, "top")
-- The band's inner rectangle taken whole where the margin is narrower:
-- edge=border's rule crosses the text.
mutant("rule over the text", "band_inner", function() return function(spec, w)
  return { w, w, spec.width - w, spec.height - w }
end end, "text", { patterns = { kikko = true }, narrow_only = true, backdrops = { "light" }, edges = { "border" } })
-- Each side keeping its own width where its margin is narrower, as a band
-- narrowed side by side would: the band is no longer as wide all round,
-- and its wider sides reach past the inner rectangle it should have.
mutant("own width per side", "band_inner", function() return function(spec, w)
  local W, Hh, t = spec.width, spec.height, spec.text
  local k = 9
  return { math.min(w, t.x0 - k), math.min(w, t.y0 - k), math.max(W - w, t.x1 + k), math.max(Hh - w, t.y1 + k) }, ""
end end, "width", { patterns = { kikko = true }, narrow_only = true, backdrops = { "light" }, edges = { "cell" } })
-- edge=dissolve given the least room anything in the band leaves, as a
-- reservation in the top band once gave every side: no cell falls away
-- past the inner edge.
mutant("no room to dissolve", "band_margins", function() return function() return { 1, 1, 1, 1 } end end, "dissolve",
  { patterns = { kikko = true, stars_8_4 = true }, narrow = false, widths = {}, backdrops = { "light" }, edges = { "dissolve" } })
-- The band's cells sized for the width asked, not the width drawn: a
-- narrowed band's cells grow with what was asked.
mutant("cells for the width asked", "field_strip", function(orig) return function(spec)
  if spec.layout == Band.LAYOUT then
    return math.min((spec.perimeter_width or Band.WIDTH_DEFAULT) * 72 / 25.4, spec.width / 2, spec.height / 2)
  end
  return orig(spec)
end end, "size", { patterns = { kikko = true }, narrow_only = true, narrow = { B.NARROW[1] }, backdrops = { "light" }, edges = { "cell" } })
-- Whole rows taking the most rows that keep the floor, cells at the
-- floor whatever the field factor.
mutant("most rows", "row_plan", function(orig) return function(spec, p, w)
  local plan = orig(spec, p, w)
  if not plan then return nil end
  local lo = Pattern.factor_floor(spec, p)
  local P = plan.period / plan.f
  local n = math.max(1, math.floor(w / (P * lo) + 1e-9))
  local f = w / (n * P)
  return { n = n, f = f, floor = lo, period = P * f, along = plan.along and plan.along / plan.f * f, below = f < lo - 1e-9 }
end end, "size", { patterns = { kikko = true, asanoha = true }, widths = { 40 }, papers = { B.PAPERS[3] }, narrow = false, roomy = false,
  backdrops = { "light" }, edges = { "rows" } })
-- celtic_knot's closed panel kept a square (8 pt at 12 mm) further from
-- the inner edge than it may come: the rectangle it keeps clear of grown
-- by that much on every side.
mutant("narrow panel", "panel_room", function(orig) return function(band, gap, keep)
  local out = orig(band, gap, keep)
  local r, d = out[1], 8
  out[1] = { r[1] - d, r[2] - d, r[3] + d, r[4] + d }
  return out
end end, "width", { patterns = { celtic_knot = true }, widths = { 12 }, papers = { B.PAPERS[1] }, backdrops = { "light" }, edges = { false } })
-- Every warning given twice.
mutant("warn twice", "warn", function(orig) return function(pt, msg)
  orig(pt, msg)
  table.insert(pt.pattern_warnings, msg)
end end, "warn", { patterns = { penrose_rhombs = true }, widths = { 12 }, papers = { B.PAPERS[1] }, backdrops = { "light" } })
-- And with the warnings: a hero, the patterns that do not carry a band.
if S.once("warnings") then
  local orig = B.expected
  B.expected = function(p, wmm, edge, widths)
    local out = orig(p, wmm, edge, widths)
    for i = #out, 1, -1 do if out[i][1] == "does not carry a perimeter band" then table.remove(out, i) end end
    return out
  end
  local _, fails = B.run({ patterns = { khatam = true }, widths = { 8 }, papers = { B.PAPERS[1] }, backdrops = { "light" }, edges = { false }, narrow = false })
  B.expected = orig
  local n = 0
  for _, f in ipairs(fails) do if f[1] == "warn" then n = n + 1 end end
  H.check(n > 0, "khatam at 8 mm gives no warning, or the check does not see it")
end
if S.once("hero warning") then
  local spec = B.spec("kikko", 12, B.PAPERS[1], false, "light")
  spec.pattern_hero = "rosette"
  local pt = Compose.page(spec)
  local n = 0
  for _, g in ipairs(pt.pattern_warnings or {}) do if g:find("is not drawn in a perimeter band", 1, true) then n = n + 1 end end
  H.check(n == 1, "hero in a band: warned " .. n .. " times")
  spec = B.spec("kikko", 12, B.PAPERS[1], "guilloche", "light")
  pt = Compose.page(spec)
  n = 0
  for _, g in ipairs(pt.pattern_warnings or {}) do if g:find("has no form in a perimeter band", 1, true) then n = n + 1 end end
  H.check(n == 1, "edge=guilloche in a band: warned " .. n .. " times")
  H.check(pt.pattern.band and pt.pattern.band.inner == "rule", "edge=guilloche in a band: kikko is not laid with its own edge")
end

-- A page whose narrowest margin leaves no room for a band draws none, says
-- so once, and paints nothing.
if S.once("no room") then
  local nc = B.NONE
  for _, edge in ipairs(B.EDGES) do
    local spec = B.spec("kikko", nc[3], nc[2], edge, "light", nc[4])
    local pt = Compose.page(spec)
    local n = 0
    for _, g in ipairs(pt.pattern_warnings or {}) do if g:find("leaves room for no perimeter band", 1, true) then n = n + 1 end end
    H.check(n == 1, "no room for a band: warned " .. n .. " times")
    H.check(#pt.pattern.kept == 0 and pt.pattern.band and pt.pattern.band.none, "no room for a band: cells were laid")
    H.check(not pt:body():find(" [fS]\n") and not pt:body():find(" re "), "no room for a band: something was painted")
  end
end

-- A finish the pattern does not take, in a band of whole rows: the log
-- says so once, though the band paints its sides one by one; and given
-- twice, the check sees it.
if S.once("finish note") then
  local function notes(name, edge)
    local spec = B.spec(name, 12, B.PAPERS[1], edge, "light")
    spec.pattern_finish = "lacquer"
    local pt = Compose.page(spec)
    local n = 0
    for _, g in ipairs(pt.pattern_warnings or {}) do if g:find("does not take it", 1, true) then n = n + 1 end end
    return n
  end
  H.check(notes("kikko", Band.ROWS) == 1, "finish=lacquer on kikko in whole rows: noted " .. notes("kikko", Band.ROWS) .. " times")
  H.check(notes("stars_8_4", false) == 1, "finish=lacquer on stars_8_4's own rows: noted " .. notes("stars_8_4", false) .. " times")
  local orig = Pattern.warn
  Pattern.warn = function(pt, msg) orig(pt, msg); table.insert(pt.pattern_warnings, msg) end
  H.check(notes("kikko", Band.ROWS) ~= 1, "mutation warn twice: the finish note still comes once")
  Pattern.warn = orig
end

-- The edge a page leaves out is the pattern's own in a band; edge=dissolve
-- written out (the key's default) is dissolve, into the margin.
if S.once("own edge") then
  local function inner(name, edge)
    local pt = Compose.page(B.spec(name, 12, B.PAPERS[1], edge, "light"))
    return pt.pattern.band and pt.pattern.band.inner or pt.pattern.inner
  end
  H.check(inner("kikko", false) == "rule", "kikko's own edge in a band is not border")
  H.check(inner("truchet", false) == "rule", "truchet's own edge in a band is not border")
  H.check(inner("asanoha", false) == "rows", "asanoha's own edge in a band is not rows")
  H.check(inner("stars_8_4", false) == "rows", "stars_8_4's own edge in a band is not rows")
  H.check(inner("celtic_knot", false) == "panel", "celtic_knot's own edge in a band is not its closed panel")
  H.check(inner("kikko", "dissolve") == "margin", "edge=dissolve written out is not dissolve in a band")
  H.check(inner("asanoha", "dissolve") == "margin", "edge=dissolve written out gives asanoha its own edge")
  H.check(Band.default_edge("kikko") == Band.EDGE, "band.lua's default edge")
end

-- Under edge=cell on a dark backdrop the ground follows the cells
-- (ground=auto); under border and whole rows it is a straight panel.
if S.once("ground follows") then
  local function ground(name, edge)
    local spec = B.spec(name, 12, B.PAPERS[1], edge, "dark")
    local pt = Compose.page(spec)
    return pt.pattern
  end
  local q = ground("asanoha", "cell")
  H.check(q.grounded > 0 and q.ground_edge == "cells", "asanoha edge=cell on dark: the ground does not follow its cells")
  q = ground("asanoha", "border")
  H.check(q.grounded > 0 and q.ground_edge == "panel", "asanoha edge=border on dark: the ground is not one straight panel")
end

-- The band's keys change nothing on a page of another layout.
if S.once("other layouts") then
  local function page(extra)
    local spec = B.spec("kikko", 12, B.PAPERS[1], false, "light")
    spec.layout, spec.perimeter_width = "surround", nil
    for k, v in pairs(extra or {}) do spec[k] = v end
    return Compose.page(spec):body()
  end
  H.check(page() == page({ perimeter_width = 8 }), "surround: the band's width changed the page")
end

S.finish(H)
H.done("test_pattern_perimeter_" .. part)
end
