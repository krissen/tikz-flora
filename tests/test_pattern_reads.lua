-- The catalog's per-pattern `reads` (lua/flora/catalog.lua) against what
-- the painters actually do, over a matrix of pages: each pattern is
-- painted at left and perimeter, light and dark, with and without one
-- key at a time (two seeds for the seed-drawn keys), and again under
-- opener keys (a hero present, edge=border, edge=guilloche,
-- finish=lines) that can open a key the plain page leaves shut. The
-- requirement is protective: a key that changes any page in the matrix
-- must stand in reads (and a glint mode that changes any page must be
-- offered), except the clauses visibility.js carries (saturation,
-- lighten and finish reach the hero motif, and the guilloche band
-- painted in the role colours, where reads leaves them out, tested in
-- panel-visibility.mjs); separately, a key in reads must change some
-- page in the matrix. The matrix is deliberately small (240x180) so the
-- suite stays near a minute: layouts left/perimeter (band behaviour
-- included), both backdrops, seed 7 (seed 8 additionally for the
-- seed-drawn touches).
--
--   texlua tests/test_pattern_reads.lua        (via tools/test.sh pattern_reads)

package.path = "./lua/?.lua;" .. package.path
local Compose = require("flora.compose")
local Settings = require("flora.settings")
local Paint = require("flora.paint")
local Catalog = require("flora.catalog").build()

local failures = 0
local function check(cond, msg)
  if not cond then
    failures = failures + 1
    io.stderr:write("FAIL: ", msg, "\n")
  end
end

local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copy(x) end
  return t
end

local SPEC = { width = 240, height = 180, text = { x0 = 90, y0 = 50, x1 = 210, y1 = 160 }, seed = 7, layout = "left" }
local function text_of(v, depth)
  if type(v) ~= "table" then return type(v) == "string" and v or tostring(v) end
  if depth > 12 then return "<deep>" end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local out = {}
  for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. text_of(v[k], depth + 1) end
  return "{" .. table.concat(out, ",") .. "}"
end
local function paint(set)
  local s = copy(SPEC)
  Paint.reset_resources()
  local ok, err = pcall(function()
    local st = Settings.parse(set)
    Settings.to_spec(st, s)
    for k, f in pairs({ layout = "layout", seed = "seed", header = "header", spin = "spin" }) do
      if st[k] ~= nil then s[f] = st[k] end
    end
    local pt = Compose.page(s)
    return pt:body() .. "\n--resources " .. text_of(Paint.resources(), 0)
  end)
  return ok and err or nil
end

-- One probe value per key (non-default where the catalog has choices);
-- ground is probed on a dark page (auto lays it there only).
local PROBES = {
  edge = "border", outer = "margin", scale = "1.6", saturation = "1", lighten = "0.35",
  bands = "line", bandwidth = "2.5",
  ends = "whole", panels = "off", starfill = "split", gapfill = "paper", alternate = "rows",
  joint = "frame", cellcolour = "single", deviant = "on", stray = "on", hero = "rosette",
}
local SEEDED = { deviant = true, stray = true }
local GLINT_MODES = { "on", "cells", "knobs" } -- core: width-thresholded, see below

for _, p in ipairs(Catalog.patterns) do
  local reads = {}
  for _, k in ipairs(p.reads or {}) do reads[k] = true end
  local glint_offered = {}
  for _, m in ipairs(p.glint or {}) do glint_offered[m] = true end
  local effect = {}   -- key -> changed somewhere in the matrix
  local geffect = {}  -- glint mode -> changed somewhere
  for _, layout in ipairs({ "left", "perimeter" }) do
    for _, bd in ipairs({ "light", "dark" }) do
      local base_set = "pattern=" .. p.name .. ", layout=" .. layout .. (bd == "dark" and ", backdrop=dark" or "")
      for _, seed in ipairs({ 0, 8 }) do
        local bs = seed == 0 and base_set or (base_set .. ", seed=" .. seed)
        local base = paint(bs)
        if not base then
          check(false, p.name .. ": the base page does not paint at " .. layout .. "/" .. bd)
        else
          for key, v in pairs(PROBES) do
            if seed == 8 and not SEEDED[key] then goto next_probe end
            if paint(bs .. ", " .. key .. "=" .. v) ~= base then effect[key] = true end
            ::next_probe::
          end
          -- ground, probed against its dark page
          if bd == "dark" and seed == 0 then
            if paint(bs .. ", ground=off") ~= base then effect.ground = true end
          end
          -- finish: lacquer where offered, else lines
          local fv = "lines"
          for _, f in ipairs(p.finishes or {}) do if f == "lacquer" then fv = "lacquer" end end
          if seed == 0 and paint(bs .. ", finish=" .. fv) ~= base then effect.finish = true end
          for _, mode in ipairs(GLINT_MODES) do
            if seed == 8 or mode == "on" then
              if paint(bs .. ", glint=" .. mode) ~= base then geffect[mode] = true end
            end
          end
        end
      end
    end
  end
  -- Openers: another key set can open a key the plain page leaves shut
  -- (a hero present, edge=border, edge=guilloche, finish=lines). An
  -- effect under an opener must be listed too — except
  -- saturation/lighten/finish under a hero or the guilloche edge, which
  -- visibility.js carries as its hero and guilloche clauses.
  for _, opener in ipairs({ ", hero=rosette", ", edge=border", ", edge=guilloche", ", finish=lines" }) do
    local carried = opener == ", hero=rosette" or opener == ", edge=guilloche"
    local bs = "pattern=" .. p.name .. opener
    local base = paint(bs)
    if base then
      for key, v in pairs(PROBES) do
        if carried and (key == "saturation" or key == "lighten" or key == "finish") then goto next_combo end
        if opener == ", finish=lines" and key == "finish" then goto next_combo end
        if paint(bs .. ", " .. key .. "=" .. v) ~= base then effect[key] = true end
        ::next_combo::
      end
      if not carried then
        local fv = "lines"
        for _, f in ipairs(p.finishes or {}) do if f == "lacquer" then fv = "lacquer" end end
        if opener ~= ", finish=lines" and paint(bs .. ", finish=" .. fv) ~= base then effect.finish = true end
      end
      for _, mode in ipairs(GLINT_MODES) do
        if paint(bs .. ", glint=" .. mode) ~= base then geffect[mode] = true end
      end
    end
  end
  -- One-sided requirement, both ways over the matrix: an effect anywhere
  -- must be listed, and a listing must have an effect somewhere.
  for key in pairs(PROBES) do
    check((effect[key] == true) == (reads[key] == true),
      string.format("%s: %s effect=%s, catalog reads=%s", p.name, key, tostring(effect[key] == true), tostring(reads[key] == true)))
  end
  check((effect.ground == true) == (reads.ground == true),
    string.format("%s: ground effect=%s, catalog reads=%s", p.name, tostring(effect.ground == true), tostring(reads.ground == true)))
  check((effect.finish == true) == (reads.finish == true),
    string.format("%s: finish effect=%s, catalog reads=%s", p.name, tostring(effect.finish == true), tostring(reads.finish == true)))
  for _, mode in ipairs(GLINT_MODES) do
    check((geffect[mode] == true) == (glint_offered[mode] == true),
      string.format("%s: glint=%s effect=%s, catalog offers=%s", p.name, mode, tostring(geffect[mode] == true), tostring(glint_offered[mode] == true)))
  end
end

if failures > 0 then
  io.stderr:write(failures, " failure(s)\n")
  os.exit(1)
end
print("pattern reads: catalog and painters agree over the matrix")
