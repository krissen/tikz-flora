-- The catalog's per-pattern `reads` (lua/flora/catalog.lua) against what
-- the painters actually do: each pattern is painted on a small page with
-- and without one key at a time, and the key must change the page exactly
-- where the catalog lists it (glint per mode). Fails when the catalog and
-- the engine drift apart.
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

local SPEC = { width = 300, height = 220, text = { x0 = 110, y0 = 60, x1 = 260, y1 = 190 }, seed = 7, layout = "left" }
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
  if not ok then return nil, tostring(err) end
  return err
end

-- One probe value per key (non-default where the catalog has choices).
local PROBES = {
  edge = "cell", outer = "margin", scale = "1.6", saturation = "1", lighten = "0.35",
  bands = "line", bandwidth = "2.5",
  ends = "whole", panels = "off", starfill = "split", gapfill = "paper", alternate = "rows",
  joint = "frame", cellcolour = "single", deviant = "on", stray = "on", hero = "rosette",
}
local GLINT_MODES = { "on", "cells", "knobs", "core" }

for _, p in ipairs(Catalog.patterns) do
  local base_set = "pattern=" .. p.name
  local base = paint(base_set)
  if not base then
    check(false, p.name .. ": the base page does not paint")
  else
    local reads = {}
    for _, k in ipairs(p.reads or {}) do reads[k] = true end
    for key, v in pairs(PROBES) do
      local body = paint(base_set .. ", " .. key .. "=" .. v)
      local changed = body ~= nil and body ~= base
      check(changed == (reads[key] == true),
        string.format("%s: %s=%s changed=%s, catalog reads=%s", p.name, key, v, tostring(changed), tostring(reads[key] == true)))
    end
    -- ground: auto lays it on a dark backdrop only, so off is probed there.
    local gdark = paint(base_set .. ", backdrop=dark")
    local goff = paint(base_set .. ", backdrop=dark, ground=off")
    check((goff ~= nil and goff ~= gdark) == (reads.ground == true),
      string.format("%s: ground=off(dark) changed=%s, catalog reads=%s", p.name, tostring(goff ~= nil and goff ~= gdark), tostring(reads.ground == true)))
    -- finish: lacquer where the pattern takes it, else lines.
    local fv = "lines"
    for _, f in ipairs(p.finishes or {}) do if f == "lacquer" then fv = "lacquer" end end
    local fbody = paint(base_set .. ", finish=" .. fv)
    check((fbody ~= nil and fbody ~= base) == (reads.finish == true),
      string.format("%s: finish=%s changed=%s, catalog reads=%s", p.name, fv, tostring(fbody ~= nil and fbody ~= base), tostring(reads.finish == true)))
    for _, mode in ipairs(GLINT_MODES) do
      -- glint=core only lays where a band core is wide enough
      -- (pattern_touches.lua's CORE_MIN warning), so it is not
      -- effect-checked here; the catalog offers it wherever the
      -- touches module does not gate it out.
      if mode == "core" then goto continue end
      local body = paint(base_set .. ", glint=" .. mode)
      local changed = body ~= nil and body ~= base
      local offered = false
      for _, m in ipairs(p.glint or {}) do if m == mode then offered = true end end
      check(changed == offered,
        string.format("%s: glint=%s changed=%s, catalog offers=%s", p.name, mode, tostring(changed), tostring(offered)))
      ::continue::
    end
  end
end

if failures > 0 then
  io.stderr:write(failures, " failure(s)\n")
  os.exit(1)
end
print("pattern reads: catalog and painters agree")
