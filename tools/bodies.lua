-- A fingerprint of what the engine paints, page by page, for telling
-- whether a change leaves the output byte for byte as it was
-- (tools/bodies-compare.sh compares two trees; docs/testing.md).
--
--   texlua tools/bodies.lua [--fixtures DIR] [--keys up|down] SUITE...
--
-- Run from a tree's root: that tree's lua/ and tests/ are used. Prints one
-- line per page (or plan stage, or sweep cell): the suite, a name and the
-- md5 of what was painted: the text, and the pixels of the images it
-- registered (raster gilt, at 100 dpi), which the body only names. The
-- suites:
--
--   bands        the perimeter band (tests/pattern_perimeter.lua's pages):
--                every pattern x edge (each and none) on the 16:9 slide
--                (light) and A4 (dark), a 12 mm band, and the slide with
--                the theme's narrow margins; every pattern on a field
--                page in three layouts x four edges; and flora in the
--                band on the slide and A4: the vine at 8 and 18 mm, and
--                pinwheel and corners at 12 mm, edge none and border.
--   slides       four slide layouts measured by LuaLaTeX (DIR, default
--                tests/fixtures/slides) x five layouts x eight pattern
--                setups, flora (pattern=none) among them, painted one
--                after another as in one document; then the scrollwork
--                layout on the same four slides and an A4 title page x
--                three seeds x flora and a pattern, each page from no
--                PDF resources.
--   progression  growth plans (flora.progression) of seven layouts (flora
--                in the perimeter band in its three forms among them) x
--                three seeds, each plan's eight stages.
--   protect      tests/pattern_protect.lua's sweep of the small page at
--                scale 1 and 4: each cell's record and the failures.
--   touches      the pattern touches (glint in four forms, deviant in three,
--                stray) on twelve patterns x a field and a perimeter band x
--                two seeds. A tree without the touches' settings
--                has nothing to compare.
--
-- With FLORA_BODIES_FRESH=1 the pages of slides and progression too are
-- each painted from no PDF resources. A page names its shadings and images
-- by how many came before it, so without this a page that changes also
-- changes every later one of its suite; with it only the pages that
-- themselves differ do.
--
-- Page counts are not stated here: a run reports each suite's count on
-- stderr, counted from the pages it painted.
--
-- A suite is the same in two trees when every line is.
--
-- --keys has pairs() walk a table's string keys sorted, or in the reverse
-- order. Lua's own order is drawn anew in each process, so a page that
-- depends on it differs between two runs only now and then; between up and
-- down it differs every time (CI compares the two; docs/testing.md). Code
-- that calls next() itself is not reached.

local fixtures = "tests/fixtures/slides"
local suites = {}
local key_order
local i = 1
while arg[i] do
  if arg[i] == "--fixtures" then fixtures = arg[i + 1]; i = i + 2
  elseif arg[i] == "--keys" then key_order = arg[i + 1] or ""; i = i + 2
  else suites[#suites + 1] = arg[i]; i = i + 1 end
end
if #suites == 0 or key_order and key_order ~= "up" and key_order ~= "down" then
  io.stderr:write("usage: texlua tools/bodies.lua [--fixtures DIR] [--keys up|down] bands|slides|progression|protect|touches ...\n")
  os.exit(2)
end

-- Before the engine is loaded, so that its modules take this pairs.
if key_order then
  local walk = pairs
  local function before(a, b) if key_order == "up" then return a < b end return a > b end
  function pairs(t) ---@diagnostic disable-line: duplicate-set-field
    local mt = getmetatable(t)
    if mt and mt.__pairs then return walk(t) end
    local order, named = {}, {}
    for k in walk(t) do
      local list = type(k) == "string" and named or order
      list[#list + 1] = k
    end
    table.sort(named, before)
    table.move(named, 1, #named, #order + 1, order)
    local at = 0
    return function()
      -- A key set to nil on the way is passed over, as next() does.
      while at < #order do
        at = at + 1
        local v = t[order[at]]
        if v ~= nil then return order[at], v end
      end
      return nil, nil
    end, t, nil
  end
end

package.path = "./lua/?.lua;" .. package.path
require("flora.tune").gilt_dpi = 100

local Compose = require("flora.compose")
local Paint = require("flora.paint")
local Settings = require("flora.settings")
local Patterns = require("flora.patterns")

local fresh = os.getenv("FLORA_BODIES_FRESH") == "1"

-- `text` and the pixels of the images registered since the last call.
local digested = setmetatable({}, { __mode = "k" })
local function with_pixels(text)
  local t = { text }
  for _, x in ipairs(Paint.resources().xobjects) do
    if x.image and not digested[x] then
      digested[x] = true
      t[#t + 1] = md5.sum(x.image.rgb) .. md5.sum(x.image.alpha)
    end
  end
  return table.concat(t, "\n")
end

local counts = {}
local function out(suite, name, text)
  counts[suite] = (counts[suite] or 0) + 1
  io.write(suite, "\t", name, "\t", md5.sumhexa(with_pixels(text)), "\n")
end

-- A page's body with the warnings it gave and how many cells it kept.
local function page_text(spec)
  Paint.reset_resources()
  local pt = Compose.page(spec)
  local t = { pt:body(), "--warnings" }
  for _, w in ipairs(pt.pattern_warnings or {}) do t[#t + 1] = w end
  t[#t + 1] = "kept " .. (pt.pattern and #pt.pattern.kept or 0)
  return table.concat(t, "\n")
end

local run = {}

function run.bands()
  local B = dofile("tests/pattern_perimeter.lua")
  for _, p in ipairs(Patterns.list) do
    for _, edge in ipairs(B.EDGES) do
      for k, paper in ipairs({ B.PAPERS[1], B.PAPERS[3] }) do
        local bd = k == 1 and "light" or "dark"
        out("bands", string.format("band %s %s %s", p.name, tostring(edge), paper[1]), page_text(B.spec(p.name, 12, paper, edge, bd)))
      end
    end
    local nc = B.NARROW[2]
    out("bands", "narrow " .. p.name, page_text(B.spec(p.name, nc[3], nc[2], false, "light", nc[4])))
    if p.name == "stars_4_6_12" then
      -- The narrow slide again with edge=cell: the band is narrower
      -- than two cells, so the sparser ring's band exception decides
      -- what stays -- a change there must show in this fingerprint.
      out("bands", "band stars_4_6_12 cell narrow",
        page_text(B.spec("stars_4_6_12", 12, { "16:9", 160, 90 }, "cell", "light", { 25, 10, 8, 12 })))
    end
    for _, layout in ipairs({ "left", "surround", "centered" }) do
      for _, edge in ipairs({ "cell", "fade", "dissolve", "border" }) do
        local spec = { width = 300, height = 240, text = { x0 = 130, y0 = 30, x1 = 280, y1 = 210 }, seed = 7,
          layout = layout, pattern = { [p.name] = 1 }, pattern_edge = edge }
        Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse("colourway=ember, finish=filled, ground=auto, backdrop=dark")), spec)
        out("bands", string.format("field %s %s %s", p.name, layout, edge), page_text(spec))
      end
    end
  end
  -- Flora in the band: the same pages without a pattern (built from
  -- tests/pattern_perimeter.lua, which an older tree has too).
  for _, paper in ipairs({ B.PAPERS[1], B.PAPERS[3] }) do
    for _, wmm in ipairs({ 8, 18 }) do
      for _, edge in ipairs({ false, "border" }) do
        local spec = B.spec(nil, wmm, paper, edge, "light")
        spec.pattern, spec.seed = nil, 1
        out("bands", string.format("flora %s %d %s", paper[1], wmm, tostring(edge)), page_text(spec))
      end
    end
  end
  -- The other forms of flora in the band (perimeterflora), on the slide
  -- and A4 at 12 mm, edge none and border.
  for _, form in ipairs({ "pinwheel", "corners" }) do
    for _, paper in ipairs({ B.PAPERS[1], B.PAPERS[3] }) do
      for _, edge in ipairs({ false, "border" }) do
        local spec = B.spec(nil, 12, paper, edge, "light")
        spec.pattern, spec.seed, spec.perimeter_flora = nil, 1, form
        out("bands", string.format("flora %s %s 12 %s", form, paper[1], tostring(edge)), page_text(spec))
      end
    end
  end
end

function run.slides()
  local Serial = require("flora.serial")
  local names = { "m8_t0_169", "m12_t1_169", "m18_t0_43", "m12_t1_43" }
  local function slide(n)
    local f = assert(io.open(fixtures .. "/" .. n .. ".lua"))
    local spec = Serial.decode(f:read("a"))
    f:close()
    return spec
  end
  local layouts = { "left", "right", "centered", "split", "surround" }
  local setups = { "pattern=none", "pattern=kikko", "pattern=kikko, edge=border", "pattern=kikko, edge=guilloche, outer=margin",
    "pattern=celtic_knot", "pattern=sikku_kolam, backdrop=dark", "pattern=asanoha, edge=fade, hero=rosette", "pattern=stars_8_4, edge=cell" }
  for _, n in ipairs(names) do
    for _, l in ipairs(layouts) do
      for _, s in ipairs(setups) do
        local spec = slide(n)
        spec.seed = 5
        Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse(s)), spec)
        spec.layout = l
        spec.ornaments = spec.ornaments or {}
        if fresh then Paint.reset_resources() end
        -- One page after another without resetting the PDF resources, as
        -- a document paints them: a page that leaves state behind for the
        -- next shows here.
        out("slides", string.format("%s %s %s", n, l, s), Compose.page(spec):body())
      end
    end
  end
  names[#names + 1] = "a4"
  for _, n in ipairs(names) do
    for _, seed in ipairs({ 1, 5, 7 }) do
      for _, s in ipairs({ "pattern=none", "pattern=kikko" }) do
        local spec = n ~= "a4" and slide(n) or { width = 595.28, height = 841.89, text = { x0 = 71, y0 = 71, x1 = 524, y1 = 771 },
          lines = { { x0 = 200, y0 = 470, x1 = 395, y1 = 600 } } }
        spec.seed = seed
        Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse(s)), spec)
        spec.layout = "scrollwork"
        spec.ornaments = spec.ornaments or {}
        Paint.reset_resources()
        out("slides", string.format("%s scrollwork %d %s", n, seed, s), Compose.page(spec):body())
      end
    end
  end
end

function run.progression()
  local H = dofile("tests/helper.lua")
  local P = require("flora.progression")
  for _, layout in ipairs({ "left", "wreath", "surround", "title", "perimeter", "perimeter:pinwheel", "perimeter:corners" }) do
    for seed = 1, 3 do
      local spec = H.page(seed, 400)
      spec.layout = layout:match("^[^:]+")
      spec.perimeter_flora = layout:match(":(.+)$")
      if fresh then Paint.reset_resources() end
      local plan = P.plan(spec)
      out("progression", string.format("%s %d plan", layout, seed), string.format("%d parts %.6f", #plan.parts, plan.area))
      for k, st in ipairs(P.stages(plan, 8)) do
        out("progression", string.format("%s %d stage %d", layout, seed, k), P.render(plan, st):body())
      end
    end
  end
end

function run.protect()
  dofile("tests/helper.lua")
  local M = dofile("tests/pattern_protect.lua")
  local cells, failures = M.sweep(nil, { plan = { { 1, 1 }, { 1, 4 } }, heroes = false })
  for n, c in ipairs(cells) do
    local ks = {}
    for k, v in pairs(c) do if type(v) ~= "table" and type(v) ~= "function" then ks[#ks + 1] = k .. "=" .. tostring(v) end end
    table.sort(ks)
    -- Named by what the cell is (pattern, form, page, scale, edge,
    -- layout, backdrop: its `where`), not by its place in the sweep,
    -- so a pattern the sweep gains does not rename every later cell.
    out("protect", c.where or ("cell " .. n), table.concat(ks, " "))
  end
  local fs = {}
  for _, f in ipairs(failures) do fs[#fs + 1] = tostring(f) end
  out("protect", "failures " .. #failures, table.concat(fs, "\n"))
end

function run.touches()
  local layouts = {
    field = { width = 360, height = 270, text = { x0 = 130, y0 = 40, x1 = 230, y1 = 230 }, layout = "centered", seed = 7 },
    perimeter = { width = 360, height = 480, text = { x0 = 60, y0 = 60, x1 = 300, y1 = 420 }, layout = "perimeter", perimeter_width = 24, seed = 5 },
  }
  local keys = { { "glint", "on" }, { "glint", "core" }, { "glint", "cells" }, { "glint", "knobs" },
    { "deviant", "on" }, { "deviant", "3" }, { "deviant", "4" }, { "stray", "on" } }
  local names = { "stars_8_4", "overlapping_circles", "asanoha", "kikko", "truchet", "celtic_knot",
    "hexagram_lattice", "khatam", "penrose_rhombs", "seigaiha", "shippo", "greek_crosses" }
  for _, name in ipairs(names) do
    for _, ln in ipairs({ "field", "perimeter" }) do
      for _, seed in ipairs({ layouts[ln].seed, 11 }) do
        for _, kv in ipairs(keys) do
          ---@type table<string, any>
          local spec = { pattern = { [name] = 1 } }
          for k, v in pairs(layouts[ln]) do spec[k] = v end
          spec.seed = seed
          spec[Settings.SPEC[kv[1]]] = kv[2]
          out("touches", string.format("%s %s %d %s=%s", name, ln, seed, kv[1], kv[2]), page_text(spec))
        end
      end
    end
  end
end

for _, s in ipairs(suites) do
  if not run[s] then
    io.stderr:write("bodies: no suite " .. s .. "\n")
    os.exit(2)
  end
  -- Each suite starts from no PDF resources, so that what one suite
  -- registers (and a change to it) leaves the names the next one paints
  -- with as they were.
  Paint.reset_resources()
  run[s]()
end
for _, s in ipairs(suites) do
  io.stderr:write(string.format("bodies: %s: %d pages\n", s, counts[s] or 0))
end
