-- Nothing a pattern's cell paints lies nearer the text, the hero or the
-- paper's margin than the field keeps (tests/pattern_reach.lua measures
-- the paint itself), over every pattern x ground x edge x layout x outer
-- and hero x scale, and proof that the sweep fails when the field places
-- cells by their outline alone.
-- Split over tests/test_pattern_reach_1.lua .. _3.lua: each runs
-- run(part, parts), its share of the patterns (the sweep and its auto
-- ground on the dark backdrop) and of the mutations (tests/split.lua).
local H = dofile("tests/helper.lua")
local M = dofile("tests/pattern_reach.lua")
local Same = dofile("tests/pattern_same.lua")
local Patterns = require("flora.patterns")
local Pattern = require("flora.pattern")

local GROUNDS = { "auto", "panel", "motif", "round", "cells" }

return function(part, parts)
local S = dofile("tests/split.lua").new(part, parts, "pattern_reach")

local verbose = os.getenv("FLORA_MATRIX_VERBOSE")
local cells, want = {}, 0
for _, p in ipairs(Patterns.list) do
  S.run("pattern:" .. p.name, function()
    -- Five grounds differ on the light backdrop where the pattern has one,
    -- else one.
    want = want + (p.ground and 5 or 1) * #M.EDGES * 2 * #M.VARIANTS * 2
    local function owned(name) return name == p.name end
    local own, failures = M.run(owned)
    table.move(own, 1, #own, #cells + 1, cells)
    for _, f in ipairs(failures) do H.check(false, f) end
    -- And auto on the dark backdrop, where it lays the ground as one panel.
    local grounds = M.GROUNDS
    M.GROUNDS, M.BACKDROP = { "auto" }, "dark"
    local _, df = M.run(owned)
    M.GROUNDS, M.BACKDROP = grounds, nil
    for _, f in ipairs(df) do H.check(false, "dark: " .. f) end
  end)
end
if verbose then print(string.format("reach: %d cells (part %d of %d)", #cells, part, parts)) end
S.check(H, #cells == want, "reach cells: " .. #cells .. ", not " .. want)
-- At scale 3 the larger cells do not fit inside the small page's margin,
-- so some of those cells paint nothing; at scale 1 every cell paints.
local empty, empty1 = 0, 0
for _, c in ipairs(cells) do
  if c.points == 0 then
    empty = empty + 1
    if c.where:find("scale=1$") then empty1 = empty1 + 1; H.check(false, "reach cell painted nothing: " .. c.where) end
  end
end
if verbose then print(string.format("reach: %d cells paint nothing (%d at scale 1)", empty, empty1)) end

-- Each mutation below breaks how the field measures what it lays, and
-- runs with the precondition that measures each form again where it is
-- painted (Pattern.lays) waived; that precondition would otherwise leave
-- the mismeasured paint out, and tests/test_pattern_protect.lua proves it
-- form by form.
local function unchecked(fn, ...)
  local lays = Pattern.lays
  Pattern.lays = function() return true end
  local r = table.pack(pcall(fn, ...))
  Pattern.lays = lays
  return table.unpack(r, 1, r.n)
end

-- The field placing cells by their outline alone, as it did before their
-- ground and plates were counted: the ground squares of the dot grids
-- reach past their dots into the text.
S.run("mutant:outline-only", function()
  local footprint = Pattern.footprint
  Pattern.footprint = function(c) return { c } end
  -- The grounds laid in pieces: the panel is no part of a cell.
  local grounds = M.GROUNDS
  M.GROUNDS = Same.only(grounds, { "motif", "round", "cells" })
  local ok, _, fs = unchecked(M.run, function(n) return n == "sikku_kolam" or n == "rosette_lattice" end)
  Pattern.footprint, M.GROUNDS = footprint, grounds
  S.caught(H, "outline-only", ok and fs or nil, "the reach sweep missed cells placed by their outline alone")
end)

-- The ground's panel as it was first drawn: its side of the page edge to
-- edge, under the hero and into the margin.
S.run("mutant:panel-edge-to-edge", function()
  local panel_path = Pattern.panel_path
  Pattern.panel_path = function(f)
    local t, o = f.text, f.gap
    local x0, x1 = -2, f.W + 2
    if f.side and f.side.left and not f.side.right then x1 = t.x0 - o end
    if f.side and f.side.right and not f.side.left then x0 = t.x1 + o end
    return { { "m", x0, -2 }, { "l", x1, -2 }, { "l", x1, f.top + 2 }, { "l", x0, f.top + 2 }, { "z" } }
  end
  local grounds = M.GROUNDS
  M.GROUNDS = Same.only(grounds, { "panel" })
  local ok, _, fs = unchecked(M.run, function(n) return n == "asanoha" end)
  Pattern.panel_path, M.GROUNDS = panel_path, grounds
  S.caught(H, "panel-edge-to-edge", ok and fs or nil, "the reach sweep missed a ground panel under the hero and in the margin")
end)

-- Every way the ground is laid, a piece larger than the field measured:
-- each piece grown a third about its cell, the panel 8 pt past its edges.
-- Under ground=off nothing is laid, so there is nothing to grow, and on
-- is the panel (tests/test_pattern_same.lua).
do
  local edge_pieces = Pattern.edge_pieces
  local function grown(cmds, x, y, k)
    local out = {}
    for _, c in ipairs(cmds) do
      if type(c[1]) == "table" then out[#out + 1] = grown(c, x, y, k)
      elseif c[1] == "o" then out[#out + 1] = { "o", x + (c[2] - x) * k, y + (c[3] - y) * k, c[4] * k }
      else
        local d = { c[1] }
        for i = 2, #c, 2 do d[i], d[i + 1] = x + (c[i] - x) * k, y + (c[i + 1] - y) * k end
        out[#out + 1] = d
      end
    end
    return out
  end
  Pattern.edge_pieces = function(mode, f, info)
    local r = edge_pieces(mode, f, info)
    if r.panel then
      local p = {}
      for _, c in ipairs(r.panel) do
        if c[1] == "m" or c[1] == "l" then p[#p + 1] = { c[1], c[2] + (c[2] > f.W / 2 and 8 or -8), c[3] + (c[3] > f.top / 2 and 8 or -8) }
        else p[#p + 1] = c end
      end
      return { panel = p, drops = r.drops }
    end
    local piece = r.piece
    return { drops = r.drops, piece = function(k, path, colour)
      local q, col = piece(k, path, colour)
      if q then q = grown(q, k.cell.x, k.cell.y, 1.34) end
      return q, col
    end }
  end
  local grounds = M.GROUNDS
  for _, g in ipairs(GROUNDS) do
    S.run("mutant:ground larger:" .. g, function()
      M.GROUNDS = Same.only(grounds, { g })
      -- auto lays its ground (the panel) on a dark backdrop only.
      M.BACKDROP = g == "auto" and "dark" or nil
      local ok, _, fs = unchecked(M.run, function(n) return n == "asanoha" or n == "sikku_kolam" or n == "rosette_lattice" end)
      S.caught(H, "ground larger:" .. g, ok and fs or nil, "the reach sweep missed a ground piece larger than measured under ground=" .. g)
    end)
  end
  M.GROUNDS = grounds
  M.BACKDROP = nil
  Pattern.edge_pieces = edge_pieces
end

S.finish(H)
H.done("pattern reach " .. part)
end
