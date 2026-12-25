-- The perimeter band's invariant matrix (tests/pattern_perimeter_suite.lua, in four parts): every
-- pattern x band width x paper x edge x backdrop (tests/pattern_same.lua), on
-- a page with a frame title, the theme's top inset and header clip, and a
-- reservation in the top band. M.run returns the cells swept and every
-- failure, each named by its invariant:
--
--   text      nothing is painted in the text block or a reservation: every
--             kept cell keeps the gap from them, or (edge=border) the band
--             is cut round each of them, grown by the gap
--   width     the band is as wide on all four sides: every side has cells,
--             none reaches past the band (past the margin under dissolve),
--             and edge=border cuts it along the band's own inner rectangle
--   gaps      the cells meet the paper alike on opposite sides
--   straight  edge=border's cut is the inner rectangle itself, and whole
--             rows of a pattern whose rows end straight cover the band's
--             innermost repeat
--   rows      whole rows fill the band: the innermost cell on every side
--             ends on its inner edge
--   top       the band runs above the text under the frame title and the
--             reservation
--   size      a band narrowed to what its margins hold has the cells it has
--             when that width is asked; whole rows are the whole number
--             nearest the field factor at or above the floor
--   dissolve  under edge=dissolve, cells fall away past the inner edge on
--             every side that has two cells' room for it
--   warn      each warning the page should give comes once, and no other
--
-- Sizes are as users get them: the papers in mm, the bands in mm.

package.path = "./lua/?.lua;" .. package.path
local Patterns = require("flora.patterns")
local Pattern = require("flora.pattern")
local Compose = require("flora.compose")
local Band = require("flora.band")
local Paint = require("flora.paint")

local Same = dofile("tests/pattern_same.lua")

local M = {}

local MM = 72 / 25.4
local GAP = 6
M.PAPERS = { { "16:9", 160, 90 }, { "4:3", 128, 96 }, { "A4", 210, 297 } }
M.WIDTHS = { 8, 12, 18 }
M.EDGES = { false, "border", "cell", "fade", "dissolve", Band.ROWS }

-- The patterns whose whole rows end in a straight edge (their band's own
-- edge), and how much of the innermost repeat their whole cells cover.
M.STRAIGHT_ROWS = { asanoha = 0.999, stars_8_4 = 0.9 }

-- Pages whose margins are narrower than the band on some sides: on A4 a
-- 40 mm band round 25 mm margins, and on a slide the presentation theme's
-- own margins (25 mm left, 10 mm right) round a 12 mm band, with an 8 mm
-- foot. Margins in mm: left, right, foot, top.
M.NARROW = {
  { "A4, 40 mm band, 25 mm margins", { "A4", 210, 297 }, 40, { 25, 25, 25, 25 } },
  { "16:9, 12 mm band, margins 25/10/8/12", { "16:9", 160, 90 }, 12, { 25, 10, 8, 12 } },
}

-- The page: the text block `w` + 4 mm in from every edge (or `margins`,
-- in mm: left, right, foot, top), a frame title in it, the theme's top
-- inset and header clip, and a reservation in the top band's right half.
function M.spec(pattern, wmm, paper, edge, backdrop, margins)
  local W, H = paper[2] * MM, paper[3] * MM
  local m = margins or { wmm + 4, wmm + 4, wmm + 4, wmm + 4 }
  local t = { x0 = m[1] * MM, y0 = m[3] * MM, x1 = W - m[2] * MM, y1 = H - m[4] * MM }
  local spec = {
    width = W, height = H, text = t,
    lines = { { x0 = t.x0, y0 = t.y1 - 16, x1 = t.x0 + 140, y1 = t.y1 } },
    header_y = t.y1, header = "margin", frametitle = true, frametitle_height = 16, top_inset = 20,
    tune = { gesture = { header_clip = 1, header_gap = 12 } },
    reserve = { { W - 40 * MM, H - wmm * MM / 2, W - 10 * MM, H } },
    seed = 11, layout = Band.LAYOUT, pattern = pattern, perimeter_width = wmm, ornaments = {},
    backdrop = backdrop == "dark" and "dark" or nil,
  }
  if edge then spec.pattern_edge = edge end
  return spec
