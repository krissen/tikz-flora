-- Pages the engine paints alike, which the heavy sweeps therefore paint
-- once (docs/testing.md, "Pages painted once"). Four rules:
--
--   no ground  a pattern without a ground lightness (p.ground) paints the
--              same field whatever `ground` says
--   ground     `on` is the panel; outside a band `auto` is the panel on a
--              dark backdrop and no ground on a light one (in a band of
--              whole cells it follows the cells, and no sweep leans on it)
--   own edge   in a band, an edge left out is the pattern's own
--              (Band.default_edge) written out
--   dark       a pattern without a ground is laid alike on both backdrops
--              (its plan and its warnings; the colours follow the page)
--
-- Alike is the same body, the same plan (pt.pattern) and the same warnings.
-- Each rule is held for every pattern it speaks of and on every sort of
-- page the sweeps leave out by it: those are listed in SORTS, dealt out in
-- turn over the patterns, and the test fails when one is not painted. Each
-- rule fails when the engine is broken so that it no longer holds.
local H = dofile("tests/helper.lua")
local S = dofile("tests/split.lua").new(1, 1, "pattern_same")
local B = dofile("tests/pattern_perimeter.lua")
local EDGES = dofile("tests/pattern_reach.lua").EDGES
local Band = require("flora.band")
local Compose = require("flora.compose")
local Inks = require("flora.inks")
local Paint = require("flora.paint")
local Patterns = require("flora.patterns")
local Pattern = require("flora.pattern")
local Settings = require("flora.settings")

