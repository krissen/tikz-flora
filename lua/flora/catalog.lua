-- Every option the package offers, as data read from the modules that
-- define them: the settings (settings.lua), layouts (frames.lua), the
-- mix's kinds, leaf shapes and bloom styles (mix.lua, tune.lua's docs),
-- ornaments by place (ornaments.lua), palette parts, inks and colourways
-- (inks.lua), the gilt looks and their keys (gilt_look.lua) and the
-- lettering's styles and inks (letters.lua). The site's mixer and the
-- guide's reference are made from it, so they list what the code accepts.

local Tune = require("flora.tune")

local M = {}

local function doc(path)
  local d = Tune._doc[path] or {}
  return d[1] or path, d[2] or ""
end

local function hex(rgb)
  local function b(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
  return string.format("#%02x%02x%02x", b(rgb[1]), b(rgb[2]), b(rgb[3]))
end

-- The mix's kinds in the groups the mixer shows them.
M.mix_groups = {
  { "Blooms", { "bloom", "soft", "lily", "ghost", "umbel" } },
  { "Sprays and foliage", { "cyme", "gyps", "sprays", "curls", "leaves", "leaflets" } },
  { "Leaf shapes", { "feather", "acanthus", "lance" } },
  { "Bloom styles", { "fan", "round" } },
  { "Visitors", { "bee", "butterfly", "bird", "snail" } },
  { "Overall", { "density" } },
}

function M.build()
  local Settings = require("flora.settings")
  local Frames = require("flora.frames")
  local Inks = require("flora.inks")
  local Orn = require("flora.ornaments")
  local Look = require("flora.gilt_look")
  local Letters = require("flora.letters")
  local Mix = require("flora.mix")
  local c = {}

  c.settings = {}
  for _, a in ipairs(Settings.about) do c.settings[#c.settings + 1] = { key = a[1], values = a[2], about = a[3] } end

  c.pattern_keys = {}
  for _, a in ipairs(Settings.about) do
    local d = Settings.PATTERN[a[1]]
    if d ~= nil then c.pattern_keys[#c.pattern_keys + 1] = { key = a[1], default = d } end
  end

  c.layouts = {}
  for _, k in ipairs(Frames.order) do c.layouts[#c.layouts + 1] = { name = k, about = Frames.about[k] } end

  c.mix = {}
  for _, g in ipairs(M.mix_groups) do
    local kinds = {}
    for _, k in ipairs(g[2]) do
      local label, about = doc("mix." .. k)
      kinds[#kinds + 1] = { key = k, label = label, about = about, default = Mix.weight(nil, k) }
    end
    c.mix[#c.mix + 1] = { group = g[1], kinds = kinds }
  end

  c.ornaments = {}
  for _, slot in ipairs(Orn.slot_order) do
    local s, kinds = Orn.slots[slot], {}
    for _, k in ipairs(Orn.of(slot)) do kinds[#kinds + 1] = { key = k.name, label = k.label, default = Orn.weight(nil, k.name) } end
    c.ornaments[#c.ornaments + 1] = { slot = slot, label = s.label, about = s.desc, kinds = kinds }
  end

  c.patterns = {}
  local Touches = require("flora.pattern_touches")
  for _, p in ipairs(require("flora.patterns").list) do
    -- The finishes it takes (lacquer only on a pattern with a ground), so
    -- the mixer offers only those.
    -- Which pattern keys the pattern's painter can use, derived from the
    -- engine's own tables: the touches' no-cell/no-centre/no-node sets,
    -- and the choices the pattern definition itself names (its ends,
    -- panels, star choices, joint and cellcolour). The generic keys every
    -- painter reads through pattern.lua's own options are listed first.
    -- tests/test_pattern_reads.lua paints each pattern and fails when
    -- this list and the painter disagree.
    local reads = { "pattern", "edge", "hero", "outer", "scale", "patternpalette" }
    local function put(k) reads[#reads + 1] = k end
    -- Saturation and lighten reach a pattern's fills through role_inks'
    -- shares (pattern.lua:581,603); these painters take their cell
    -- colours outside those shares, so the keys reach only the hero
    -- motif there (tests/test_pattern_reads.lua paints it; asanoha's
    -- saturation still reaches its fills on a dark page, so it stays).
    local NO_SHARE = { celtic_knot = true, overlapping_circles = true, truchet = true }
    if not NO_SHARE[p.name] then put("saturation") end
    local NO_LIGHT = { asanoha = true, celtic_knot = true, overlapping_circles = true, truchet = true }
    if not NO_LIGHT[p.name] then put("lighten") end
    -- Bandwidth sizes a pattern's own band turns (truchet's hairpins,
    -- pat_truchet.lua; cosmatesque's frame line under joint=frame,
    -- pat_cosmatesque.lua) and the generic band ink (pattern.lua:690);
    -- cosmatesque's stones otherwise take no band width.
    if p.name ~= "cosmatesque" then put("bandwidth") end
    -- Bands: the band character (pattern.lua's band_ink), except where
    -- the painter draws no bands (cosmatesque's stones).
    if p.name ~= "cosmatesque" then put("bands") end
    -- Finish: lines where the painter reads base.lines (asanoha,
    -- celtic_knot and truchet paint through it), lacquer where the
    -- pattern takes it (finishes_of above).
    local finishes = require("flora.pattern").finishes_of(p)
    local lacquer = false
    for _, f in ipairs(finishes) do if f == "lacquer" then lacquer = true end end
    local NO_LINES = { asanoha = true, celtic_knot = true, truchet = true }
    if lacquer or not NO_LINES[p.name] then put("finish") end
    if p.ground ~= nil then put("ground") end
    if p.ends ~= nil or p.reweave or p.field_panel then put("ends") end
    if p.panels ~= nil then put("panels") end
    if p.starfill ~= nil then put("starfill") end
    if p.gapfill ~= nil then put("gapfill") end
    if p.alternate ~= nil then put("alternate") end
    if p.joint ~= nil then put("joint") end
    if p.cellcolour ~= nil then put("cellcolour") end
    if not Touches.NO_CELLS[p.name] then put("deviant"); put("stray") end
    local glint = { "core" }
    if not Touches.NO_CELLS[p.name] then glint[#glint + 1] = "cells" end
    if not Touches.NO_CENTRES[p.name] then glint[#glint + 1] = "knobs" end
    if not Touches.NO_CROSSINGS[p.name] then glint[#glint + 1] = "on" end
    table.sort(glint)
    table.insert(glint, 1, "off")
    if #glint > 1 then put("glint") end
    table.sort(reads)
    c.patterns[#c.patterns + 1] = { name = p.name, title = p.title, tags = p.tags, opt_in = p.opt_in or false,
      finishes = require("flora.pattern").finishes_of(p), reads = reads, glint = glint }
  end
  -- The roles patternpalette={...} sets, with their labels and the flora
  -- part each is taken from when a palette leaves it out, so a reader can
  -- show either name.
  c.pattern_roles = {}
  for _, r in ipairs(require("flora.pattern").ROLE_KEYS) do
    c.pattern_roles[#c.pattern_roles + 1] = { key = r.key, label = r.label, about = r.about, part = r.part }
  end

  c.parts = {}
  for _, p in ipairs({ "hero", "blooms", "leaves", "leaflets", "stems", "sprays", "ghost", "cartouche" }) do
    c.parts[#c.parts + 1] = { key = p, default = Tune.color.palette[p] }
  end
  c.ink_groups = {}
  for _, g in ipairs(Inks.group_order) do c.ink_groups[#c.ink_groups + 1] = { name = g, inks = Inks.groups[g] } end
  c.inks = Inks.order
  c.colourways = {}
  for _, name in ipairs(Inks.colourway_order) do
    c.colourways[#c.colourways + 1] = { name = name, inks = Inks.colourways[name] or {}, pattern = Inks.pattern_palette(name),
      about = Inks.colourway_about[name] }
  end

  local keys = {}
  for k in pairs(Look.keys) do keys[#keys + 1] = k end
  table.sort(keys)
  c.gilt = { modes = { "raster", "vector" }, default = Tune.gilt, env = Tune.gilt_env,
    dpi = { 50, 1200, Tune.gilt_dpi }, looks = {}, keys = {} }
  for _, name in ipairs({ "studio", "mirror" }) do
    local label, about = doc("gilt_looks." .. name)
    c.gilt.looks[#c.gilt.looks + 1] = { name = name, label = label, about = about }
  end
  for _, k in ipairs(keys) do
    local r = Look.keys[k]
    local label, about = doc(k)
    local defaults = {}
    for _, look in ipairs({ "studio", "mirror" }) do defaults[look] = Tune.gilt_looks[look][k] end
    c.gilt.keys[#c.gilt.keys + 1] = { key = k, label = label, about = about, min = r[1], max = r[2], step = r[3],
      look = r[4], defaults = defaults }
  end

  c.backdrop = { default = "light", dark = hex(require("flora.color").DARK_GROUND) }

  c.letters = { styles = {}, default = "shaded", arch = Letters.ARCH, inks = { black = hex(Letters.ink_rgb(nil)) } }
  for _, s in ipairs(Letters.style_order) do c.letters.styles[#c.letters.styles + 1] = { name = s, about = Letters.about[s] } end
  for _, n in ipairs(Inks.order) do c.letters.inks[n] = hex(Letters.ink_rgb(n)) end
  return c
end

-- `v` as JSON: tables with a sequence part as arrays (an empty table is
-- an object), the rest as objects with sorted keys.
function M.json(v)
  local t = type(v)
  if t == "nil" then return "null" end
  if t == "boolean" then return tostring(v) end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if math.type(v) == "integer" then return tostring(v) end
    return string.format("%.10g", v)
  end
  if t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(ch)
      local esc = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\t"] = "\\t" }
      return esc[ch] or string.format("\\u%04x", ch:byte())
    end) .. '"'
  end
  assert(t == "table", "cannot write a " .. t .. " as JSON")
  if #v > 0 then
    local out = {}
    for i = 1, #v do out[i] = M.json(v[i]) end
    return "[" .. table.concat(out, ",") .. "]"
  end
  local ks = {}
  for k in pairs(v) do ks[#ks + 1] = tostring(k) end
  table.sort(ks)
  local out = {}
  for _, k in ipairs(ks) do out[#out + 1] = M.json(k) .. ":" .. M.json(v[k]) end
  return "{" .. table.concat(out, ",") .. "}"
end

return M