end

-- The band's inner rectangle the page should have: the paper shrunk by
-- the band on all four sides alike, the whole band narrower where a margin
-- is narrower (the text block, the gap and the band's reach); and the
-- band's width.
function M.inner(spec, w)
  local W, H, t = spec.width, spec.height, spec.text
  -- The gap and the band's own reach (pattern.lua's NARROW_REACH).
  local k = GAP + 3
  w = math.max(0, math.min(w, t.x0 - k, t.y0 - k, W - t.x1 - k, H - t.y1 - k))
  return { w, w, W - w, H - w }, w
end

-- A page with no room for a band: the theme's margins with a 5 mm foot,
-- which leaves under the narrowest band a pattern lays whole cells in.
M.NONE = { "16:9, 12 mm band, margins 25/10/5/12", { "16:9", 160, 90 }, 12, { 25, 10, 5, 12 } }

-- Pages with room for edge=dissolve's transition past the inner edge: a
-- 12 mm band in 20 mm margins.
M.ROOMY = { "16:9, 12 mm band, 20 mm margins", { "16:9", 160, 90 }, 12, { 20, 20, 20, 20 } }

-- The warnings the page should give, as { pattern of their text, how many
-- times }, for a band asked `wmm` wide and laid `we` pt wide.
function M.expected(p, wmm, edge, we, spec)
  local out = {}
  local e = edge or Band.default_edge(p.name)
  local w = wmm * MM
  if we < w - 1e-6 then out[#out + 1] = { "margin allows; the band is", 1 } end
  local narrowest = Band.NARROWEST[p.name]
  if narrowest and we * 25.4 / 72 < narrowest - 1e-9 then out[#out + 1] = { "does not carry a perimeter band", 1 } end
  local px = Pattern.periods(p)
  if e == Band.ROWS and not p.field_panel then
    local plan = px and Pattern.row_plan(spec, p, we)
    if not plan then out[#out + 1] = { "no repeat to lay in whole rows", 1 }
    elseif plan.below then out[#out + 1] = { "smaller than its floor", 1 } end
  end
  return out
end

local function bbox(P)
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, v in ipairs(P) do x0, y0, x1, y1 = math.min(x0, v[1]), math.min(y0, v[2]), math.max(x1, v[1]), math.max(y1, v[2]) end
  return x0, y0, x1, y1
end

local function same_rect(a, b, tol)
  for i = 1, 4 do if math.abs(a[i] - b[i]) > tol then return false end end
  return true
end

-- Checks one page; returns its failures as { invariant, text }.
function M.check(p, wmm, paper, edge, backdrop, margins)
  local spec = M.spec(p.name, wmm, paper, edge, backdrop, margins)
  local W, H = spec.width, spec.height
  local t = { spec.text.x0, spec.text.y0, spec.text.x1, spec.text.y1 }
  local keep = { t }
  for _, r in ipairs(spec.reserve) do keep[#keep + 1] = r end
  local w = wmm * MM
  local Iw, we = M.inner(spec, w)
  Paint.reset_resources()
  local pt = Compose.page(spec)
  local q = pt.pattern
  local fails = {}
  local function fail(inv, msg) fails[#fails + 1] = { inv, msg } end
  local band = q.band or { inner = q.inner, w = q.w }
  local inner = band.inner
  -- text
  if inner == "rule" then
    for _, r in ipairs(keep) do
      local want = { r[1] - GAP, r[2] - GAP, r[3] + GAP, r[4] + GAP }
      local found = false
      for _, h in ipairs(band.cuts or {}) do if same_rect(h, want, 1e-6) then found = true end end
      if not found then fail("text", "the band is not cut round a kept rectangle") end
    end
    -- The rule is stroked along the inner rectangle, which must hold the
    -- text block and the gap round it.
    local I = band.I or {}
    if not (I[1] and I[1] <= t[1] - GAP + 1e-6 and I[2] <= t[2] - GAP + 1e-6 and I[3] >= t[3] + GAP - 1e-6 and I[4] >= t[4] + GAP - 1e-6) then
      fail("text", "edge=border's rule crosses the text block or its gap")
    end
  else
    for _, k in ipairs(q.kept) do
      for _, r in ipairs(keep) do
        if Pattern.clearance(k.cell, r) - (q.reach or 0) < GAP - 1e-3 then
          fail("text", string.format("a cell at %.1f, %.1f lies %.2f pt from a kept rectangle", k.cell.x, k.cell.y, Pattern.clearance(k.cell, r)))
          break
        end
      end
    end
  end
  -- The ground's panel keeps the gap from the text block and every
  -- reservation.
  for _, pr in ipairs(q.panel or {}) do
    for _, r in ipairs(keep) do
      if pr[1] < r[3] + GAP - 0.5 and pr[3] > r[1] - GAP + 0.5 and pr[2] < r[4] + GAP - 0.5 and pr[4] > r[2] - GAP + 0.5 then
        fail("text", "the ground's panel comes within the gap of a kept rectangle")
        break
      end
    end
  end
  -- width, gaps, rows, top
  local L, R, B, T = math.huge, -math.huge, math.huge, -math.huge
  local inmost = { l = -math.huge, r = -math.huge, b = -math.huge, t = -math.huge }
  local outmost = { l = math.huge, r = math.huge, b = math.huge, t = math.huge }
  local count = { l = 0, r = 0, b = 0, t = 0 }
  local top = 0
  for _, k in ipairs(q.kept) do
    local c = k.cell
    local x0, y0, x1, y1 = bbox(c.verts)
    L, R, B, T = math.min(L, x0), math.max(R, x1), math.min(B, y0), math.max(T, y1)
    if c.x < Iw[1] and c.y > Iw[2] and c.y < Iw[4] then
      count.l = count.l + 1; inmost.l = math.max(inmost.l, x1); outmost.l = math.min(outmost.l, x0)
    end
    if c.x > Iw[3] and c.y > Iw[2] and c.y < Iw[4] then
      count.r = count.r + 1; inmost.r = math.max(inmost.r, W - x0); outmost.r = math.min(outmost.r, W - x1)
    end
    if c.y < Iw[2] and c.x > Iw[1] and c.x < Iw[3] then
      count.b = count.b + 1; inmost.b = math.max(inmost.b, y1); outmost.b = math.min(outmost.b, y0)
    end
    if c.y > Iw[4] and c.x > Iw[1] and c.x < Iw[3] then
      count.t = count.t + 1; inmost.t = math.max(inmost.t, H - y0); outmost.t = math.min(outmost.t, H - y1)
    end
    if c.y > t[4] and c.x > t[1] and c.x < t[3] then top = top + 1 end
  end
  if inner ~= "panel" then
    for side, n in pairs(count) do
      if n == 0 then fail("width", "no cells on side " .. side) end
    end
  end
  -- A closed panel fills the band: it runs off the paper's edge on every
  -- side, and its innermost square ends within a square of the inner edge.
  if inner == "panel" then
    for side, v in pairs(inmost) do
      if v < we - (q.size or 0) - 1e-3 or v > we + 1e-3 then
        fail("width", string.format("side %s's panel ends %.2f pt in, not within a square (%.2f) of the band's %.2f", side, v, q.size or 0, we))
      end
    end
    for side, v in pairs(outmost) do
      if v > 1e-3 then fail("width", string.format("side %s's panel stops %.2f pt short of the paper's edge", side, v)) end
    end
  end
  -- No cell reaches into the inner rectangle (whole rows touch it; under
  -- dissolve the cells may reach into the margin, which "text" holds).
  if inner == "cells" or inner == "fade" or inner == "rows" then
    local I = Iw
    local slack = inner == "rows" and 1e-3 or 0
    local Ii = { I[1] + slack, I[2] + slack, I[3] - slack, I[4] - slack }
    for _, k in ipairs(q.kept) do
      local d = Pattern.clearance(k.cell, Ii)
      if d <= 0 or (inner ~= "rows" and d < (q.reach or 0) - 1e-3) then
        fail("width", string.format("a cell at %.1f, %.1f reaches into the band's inner rectangle", k.cell.x, k.cell.y))
        break
      end
    end
  end
  if inner == "rule" then
    local I = Iw
    if not (band.cuts and band.cuts[1] and same_rect(band.cuts[1], I, 1e-6)) then
      fail("width", "edge=border does not cut the band along its inner rectangle")
      fail("straight", "edge=border's cut is not the inner rectangle")
    end
  end
  -- penrose_rhombs has no repeat and no centre to be laid about alike.
  if p.name ~= "penrose_rhombs" then
    if math.abs(L - (W - R)) > 1e-3 then fail("gaps", string.format("left %.3f and right %.3f differ", L, W - R)) end
    if math.abs(B - (H - T)) > 1e-3 then fail("gaps", string.format("foot %.3f and top %.3f differ", B, H - T)) end
  end
  -- size (whole rows): the rows are the whole number of the pattern's
  -- repeats across the band that brings the cells nearest the field
  -- factor, of those at or above its floor (one row below it when none
  -- is), and the cells lie within the floor and the ceiling unless no
  -- whole number of rows does.
  if inner == "rows" then
    local _, py = Pattern.periods(p)
    local P = py * (spec.pattern_scale or 1)
    local ff, lo, ceil = Pattern.field_factor(spec, p), Pattern.factor_floor(spec, p), Pattern.FIELD_SCALE.ceil or math.huge
    local best
    for n = 1, math.ceil(we / (P * lo)) + 1 do
      local f = we / (n * P)
      if f >= lo - 1e-9 and (not best or math.abs(f - ff) < math.abs(we / (best * P) - ff) - 1e-12) then best = n end
    end
    best = best or 1
    if q.rows ~= best then fail("size", string.format("%s rows, not the %d nearest the field factor %.3f", tostring(q.rows), best, ff)) end
    local f = q.factor or 0
    local fits = false
    for n = 1, math.ceil(we / (P * lo)) + 1 do
      local g = we / (n * P)
      if g >= lo - 1e-9 and g <= ceil + 1e-9 then fits = true end
    end
    if fits and (f < lo - 1e-9 or f > ceil + 1e-9) then
      fail("size", string.format("whole rows at factor %.3f, outside the floor %.3f and the ceiling %.3f", f, lo, ceil))
    end
  end
  -- size (narrowed): a band narrowed to what the margins hold has the cells
  -- it has when that width is asked.
  if we < w - 1e-6 and we > 0 then
    local again = M.spec(p.name, we / MM, paper, edge, backdrop, margins)
    Paint.reset_resources()
    local q2 = Compose.page(again).pattern
    if math.abs((q2.size or 0) - (q.size or 0)) > 1e-6 or q2.rows ~= q.rows then
      fail("size", string.format("cells of %.3f pt (%s rows) asked %g mm, %.3f pt (%s rows) asked the %.2f mm drawn",
        q.size or 0, tostring(q.rows), wmm, q2.size or 0, tostring(q2.rows), we / MM))
    end
  end
  if inner == "rows" then
    local need = M.STRAIGHT_ROWS[p.name]
    if need and (q.cover or 0) < need then fail("straight", string.format("whole rows cover %.2f of the innermost repeat", q.cover or 0)) end
    if need then
      for side, v in pairs(inmost) do
        if math.abs(v - we) > 1e-3 then
          fail("rows", string.format("side %s's rows end %.3f pt in, not on the band's %.3f", side, v, we))
        end
      end
    end
  end
  if top == 0 then fail("top", "no cells above the text under the frame title") end
  -- dissolve: where a side has two cells' room past the band's inner edge
  -- before the text and the gap, some cells fall away into it, on every
  -- such side (whatever lies in the band elsewhere, a reservation
  -- included).
  if inner == "margin" then
    local room = { l = t[1] - Iw[1] - GAP, r = Iw[3] - t[3] - GAP, b = t[2] - Iw[2] - GAP, t = Iw[4] - t[4] - GAP }
    local past = { l = 0, r = 0, b = 0, t = 0 }
    for _, k in ipairs(q.kept) do
      local c = k.cell
      if c.x > Iw[1] and c.x < Iw[3] and c.y > Iw[2] and c.y < Iw[4] then
        local d = { l = c.x - Iw[1], r = Iw[3] - c.x, b = c.y - Iw[2], t = Iw[4] - c.y }
        local s, best = "l", d.l
        for k2, v in pairs(d) do if v < best then s, best = k2, v end end
        past[s] = past[s] + 1
      end
    end
    for side, v in pairs(room) do
      if v >= 2 * (q.size or math.huge) and past[side] == 0 then
        fail("dissolve", string.format("side %s has %.1f pt of room past the inner edge and no cell falls away into it", side, v))
      end
    end
  end
  -- warn
  local got = pt.pattern_warnings or {}
  local want = M.expected(p, wmm, edge, we, spec)
  -- A closed panel that does not fit is laid with a straight edge, and
  -- the log says so.
  if p.field_panel and (edge or Band.default_edge(p.name)) == Band.ROWS and inner == "rule" then
    want[#want + 1] = { "no closed panel fits", 1 }
  end
  for _, pw in ipairs(want) do
    local n = 0
    for _, g in ipairs(got) do if g:find(pw[1], 1, true) then n = n + 1 end end
    if n ~= pw[2] then fail("warn", string.format("'%s' given %d times, not %d", pw[1], n, pw[2])) end
  end
  for _, g in ipairs(got) do
    local known = false
    for _, pw in ipairs(want) do if g:find(pw[1], 1, true) then known = true end end
    if not known then fail("warn", "unexpected warning: " .. g) end
  end
  return fails
end

-- The sweep, over `opts` (lists that narrow it: patterns, widths, papers,
-- edges, backdrops, and narrow, the pages with narrow margins; narrow =
-- false leaves them out, narrow_only sweeps them alone); without them,
-- the pages the engine paints apart (tests/pattern_same.lua). Returns the cells
-- swept and the failures, each { invariant, where, text }.
function M.run(opts)
  opts = opts or {}
  local cells, failures = 0, {}
  local edges = opts.edges and Same.only(M.EDGES, opts.edges) or Same.edges(M.EDGES)
  for _, p in ipairs(Patterns.list) do
    if not opts.patterns or opts.patterns[p.name] then
      if opts.roomy ~= false and not opts.narrow_only then
        for _, bd in ipairs(opts.backdrops or Same.backdrops(p)) do
          cells = cells + 1
          local nc = M.ROOMY
          local where = string.format("%s %s edge=dissolve %s", p.name, nc[1], bd)
          for _, f in ipairs(M.check(p, nc[3], nc[2], "dissolve", bd, nc[4])) do
            failures[#failures + 1] = { f[1], where, f[2] }
          end
        end
      end
      if opts.narrow ~= false then
        for _, nc in ipairs(opts.narrow or M.NARROW) do
          for _, edge in ipairs(edges) do
            for _, bd in ipairs(opts.backdrops or Same.backdrops(p)) do
              cells = cells + 1
              local where = string.format("%s %s edge=%s %s", p.name, nc[1], tostring(edge or "(none)"), bd)
              for _, f in ipairs(M.check(p, nc[3], nc[2], edge, bd, nc[4])) do
                failures[#failures + 1] = { f[1], where, f[2] }
              end
            end
          end
        end
      end
      for _, wmm in ipairs(opts.narrow_only and {} or opts.widths or M.WIDTHS) do
        for _, paper in ipairs(opts.papers or M.PAPERS) do
          for _, edge in ipairs(edges) do
            for _, bd in ipairs(opts.backdrops or Same.backdrops(p)) do
              cells = cells + 1
              local where = string.format("%s %g mm %s edge=%s %s", p.name, wmm, paper[1], tostring(edge or "(none)"), bd)
              for _, f in ipairs(M.check(p, wmm, paper, edge, bd)) do
                failures[#failures + 1] = { f[1], where, f[2] }
              end
            end
          end
        end
      end
    end
  end
  return cells, failures
end

return M
