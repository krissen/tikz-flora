-- Pages the engine paints alike, which the heavy sweeps therefore paint
-- once (docs/testing.md, "Pages painted once"). Four rules:
--
--   no ground  a pattern without a ground lightness (p.ground) paints the
--              same page whatever `ground` says
--   ground     `on` is the panel; `auto` is the panel on a dark backdrop
--              and no ground on a light one
--   own edge   in a band, an edge left out is the pattern's own
--              (Band.default_edge) written out
--   dark       a pattern without a ground is laid alike on both backdrops
--              (its plan and its warnings; the colours follow the page)
--
-- Alike is the same body, the same pixels of raster gilt, the same plan
-- (pt.pattern) and the same warnings. Each rule is held for every pattern
-- it speaks of and under every edge the page can have, but not for every
-- pattern under every edge on both backdrops: those are dealt out in turn.
-- Each rule fails when the engine is broken so that it no longer holds.
local H = dofile("tests/helper.lua")
local S = dofile("tests/split.lua").new(1, 1, "pattern_same")
local B = dofile("tests/pattern_perimeter.lua")
local EDGES = dofile("tests/pattern_reach.lua").EDGES
local Band = require("flora.band")
local Compose = require("flora.compose")
local Paint = require("flora.paint")
local Patterns = require("flora.patterns")
local Pattern = require("flora.pattern")

-- What of the plan only names the ground the page asked for.
local LABEL = { ground_edge = true, ground_panel = true, panel = true }

-- `v` as text, its keys in order, without functions: a plan to compare.
local function text(v, seen, out)
  if type(v) ~= "table" then out[#out + 1] = tostring(v); return end
  if seen[v] then out[#out + 1] = "@" .. seen[v]; return end
  seen.n = seen.n + 1
  seen[v] = seen.n
  for _, x in ipairs(v) do text(x, seen, out); out[#out + 1] = "," end
  local keys = {}
  for k in pairs(v) do if type(k) == "string" and not LABEL[k] and type(v[k]) ~= "function" then keys[#keys + 1] = k end end
  table.sort(keys)
  for _, k in ipairs(keys) do out[#out + 1] = k .. "="; text(v[k], seen, out); out[#out + 1] = ";" end
end

local pages = 0
local function paint(spec)
  Paint.reset_resources()
  pages = pages + 1
  local pt = Compose.page(spec)
  local body, plan = { pt:body() }, {}
  for _, x in ipairs(Paint.resources().xobjects) do
    if x.image then body[#body + 1] = md5.sum(x.image.rgb) .. md5.sum(x.image.alpha) end
  end
  text(pt.pattern, { n = 0 }, plan)
  return { body = table.concat(body, "\n"), plan = table.concat(plan), warnings = table.concat(pt.pattern_warnings or {}, "\n") }
end

-- The reach sweep's page, where the field comes nearest the text.
local function field(name, ground, edge, bd)
  return paint({ width = 360, height = 270, text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, seed = 7, layout = "left",
    pattern = { [name] = 1 }, pattern_ground = ground, pattern_edge = edge, mix = { density = 10 }, backdrop = bd == "dark" and "dark" or nil })
end

-- The rules over the patterns (or `only`, one of them): the pairs of pages
-- that are not alike.
local function unlike(only)
  local out = {}
  local function alike(what, a, b, parts)
    for _, k in ipairs(parts or { "body", "plan", "warnings" }) do
      if a[k] ~= b[k] then out[#out + 1] = what .. ": another " .. k end
    end
  end
  local BACKDROPS = { "light", "dark" }
  local bare = 0
  for i, p in ipairs(Patterns.list) do
    if not p.ground then bare = bare + 1 end
    if not only or only == p.name then
      if p.ground then
        for k, edge in ipairs(EDGES) do
          local bd = BACKDROPS[(i - bare + k) % 2 + 1]
          local at = string.format("ground: %s edge=%s %s, ", p.name, edge, bd)
          local auto, panel = field(p.name, "auto", edge, bd), field(p.name, "panel", edge, bd)
          alike(at .. "on against panel", field(p.name, "on", edge, bd), panel)
          if bd == "dark" then alike(at .. "auto against panel", auto, panel)
          else alike(at .. "auto against off", auto, field(p.name, "off", edge, bd)) end
        end
      else
        for j, ground in ipairs({ "auto", "on", "panel", "motif", "round", "cells" }) do
          local edge, bd = EDGES[(bare + j) % #EDGES + 1], BACKDROPS[(bare + j) % 2 + 1]
          alike(string.format("no ground: %s edge=%s %s, %s against off", p.name, edge, bd, ground), field(p.name, ground, edge, bd), field(p.name, "off", edge, bd))
        end
        local edge = EDGES[bare % #EDGES + 1]
        alike(string.format("dark: %s edge=%s, a field", p.name, edge), field(p.name, "auto", edge, "dark"), field(p.name, "auto", edge, "light"), { "plan", "warnings" })
        edge = B.EDGES[bare % #B.EDGES + 1]
        local function band(bd) return paint(B.spec(p.name, 12, B.PAPERS[1], edge, bd)) end
        alike(string.format("dark: %s edge=%s, a band", p.name, tostring(edge)), band("dark"), band("light"), { "plan", "warnings" })
      end
      local w, paper, bd = B.WIDTHS[i % #B.WIDTHS + 1], B.PAPERS[i // #B.WIDTHS % #B.PAPERS + 1], BACKDROPS[i % 2 + 1]
      alike(string.format("own edge: %s %d mm %s %s", p.name, w, paper[1], bd), paint(B.spec(p.name, w, paper, false, bd)),
        paint(B.spec(p.name, w, paper, Band.default_edge(p.name), bd)))
    end
  end
  return out
end

for _, f in ipairs(unlike()) do H.check(false, "pages painted alike no longer are: " .. f) end
H.check(pages > 0, "no page painted")
if os.getenv("FLORA_MATRIX_VERBOSE") then print(string.format("pages painted alike: %d pages", pages)) end

-- Each rule broken in the engine: the check must say so, by that rule.
local function caught(rule, name, only, mutate)
  local undo = mutate()
  local ok, fs = pcall(unlike, only)
  undo()
  local n = 0
  for _, f in ipairs(ok and fs or {}) do if f:find(rule .. ":", 1, true) == 1 then n = n + 1 end end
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
caught("dark", "larger cells on a dark backdrop", "kikko", function()
  local factor = Pattern.field_factor
  ---@diagnostic disable-next-line: duplicate-set-field
  Pattern.field_factor = function(spec, p) return factor(spec, p) * (spec.backdrop and 1.1 or 1) end
  return function() Pattern.field_factor = factor end
end)

S.finish(H)
H.done("pattern same")