-- The sorts of page the sweeps lean on each rule for, one list a setting.
-- "none" is the setting left out. figure: the field to the paper's edge,
-- inside its margin, or round a hero. weave: a pattern that reweaves its
-- edge drawn once, and woven (tests/pattern_matrix.lua's M.reweave). size:
-- the page as it is and twice as large (tests/pattern_protect.lua's two).
local LAYOUTS = { "left", "right", "centered", "surround" }
local FIGURES = { "bleed", "margin", "hero" }
local GROUND = { edge = EDGES, layout = LAYOUTS, figure = FIGURES, scale = { 1, 3, 2, 4 }, ends = { "none", "cut", "closed" },
  colourway = { "tsuki-mi", "ember", "usu-zumi", "winter" }, density = { 10, 2, 1 }, reserve = { "none", "one" },
  size = { 1, 2 }, grow = { "none", 0.5 }, weave = { "once", "woven" } }
local SORTS = {
  ["no ground"] = { bd = { "light", "dark" }, edge = EDGES, layout = LAYOUTS, figure = FIGURES, scale = { 1, 3 }, finish = { "filled", "lines" },
    ends = { "none", "cut", "closed" }, colourway = Inks.colourway_order, density = { 10, 1 }, weave = { "none", "once", "woven" } },
  ["ground, light"] = GROUND,
  ["ground, dark"] = GROUND,
  dark = { edge = EDGES, layout = LAYOUTS, ends = { "none", "whole", "cut", "closed" }, density = { 10, 1 }, seed = { 1, 2, 3, 4, 5, 6 },
    weave = { "none", "once", "woven" } },
  ["dark, band"] = { edge = { "none", table.unpack(B.EDGES, 2) }, width = B.WIDTHS, paper = { "16:9", "4:3", "A4" },
    page = { "plain", "narrow 1", "narrow 2", "roomy" } },
  ["own edge"] = { width = B.WIDTHS, paper = { "16:9", "4:3", "A4" }, bd = { "light", "dark" }, page = { "plain", "narrow 1", "narrow 2" } },
}
local seen = {}
local function saw(rule, o)
  for k, v in pairs(o) do seen[rule .. " " .. k .. "=" .. tostring(v)] = true end
end
local function deal(list, n) return list[n % #list + 1] end

-- What of the plan only names the ground the page asked for; the panel is
-- compared on its own where both pages ask for the same.
local LABEL = { ground_edge = true, ground_panel = true, panel = true }

-- `v` as text, its keys in order, without functions: a plan to compare. A
-- key that is a cell (onpage) goes by the number the cell was written
-- under, or by its place when a reweave drew over it.
local function text(v, ids, out)
  if type(v) ~= "table" then out[#out + 1] = tostring(v); return end
  if ids[v] then out[#out + 1] = "@" .. ids[v]; return end
  ids.n = ids.n + 1
  ids[v] = ids.n
  local n, listed = #out, 0
  for _, x in ipairs(v) do
    listed = listed + 1
    if type(x) == "table" then text(x, ids, out); n = #out else n = n + 1; out[n] = tostring(x) end
    n = n + 1
    out[n] = ","
  end
  local all = 0
  for _ in pairs(v) do all = all + 1 end
  if all == listed then return end -- a list, as most of a plan is
  local keys, cells = {}, {}
  for k, x in pairs(v) do
    if type(k) == "string" and not LABEL[k] and type(x) ~= "function" then keys[#keys + 1] = k end
    if type(k) == "table" then cells[#cells + 1] = (ids[k] or string.format("%.9g,%.9g", k.x, k.y)) .. "=" .. tostring(x) end
  end
  table.sort(cells)
  out[#out + 1] = table.concat(cells, ";")
  table.sort(keys)
  for _, k in ipairs(keys) do out[#out + 1] = k .. "="; text(v[k], ids, out); out[#out + 1] = ";" end
end

-- A key beside a list is written however the table was filled: one made
-- with room for nothing keeps its list among its keys, in any order.
for k = 1, 50 do
  local t, out = { a = nil, b = nil, c = nil, d = nil }, {}
  t["k" .. k] = "beside"
  for i = 1, 3 do t[i] = i end
  text(t, { n = 0 }, out)
  H.check(table.concat(out):find("beside", 1, true), "text: k" .. k .. " beside a list is left out")
end

local pages = 0
local function paint(spec)
  Paint.reset_resources()
  pages = pages + 1
  local pt = Compose.page(spec)
  local plan, panel = {}, {}
  text(pt.pattern, { n = 0 }, plan)
  text({ pt.pattern.ground_edge, pt.pattern.panel or "none" }, { n = 0 }, panel)
  return { body = pt:body(), plan = table.concat(plan), panel = table.concat(panel), warnings = table.concat(pt.pattern_warnings or {}, "\n") }
end

-- The reach sweep's page with the settings of `o` (SORTS' keys), pattern
-- `p`, its ground and backdrop.
local function field(p, o, ground, bd)
  local z = o.size or 1
  local spec = { width = 360 * z, height = 270 * z, text = { x0 = 120 * z, y0 = 40 * z, x1 = 330 * z, y1 = 230 * z }, seed = o.seed or 7 }
  Settings.to_spec(Settings.parse("colourway=" .. (o.colourway or "tsuki-mi")), spec)
  spec.layout, spec.pattern, spec.mix = o.layout, { [p.name] = 1 }, { density = o.density or 10 }
  spec.backdrop = bd == "dark" and "dark" or nil
  spec.pattern_ground, spec.pattern_edge, spec.pattern_scale, spec.pattern_finish = ground, o.edge, o.scale, o.finish
  spec.pattern_ends = o.ends ~= "none" and o.ends or nil
  spec.pattern_outer, spec.pattern_hero = o.figure == "margin" and "margin" or nil, o.figure == "hero" and "rose" or nil
  if o.weave == "once" then spec.pattern_opts = { reweave = false } elseif o.weave == "woven" then spec.pattern_opts = { reweave = true } end
  if o.layout == "surround" then -- ten rows, as the reach and protect sweeps have
    spec.lines = {}
    for k = 0, 9 do spec.lines[k + 1] = { x0 = 120 * z, x1 = (330 - (k % 3) * 40) * z, y0 = (210 - k * 17) * z, y1 = (220 - k * 17) * z } end
  end
  if o.grow ~= "none" then spec.grow = o.grow end
  if o.reserve == "one" then spec.reserve = { { 56, 131, 64, 139 } } end
  return paint(spec)
end

-- A page with a band (tests/pattern_perimeter.lua's), of sort `page`.
local function band(p, page, w, paper, edge, bd)
  local at = page == "roomy" and B.ROOMY or B.NARROW[tonumber(page:match("%d"))]
  if at then return paint(B.spec(p.name, at[3], at[2], edge, bd, at[4])) end
  return paint(B.spec(p.name, w, paper, edge, bd))
end

-- The rules over the patterns (or `rule` over the pattern `only`): the
-- pairs of pages that are not alike.
local function unlike(rule, only)
  local out = {}
  local function on(name) return not rule or rule == name end
  -- `parts`: what is compared besides the plan and the warnings.
  local function alike(sort, p, o, what, a, b, parts)
    saw(sort, o)
    for _, k in ipairs({ "plan", "warnings", table.unpack(parts) }) do
      if a[k] ~= b[k] then
        local at = {}
        for d, v in pairs(o) do at[#at + 1] = d .. "=" .. tostring(v) end
        table.sort(at)
        out[#out + 1] = string.format("%s: %s %s, %s: another %s", sort, p.name, table.concat(at, " "), what, k)
      end
    end
  end
  local bare = 0
  for i, p in ipairs(Patterns.list) do
    if not p.ground then bare = bare + 1 end
    if not only or only == p.name then
      if p.ground then
        for k, edge in ipairs(on("ground") and EDGES or {}) do
          -- Backdrops in turn, the other settings by the pages on each.
          local n = 5 * (i - bare) + k
          local bd, m = n % 2 == 0 and "light" or "dark", n // 2
          local o = { edge = edge, layout = deal(LAYOUTS, m), figure = deal(FIGURES, m), scale = deal(GROUND.scale, m // 2),
            ends = deal(GROUND.ends, m + 1), colourway = deal(GROUND.colourway, m + 1), density = deal(GROUND.density, m // 2),
            reserve = deal(GROUND.reserve, m // 3), grow = deal(GROUND.grow, m // 2),
            weave = p.reweave and deal(GROUND.weave, m) or nil }
          o.size = o.scale == 4 and 2 or 1 -- as protect paints it, and no more cells
          local sort = "ground, " .. bd
          local auto, panel = field(p, o, "auto", bd), field(p, o, "panel", bd)
          alike(sort, p, o, "on against panel", field(p, o, "on", bd), panel, { "body", "panel" })
          if bd == "dark" then alike(sort, p, o, "auto against panel", auto, panel, { "body", "panel" })
          else alike(sort, p, o, "auto against off", auto, field(p, o, "off", bd), { "body" }) end
        end
      else
        for j, ground in ipairs(on("no ground") and { "auto", "on", "panel", "motif", "round", "cells" } or {}) do
          local n, sorts = 7 * bare + j, SORTS["no ground"]
          local o = { bd = deal(sorts.bd, n), edge = deal(EDGES, n), layout = deal(LAYOUTS, n // 2), figure = deal(FIGURES, n), scale = deal(sorts.scale, n // 3),
            finish = deal(sorts.finish, n // 4), ends = deal(sorts.ends, n // 5), colourway = deal(sorts.colourway, n // 2),
            density = deal(sorts.density, n // 3), weave = p.reweave and deal(sorts.weave, n) or nil }
          alike("no ground", p, o, ground .. " against off", field(p, o, ground, o.bd), field(p, o, "off", o.bd), { "body" })
        end
        -- The sweeps that lean on the backdrops' rule in a field are over the
        -- patterns that weave: more pages of those.
        for j = 1, on("dark") and (p.reweave and 6 or 1) or 0 do
          local n, sorts = bare + j, SORTS.dark
          local o = { edge = deal(EDGES, n), layout = deal(LAYOUTS, n), ends = deal(sorts.ends, n // 2), density = deal(sorts.density, n), seed = deal(sorts.seed, n),
            weave = p.reweave and deal(sorts.weave, j) or nil }
          alike("dark", p, o, "dark against light", field(p, o, "auto", "dark"), field(p, o, "auto", "light"), { "panel" })
        end
        for j = 0, on("dark") and 1 or -1 do
          local sorts = SORTS["dark, band"]
          local o = { edge = deal(sorts.edge, bare + j), page = "plain", width = deal(B.WIDTHS, bare), paper = deal(sorts.paper, bare // 3) }
          if j == 1 then o = { edge = o.edge, page = deal(sorts.page, bare % 3 + 1) } end
          if o.page == "roomy" then o.edge = "dissolve" end
          local edge, paper = o.edge ~= "none" and o.edge or false, deal(B.PAPERS, bare // 3)
          alike("dark, band", p, o, "dark against light", band(p, o.page, o.width, paper, edge, "dark"), band(p, o.page, o.width, paper, edge, "light"), { "panel" })
        end
      end
      local paper = deal(B.PAPERS, i // #B.WIDTHS)
      -- The narrow page on A4, a 40 mm band, costs most: every fourth pattern.
      for _, o in ipairs(on("own edge") and { { page = "plain", width = deal(B.WIDTHS, i), paper = paper[1], bd = i % 2 == 0 and "light" or "dark" },
        { page = i % 4 == 0 and "narrow 1" or "narrow 2", bd = i % 3 == 0 and "dark" or "light" } } or {}) do
        alike("own edge", p, o, "left out against written", band(p, o.page, o.width, paper, false, o.bd),
          band(p, o.page, o.width, paper, Band.default_edge(p.name), o.bd), { "body", "panel" })
      end
    end
  end
  return out
end

for _, f in ipairs(unlike()) do H.check(false, "pages painted alike no longer are: " .. f) end
if os.getenv("FLORA_MATRIX_VERBOSE") then print(string.format("pages painted alike: %d pages", pages)) end
for rule, sorts in pairs(SORTS) do
  for k, list in pairs(sorts) do
    for _, v in ipairs(list) do
      local at = rule .. " " .. k .. "=" .. tostring(v)
      H.check(seen[at], "no page painted for the rule " .. at)
    end
  end
end

-- Each rule broken in the engine: the check must say so, by that rule, and
-- by the rule in a field and in a band each where it is held in both.
local function caught(rule, name, only, mutate)
  local undo = mutate()
  local ok, fs = pcall(unlike, rule, only)
  undo()
  local n = math.huge
  for _, sort in ipairs(rule == "dark" and { "dark:", "dark, band:" } or { rule }) do
    local by = 0
    for _, f in ipairs(ok and fs or {}) do if f:find(sort, 1, true) == 1 then by = by + 1 end end
    n = math.min(n, by)
  end
  S.caught(H, name, ok and fs or nil, "mutation " .. name .. ": the rule '" .. rule .. "' does not fail", n)
end
-- A line of pattern.lua's source changed.
local function line(old, new)
  return function()
    local real = package.loaded["flora.pattern"]
    local f = assert(io.open("lua/flora/pattern.lua"))
    local src = f:read("a")
    f:close()
    local i, j = src:find(old, 1, true)
    H.check(i ~= nil, "mutation: the line is gone from pattern.lua: " .. old)
    if i then package.loaded["flora.pattern"] = assert(load(src:sub(1, i - 1) .. new .. src:sub(j + 1), "@pattern.lua (mutated)"))() end
    return function() package.loaded["flora.pattern"] = real end
  end
end
local LAID = "if has and not lines and p.ground and wants then"
caught("no ground", "a ground under every pattern", "kikko", line(LAID, "if not lines and wants then"))
caught("no ground", "a ground without a lightness", "cosmatesque", line(LAID, "if has and not lines and wants then"))
caught("ground", "on not read as the panel", "asanoha", line('if g == "on" then return "panel" end', ""))
caught("ground", "auto laid on a light backdrop", "asanoha", line('gmode ~= "off" and not (gmode == "auto" and not bd)', 'gmode ~= "off"'))
caught("ground", "auto laid by the cell", "asanoha", line('ground_edges = { auto = "panel"', 'ground_edges = { auto = "cells"'))
caught("own edge", "an edge left out is border", "asanoha", line("local edge = given or Band.default_edge(p.name)", 'local edge = given or "border"'))
caught("own edge", "a narrowed band told only of an edge written out", "kikko", line("M.warn(pt, M.narrowed(asked, side, w))",
  "if given then M.warn(pt, M.narrowed(asked, side, w)) end"))
caught("dark", "larger cells on a dark backdrop", "kikko", function()
  local factor = Pattern.field_factor
  ---@diagnostic disable-next-line: duplicate-set-field
  Pattern.field_factor = function(spec, p) return factor(spec, p) * (spec.backdrop and 1.1 or 1) end
  return function() Pattern.field_factor = factor end
end)

S.finish(H)
H.done("pattern same")
