local H = dofile("tests/helper.lua")
local Settings = require("flora.settings")
local Tune = require("flora.tune")

local a = Settings.parse("header=body, tune={compose={hero=0.3}, gesture.bow_amp={0.1,0.2}}")
local b = Settings.parse("tune={compose={hero_shift=12}}")
local c = Settings.merge(a, b)
H.check(c.header == "body" and c.tune.compose.hero == 0.3
  and c.tune.compose.hero_shift == 12, "nested overrides lost sibling settings")
H.check(a.tune.compose.hero_shift == nil, "merge changed its input")
local d = Settings.merge(c, Settings.parse("tune={gesture.bow_amp={0.3,0.4}}"))
H.check(d.tune.gesture.bow_amp[1] == 0.3 and c.tune.gesture.bow_amp[1] == 0.1,
  "list replacement changed the previous settings")
for _, bad in ipairs({
  "header=unknown", "tune={unknown=1}", "tune={compose={hero=word}}",
  "tune={gesture={bow_amp={1}}}", "tune={_with=1}",
}) do
  H.check(not pcall(Settings.parse, bad), "accepted invalid settings: " .. bad)
end
local before = Tune.compose.hero
local over = { compose = { hero = 0.3 }, gesture = { bow_amp = { 0.1, 0.2 } } }
local result = Tune._with(over, function()
  H.check(Tune.compose.hero == 0.3, "override was not applied")
  return 17
end)
H.check(result == 17 and Tune.compose.hero == before, "successful render leaked tuning")
H.check(over.gesture.bow_amp[1] == 0.1, "restoration changed caller's list")
H.check(not pcall(Tune._with, over, function() error("render failure") end),
  "render failure was swallowed")
H.check(Tune.compose.hero == before, "failed render leaked tuning")
-- A cached raster ramp must remain immutable after leaving its scope,
-- including nested scopes and failure restoration.
local Serial = require("flora.serial")
local original = Serial.encode(Tune.gilt_looks.studio.gold)
local ramp = { { 0, { 1, 0, 0 } }, { 1, { 1, 0, 0 } } }
local outer, inner
Tune._with({ gilt_looks = { studio = { gold = ramp } } }, function()
  outer = Tune.gilt_looks.studio.gold
  pcall(Tune._with, { gilt_looks = { studio = { gold = { { 0, { 0, 1, 0 } }, { 1, { 0, 1, 0 } } } } } }, function()
    inner = Tune.gilt_looks.studio.gold
    error("restore nested ramp")
  end)
  H.check(Serial.encode(Tune.gilt_looks.studio.gold) == Serial.encode(ramp), "nested ramp not restored")
end)
H.check(Serial.encode(Tune.gilt_looks.studio.gold) == original, "default ramp not restored")
H.check(Serial.encode(outer) == Serial.encode(ramp), "restoration mutated memoized ramp")
H.check(inner[1][2][2] == 1, "nested restoration mutated memoized ramp")
-- Every key reaches a spec through Settings.SPEC (init.lua, garden.lua and
-- tools/preview.lua all copy with to_spec), or is one Settings.OWN names
-- as folded into others or set by each caller.
for _, k in ipairs(Settings.defined()) do
  H.check((Settings.SPEC[k] ~= nil) ~= (Settings.OWN[k] == true), "setting neither copied to the spec nor handled: " .. k)
end
do
  local set = Settings.parse("pattern=asanoha, edge=fade, outer=margin, scale=2, giltdpi=300, spin=3")
  local spec = Settings.to_spec(set, {})
  H.check(spec.pattern.asanoha == 1 and spec.pattern_edge == "fade" and spec.pattern_outer == "margin"
    and spec.pattern_scale == 2 and spec.gilt_dpi == 300 and spec.spin == 3, "to_spec misses a key")
  local back = Settings.from_spec(spec)
  H.check(back.edge == "fade" and back.scale == 2 and back.giltdpi == 300, "from_spec is not to_spec's inverse")
end
-- A fresh restyle keeps every setting but the dropped few, so a new key
-- (such as hero) survives tools/preview.lua's "fresh" without being listed.
do
  local keep = Settings.fresh_keys()
  for k in pairs(Settings.SPEC) do
    H.check((keep[k] == true) ~= (Settings.FRESH_DROPS[k] == true), "fresh neither keeps nor drops " .. k)
  end
  for k in pairs(Settings.FRESH_DROPS) do H.check(Settings.SPEC[k], "FRESH_DROPS names a key not in SPEC: " .. k) end
  H.check(keep.hero and keep.pattern and keep.ornaments and not keep.mix, "fresh keeps the wrong keys")
end
-- The pattern keys: every M.SPEC key that fills a pattern_* field is in
-- Settings.PATTERN, with a default the parser accepts, so the mixer (which
-- builds its pattern state, setup line and worker spec from the catalog's
-- pattern_keys) cannot miss one.
do
  for k, f in pairs(Settings.SPEC) do
    if f:match("^pattern_") then H.check(Settings.PATTERN[k] ~= nil, "pattern key missing from Settings.PATTERN: " .. k) end
  end
  for k, default in pairs(Settings.PATTERN) do
    H.check(Settings.SPEC[k] and Settings.SPEC[k]:match("^pattern_"), "Settings.PATTERN names a non-pattern key: " .. k)
    H.check(Settings.parse(k .. "=" .. tostring(default))[k] == default, "default of " .. k .. " does not parse")
  end
  local listed = {}
  for _, p in ipairs(require("flora.catalog").build().pattern_keys) do listed[p.key] = true end
  for k in pairs(Settings.PATTERN) do H.check(listed[k], "catalog pattern_keys lacks " .. k) end
  -- The mixer's preview carries every pattern key: pattern_preview copies
  -- each Settings.PATTERN key from the pattern parts into its spec field,
  -- so a key the preview dropped would paint in the document but not in
  -- the preview (or the reverse).
  local probe = {
    edge = "cell", hero = "rose", outer = "margin", scale = "1.5", saturation = "0.9",
    finish = "lines", bands = "line", bandwidth = "2", ground = "panel", ends = "whole",
    panels = "off", lighten = "0.2", joint = "flush", cellcolour = "single", starfill = "split",
    gapfill = "paper", alternate = "rows", glint = "on", herogilding = "on", deviant = "on", stray = "on",
  }
  local parts = { "pattern=asanoha" }
  for k, v in pairs(probe) do parts[#parts + 1] = k .. "=" .. v end
  local parsed = Settings.parse(table.concat(parts, ", "))
  local spec = Settings.pattern_preview({}, table.concat(parts, ", "), "")
  for k in pairs(Settings.PATTERN) do
    H.check(probe[k] ~= nil, "the preview probe has no value for " .. k)
    H.check(spec[Settings.SPEC[k]] == parsed[k] and parsed[k] ~= Settings.PATTERN[k],
      "pattern_preview drops or alters " .. k)
  end
end
H.done("settings")
