-- Whether a setting changes the page, in each of a few contexts (docs/testing.md):
--
--   texlua tools/settings_effect.lua [options]
--
-- Run from the repository root. For every key of the catalog's settings
-- (flora.settings' guide list) it paints the same page with each of the key's
-- values (every value the catalog lists, two for a number, a small table
-- where it takes one) and without the key at all, and says whether the
-- painted page differs: its content stream and the resources it registered
-- (images included, so raster gold counts). A TSV line a key: 1 changed by
-- some value, 0 by none, E a paint failed, then the seconds. The contexts
-- are every pattern of the catalog on an article page, the layouts of an
-- article and of a slide, a hero, a colourway's random ink, a dark
-- backdrop, and the flora; which contexts a key changes is where it has an
-- effect.
--
-- Options:
--   --out FILE       write the table there (default: standard output)
--   --keys LIST      only these setting keys (default: all)
--   --contexts LIST  only these contexts, by name (default: all)
--   --list           print the contexts' names and stop

package.path = "./lua/?.lua;" .. package.path

local function usage_error(msg)
  io.stderr:write("settings_effect: ", msg, "\n")
  os.exit(2)
end

local Compose = require("flora.compose")
local Settings = require("flora.settings")
local Paint = require("flora.paint")
local Catalog = require("flora.catalog").build()
local Serial = require("flora.serial")

-- A measured 16:9 page, as tools/bodies.lua reads the slide fixtures.
local Slides = (function()
  local f = assert(io.open("tests/fixtures/slides/m12_t1_169.lua"))
  local spec = Serial.decode(f:read("a"))
  f:close()
  return spec
end)()

local opts = {}
local i = 1
while arg[i] do
  local a, v = arg[i], arg[i + 1]
  if a == "--list" then
    opts.list = true
    i = i + 1
  elseif (a == "--out" or a == "--keys" or a == "--contexts") and v then
    opts[a:sub(3)] = v
    i = i + 2
  else
    usage_error("unknown option " .. a)
  end
end

-- The contexts: a page without settings, and the settings it opens with.
local ARTICLE = { width = 360, height = 270, text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, seed = 7, layout = "left" }
local CONTEXTS = {}
local function context(name, spec, set) CONTEXTS[#CONTEXTS + 1] = { name = name, spec = spec, set = set or "" } end
-- Every pattern, on an article page.
for _, p in ipairs(Catalog.patterns) do context("pattern/" .. p.name, ARTICLE, "pattern=" .. p.name) end
-- The layouts, with a pattern and with flora, on A4 and on a slide.
for _, l in ipairs({ "perimeter", "surround", "title" }) do
  context("pattern-kikko/" .. l, ARTICLE, "pattern=kikko, layout=" .. l)
end
context("flora/title", ARTICLE, "layout=title")
context("flora/perimeter", ARTICLE, "layout=perimeter")
for _, l in ipairs({ "left", "perimeter", "surround" }) do
  context("slide-pattern/" .. l, Slides, "pattern=kikko, layout=" .. l)
end
-- A hero, a colourway's random ink, a dark page.
context("hero", ARTICLE, "pattern=rosette_lattice, hero=rosette")
context("random-ink", ARTICLE, "spin=1, palette={hero=random, blooms=random}")
context("dark", ARTICLE, "pattern=rosette_lattice, backdrop=dark")
context("flora", ARTICLE, "")
context("slide-flora", Slides, "")

-- The values of a key: every value the catalog lists for it, two for a
-- number, and a small table where it takes one.
local TABLES = {
  tune = "tune={gesture={header_gap=24}}", mix = "mix={bloom=3}", ornaments = "ornaments={night=0}",
  palette = "palette={blooms=random}", giltlook = "giltlook={grain=0}", patternpalette = "patternpalette={band=gold}",
}
-- Every ornament kind at 0, so a page that paints any ornament changes.
do
  local parts = {}
  for _, slot in ipairs(Catalog.ornaments) do
    for _, k in ipairs(slot.kinds) do parts[#parts + 1] = k.key .. "=0" end
  end
  TABLES.ornaments = "ornaments={" .. table.concat(parts, ", ") .. "}"
end
-- Values the catalog's list cannot give as a token.
local SPECIAL = { seed = { "seed=8" }, spin = { "spin=3" }, pattern = { "pattern=kikko", "pattern=none" } }
local function values_of(key)
  if TABLES[key] then return { TABLES[key] } end
  local out = {}
  for _, v in ipairs(SPECIAL[key] or {}) do out[#out + 1] = v end
  for _, row in ipairs(Catalog.settings) do
    if row.key == key then
      local v = row.values
      local lo, hi = v:match("^([%d.]+) to ([%d.]+)$")
      if lo then
        out[#out + 1] = key .. "=" .. hi
        out[#out + 1] = key .. "=" .. lo
      elseif not v:find("{", 1, true) then
        -- A plain list: the items that are one token (not "a number" or
        -- "or a dark colour as #rrggbb").
        for item in v:gmatch("[^,]+") do
          local tok = item:match("^%s*(.-)%s*$")
          if tok:match("^[%w_%-%.#]+$") then out[#out + 1] = key .. "=" .. tok end
        end
      end
    end
  end
  return #out > 0 and out or nil
end

-- A spec of its own: Compose.page may fill in the tables it is given, and
-- the next paint must start from the same page.
local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copy(x) end
  return t
end
-- The painted page as text: the content stream and the resources it
-- registered, nested tables by sorted keys.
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

local function paint(spec, set)
  local s = copy(spec)
  Paint.reset_resources()
  local ok, err = pcall(function()
    local st = set ~= "" and Settings.parse(set) or {}
    Settings.to_spec(st, s)
    for k, f in pairs({ layout = "layout", seed = "seed", header = "header", spin = "spin" }) do
      if st[k] ~= nil then s[f] = st[k] end
    end
    local pt = Compose.page(s)
    return pt:body() .. "\n--resources " .. text_of(Paint.resources(), 0)
  end)
  if ok then return err end
  return nil, err
end

if opts.list then
  for _, c in ipairs(CONTEXTS) do io.write(c.name, "\n") end
  return
end

local want = opts.keys and {}
if want then for k in opts.keys:gmatch("[^,]+") do want[k] = true end end
local ctxs = {}
for _, c in ipairs(CONTEXTS) do
  if not opts.contexts or ("," .. opts.contexts .. ","):find("," .. c.name .. ",", 1, true) then ctxs[#ctxs + 1] = c end
end
if #ctxs == 0 then usage_error("--contexts: no such context (--list names them)") end

local out = io.stdout
if opts.out then
  local f, err = io.open(opts.out, "w")
  if f then out = f else usage_error("--out: cannot write " .. opts.out .. ": " .. tostring(err)) end
end

for _, c in ipairs(ctxs) do
  c.base = paint(c.spec, c.set)
  if not c.base then usage_error("the base page of " .. c.name .. " does not paint") end
end

local head = { "setting" }
for _, c in ipairs(ctxs) do head[#head + 1] = c.name end
head[#head + 1] = "s"
out:write(table.concat(head, "\t"), "\n")
for _, row in ipairs(Settings.about) do
  local key = row[1]
  local values = values_of(key)
  if (not want or want[key]) and values then
    local t0, cells = os.clock(), { key }
    for _, c in ipairs(ctxs) do
      local changed, failed = false, false
      for _, v in ipairs(values) do
        local ok, body, err = pcall(paint, c.spec, c.set ~= "" and (c.set .. ", " .. v) or v)
        if not ok or body == nil then
          io.stderr:write(key, " ", c.name, " ", v, ": ", tostring(ok and err or body), "\n")
          failed = true
        elseif body ~= c.base then
          changed = true
        end
      end
      cells[#cells + 1] = changed and "1" or (failed and "E" or "0")
    end
    io.stderr:write(key, " ", string.format("%.1f", os.clock() - t0), " s\n")
    cells[#cells + 1] = string.format("%.2f", os.clock() - t0)
    out:write(table.concat(cells, "\t"), "\n")
    out:flush()
  end
end
if out ~= io.stdout then out:close() end
