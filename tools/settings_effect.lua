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
--   --data FILE      also write the site's data file there: a key by
--                     pattern, and herogilding by hero, as measured (a
--                     missing entry shows the control)
--   --from FILE      write the data file from a saved table, painting nothing
--   --work DIR       where the images of the hero check are written
--                     (default: build/settings-effect)
--   --scale F        the article page F times as large (default 1), to make
--                     a heavy row affordable; the proportions stay
--   --sample N       instead: N states drawn at random (--seed, default 1)
--                     over project, expression, layout, pattern, hero and
--                     backdrop, each painted for every key; writes to --out
--                     one line a key: the state and 1 changed or 0 not.
--                     It is the withheld proof of the site's rule, and is
--                     not used to build the data file
--   --seed S         the sample's seed (default 1)
--   --realsize       (--sample) paint on the baked pages the mixer shows
--                     (site/public/bake/spec-*.lua per the manifest), not
--                     the tool's own page sizes; the withheld proof uses
--                     it, never --scale
--   --zeros FILE     remeasure every 0 and ? of an earlier table under the
--                     current rule (every entry, three seeds for a zero);
--                     its ones stand unpainted. Needs a different --out;
--                     a rerun skips the rows --out's parts already hold
--   --keys LIST      only these setting keys (default: all)
--   --patterns LIST  only these patterns (default: all)
--   --contexts LIST  only these contexts, by name (default: all)
--   --reference      the reference rows instead: every layout, both
--                     expressions, both page kinds (for the site's rule)
--   -j N             reference rows in N processes at once (default 1);
--                     each row is written as it ends, and a rerun skips
--                     the rows already there
--   --row NAME       (inside -j) the one reference row this process paints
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
  elseif a == "--realsize" then
    opts.realsize = true
    i = i + 1
  elseif a == "--reference" then
    opts.reference = true
    i = i + 1
  elseif a == "-j" and v then
    opts.jobs = tonumber(v) or usage_error("-j takes a number")
    i = i + 2
  elseif a == "--row" and v then
    opts.row = v
    i = i + 2
  elseif a == "--zeros" and v then
    opts.zeros = v
    i = i + 2
  elseif a == "--sample" and v then
    opts.sample = v
    i = i + 2
  elseif a == "--seed" and v then
    opts.seed = v
    i = i + 2
  elseif a == "--scale" and v then
    opts.scale = tonumber(v) or usage_error("--scale takes a number")
    i = i + 2
  elseif (a == "--out" or a == "--keys" or a == "--contexts" or a == "--patterns" or a == "--data" or a == "--from" or a == "--work") and v then
    opts[a:sub(3)] = v
    i = i + 2
  else
    usage_error("unknown option " .. a)
  end
end

-- --scale shrinks the slide page too, by its geometry fields only (a
-- weight, a seed or a tune amount is not a coordinate).
if opts.scale and opts.scale ~= 1 then
  local GEO = { width = true, height = true, body_top = true, header_right = true, header_y = true,
    frametitle_height = true, x0 = true, x1 = true, y0 = true, y1 = true }
  local function walk(v)
    if type(v) ~= "table" then return end
    for k, x in pairs(v) do
      if type(x) == "number" and GEO[k] then v[k] = x * opts.scale
      elseif type(x) == "table" then walk(x) end
    end
  end
  walk(Slides)
end

-- The contexts: a page without settings, and the settings it opens with.
local ARTICLE = { width = 360, height = 270, text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, seed = 7, layout = "left" }
if opts.scale and opts.scale ~= 1 then
  local f = opts.scale
  for k, v in pairs(ARTICLE) do if type(v) == "number" then ARTICLE[k] = v * f end end
  for k, v in pairs(ARTICLE.text) do ARTICLE.text[k] = v * f end
end
-- An A4 page, for the hero check: a hero's lines can lie under the field's
-- fills on a page of the mixer's size, and what the user sees is the page.
local A4 = { width = 595, height = 842, text = { x0 = 150, y0 = 120, x1 = 445, y1 = 722 }, seed = 7, layout = "left" }
local CONTEXTS = {}
local function context(name, spec, set) CONTEXTS[#CONTEXTS + 1] = { name = name, spec = spec, set = set or "" } end
-- Every pattern, on an article page.
local only
if opts.patterns then
  only = {}
  for n in opts.patterns:gmatch("[^,]+") do only[n] = true end
end
for _, p in ipairs(Catalog.patterns) do
  if not only or only[p.name] then context("pattern/" .. p.name, ARTICLE, "pattern=" .. p.name) end
end
-- Every pattern on a dark page too: the reference rows are light, and a
-- key's effect on a dark page is its own measurement (saturation, lighten
-- and stray turn on there for patterns they do nothing for in light).
for _, p in ipairs(Catalog.patterns) do
  if not only or only[p.name] then context("pattern-dark/" .. p.name, ARTICLE, "pattern=" .. p.name .. ", backdrop=dark") end
end
-- The layouts, with a pattern and with flora, on A4 and on a slide.
for _, l in ipairs({ "perimeter", "surround", "title" }) do
  context("pattern-kikko/" .. l, ARTICLE, "pattern=kikko, layout=" .. l)
end
context("flora/title", ARTICLE, "layout=title")
context("flora/perimeter", ARTICLE, "layout=perimeter")
for _, l in ipairs({ "left", "perimeter", "surround" }) do
  context("slide-pattern/" .. l, Slides, "pattern=kikko, layout=" .. l)
end
-- The reference rows: every layout, both expressions, both page kinds, on
-- one reference content (kikko for Geometry, plain flora for Flora).
if opts.reference then
  CONTEXTS = {}
  for _, expr in ipairs({ "geometry", "flora" }) do
    for _, kind in ipairs({ { "A4", ARTICLE }, { "slide", Slides } }) do
      for _, lay in ipairs(Catalog.layouts) do
        local l = lay.name
        -- Flora on a slide is pattern=none, not silent: the slide fixture
        -- spec carries its own pattern layer, which a flora row must not
        -- paint (the mixer's beamer flora page has no pattern at all).
        context(string.format("ref/%s/%s/%s", expr, kind[1], l), kind[2],
          (expr == "geometry" and "pattern=kikko, " or (kind[1] == "slide" and "pattern=none, " or "")) .. "layout=" .. l)
      end
    end
  end
end

-- The reference rows in N processes: each row its own process and file, the
-- table assembled as they end, a rerun skipping the rows already there.
if opts.reference and opts.row then
  local keep = {}
  for _, c in ipairs(CONTEXTS) do if c.name == opts.row then keep[#keep + 1] = c end end
  if #keep == 0 then usage_error("--row: no such context " .. opts.row) end
  CONTEXTS = keep
end
if opts.reference and (opts.jobs or 1) > 1 and not opts.row then
  if not opts.out then usage_error("-j needs --out: the table it fills") end
  local parts = opts.out .. ".parts"
  os.execute("mkdir -p " .. parts)
  local function part_of(name) return string.format("%s/%s.tsv", parts, name:gsub("/", "_")) end
  local fresh = {}
  local function assemble()
    local cells, secs, order, seen = {}, {}, {}, {}
    -- A row is whole or it is not there: a file cut short (a stopped run)
    -- is never read as a measurement, and a missing cell is "?", not 0.
    local n_keys = 0
    for _, c in ipairs(CONTEXTS) do
      local f = io.open(part_of(c.name))
      if f then
        local text = f:read("a")
        f:close()
        local rows = {}
        for line in text:gmatch("[^\n]+") do rows[#rows + 1] = line end
        if #rows >= n_keys then
          n_keys = #rows
          for _, line in ipairs(rows) do
            local k, cell, sec = line:match("^(.-)\t(.)\t(.*)$")
            if k then
              cells[c.name] = cells[c.name] or {}
              if not seen[k] then seen[k] = true; order[#order + 1] = k end
              cells[c.name][k] = cell
              secs[k] = (secs[k] or 0) + (tonumber(sec) or 0)
            end
          end
        else
          io.stderr:write("the row ", c.name, " is cut short (", #rows, " of ", n_keys, " keys): not read\n")
        end
      end
    end
    -- A row whose seed or layout did not change the page is not a
    -- measurement of anything: it is refused, not written.
    for name, row in pairs(cells) do
      if fresh[name] and (row.seed ~= "1" or row.layout ~= "1") then
        io.stderr:write("the row ", name, " is no measurement (seed ", tostring(row.seed), ", layout ", tostring(row.layout), ")\n")
        os.exit(1)
      end
    end
    local out = assert(io.open(opts.out, "w"))
    local head = { "setting" }
    for _, c in ipairs(CONTEXTS) do head[#head + 1] = c.name end
    head[#head + 1] = "s"
    out:write(table.concat(head, "\t"), "\n")
    for _, k in ipairs(order) do
      local line = { k }
      for _, c in ipairs(CONTEXTS) do line[#line + 1] = (cells[c.name] and cells[c.name][k]) or "?" end
      line[#line + 1] = string.format("%.2f", secs[k] or 0)
      out:write(table.concat(line, "\t"), "\n")
    end
    out:close()
  end
  if opts.zeros and opts.out == opts.zeros then
    usage_error("--zeros reads the table --out would overwrite: write the new table elsewhere")
  end
  local todo = {}
  for _, c in ipairs(CONTEXTS) do
    local f = io.open(part_of(c.name))
    if not f then todo[#todo + 1] = c.name end
    if f then f:close() end
  end
  local at = 1
  while at <= #todo do
    local batch = {}
    for k = at, math.min(at + opts.jobs - 1, #todo) do
      batch[#batch + 1] = string.format("texlua %s --reference --row %s --out %s.tmp%s%s", arg[0], todo[k], part_of(todo[k]),
        opts.scale and (" --scale " .. opts.scale) or "", opts.zeros and (" --zeros " .. opts.zeros) or "")
    end
    os.execute(table.concat(batch, " & ") .. " & wait")
    for k = at, math.min(at + opts.jobs - 1, #todo) do
      local tmp = part_of(todo[k]) .. ".tmp"
      if io.open(tmp) then os.rename(tmp, part_of(todo[k])); fresh[todo[k]] = true end
    end
    assemble()
    at = at + opts.jobs
  end
  return
end

-- A hero, a colourway's random ink, a dark page (not in the reference rows).
if not opts.reference then
context("hero", ARTICLE, "pattern=rosette_lattice, hero=rosette")
context("random-ink", ARTICLE, "spin=1, palette={hero=random}")
context("dark", ARTICLE, "pattern=rosette_lattice, backdrop=dark")
context("flora", ARTICLE, "")
context("slide-flora", Slides, "pattern=none")
end

-- The values of a key: every value the catalog lists for it, two for a
-- number, and a small table where it takes one.
-- One entry at a time, every entry: a key changes a page if any entry does.
local TABLES = {}
do
  local mix = {}
  for _, g in ipairs(Catalog.mix) do
    for _, k in ipairs(g.kinds) do mix[#mix + 1] = "mix={" .. k.key .. "=3}" end
  end
  local pal, roles = {}, {}
  for _, part in ipairs(Catalog.parts) do pal[#pal + 1] = "palette={" .. part.key .. "=random}" end
  for _, role in ipairs(Catalog.pattern_roles) do
    roles[#roles + 1] = "patternpalette={" .. role.key .. "=paper}"
    roles[#roles + 1] = "patternpalette={" .. role.key .. "=gold}"
  end
  TABLES = {
    tune = { "tune={gesture={header_gap=24}}" }, mix = mix, ornaments = { "ornaments={night=0}" },
    palette = pal, giltlook = { "giltlook={grain=0}" }, patternpalette = roles,
  }
end
-- Every ornament kind at 0, so a page that paints any ornament changes.
do
  local parts = {}
  for _, slot in ipairs(Catalog.ornaments) do
    for _, k in ipairs(slot.kinds) do parts[#parts + 1] = k.key .. "=0" end
  end
  TABLES.ornaments = { "ornaments={" .. table.concat(parts, ", ") .. "}" }
end
-- Values the catalog's list cannot give as a token.
local SPECIAL = { seed = { "seed=8" }, spin = { "spin=3" }, pattern = { "pattern=kikko", "pattern=none" } }
local function values_of(key)
  if TABLES[key] then return TABLES[key] end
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
  local ok, combined, body = pcall(function()
    local st = set ~= "" and Settings.parse(set) or {}
    Settings.to_spec(st, s)
    for k, f in pairs({ layout = "layout", seed = "seed", header = "header", spin = "spin" }) do
      if st[k] ~= nil then s[f] = st[k] end
    end
    local pt = Compose.page(s)
    local text = pt:body()
    return text .. "\n--resources " .. text_of(Paint.resources(), 0), text
  end)
  if ok then return combined, body end
  return nil, combined
end

-- Whether herogilding shows on a hero in the image, not just in the bytes:
-- the two pages rendered (pdftocairo, magick compare), gold lines being
-- able to lie under the field's fills. `work` is a directory of the run's.
local Pdf = require("flora.pdfout")
local function image_diff(spec, base, probe, work)
  local function render(set, name)
    local s = copy(spec)
    local st = Settings.parse(set)
    Settings.to_spec(st, s)
    for k, f in pairs({ layout = "layout", seed = "seed", header = "header", spin = "spin" }) do
      if st[k] ~= nil then s[f] = st[k] end
    end
    Paint.reset_resources()
    local pt = Compose.page(s)
    local path = work .. "/" .. name
    local f = assert(io.open(path .. ".pdf", "wb"))
    f:write(Pdf.encode(pt, s.width, s.height))
    f:close()
    os.execute("pdftocairo -png -singlefile -r 100 " .. path .. ".pdf " .. path .. " > /dev/null 2>&1")
    return path .. ".png"
  end
  local a, b = render(base, "a"), render(base .. ", " .. probe, "b")
  local pipe = io.popen("magick compare -metric AE " .. a .. " " .. b .. " null: 2>&1")
  local said = pipe and pipe:read("a") or ""
  if pipe then pipe:close() end
  return tonumber(said:match("^%s*([%d.eE+-]+)")) or 0
end

-- What a context is, for the site's data file: the modes it stands for.
local function fields_of(name)
  local f = { project = "article", expression = "geometry", layout = "left", backdrop = "light", pattern = "", hero = "none", randomInk = 0 }
  local kind, rest = name:match("^([^/]+)/(.*)$")
  if not kind then kind, rest = name, "" end
  if kind == "ref" then
    local expr, sort, l = rest:match("^([^/]+)/([^/]+)/(.+)$")
    f.expression, f.layout = expr, l
    f.project = sort == "slide" and "beamer" or "article"
    f.pattern = expr == "geometry" and "kikko" or ""
  elseif kind == "pattern" then f.pattern = rest
  elseif kind == "pattern-dark" then f.pattern, f.backdrop = rest, "dark"
  elseif kind == "pm" then
    -- pm/<pattern>/<kind>/<layout>/<backdrop>/<hero> (pattern-cells.mjs)
    local pat, sort, l, bd, hero = rest:match("^([^/]+)/([^/]+)/([^/]+)/([^/]+)/([^/]+)$")
    f.pattern, f.layout, f.backdrop, f.hero = pat, l, bd, hero
    f.project = sort == "slide" and "beamer" or "article"
  elseif kind == "pattern-kikko" then f.pattern, f.layout = "kikko", rest
  elseif kind == "slide-pattern" then f.project, f.pattern, f.layout = "beamer", "kikko", rest
  elseif kind == "slide-flora" then f.project, f.expression = "beamer", "flora"
  elseif kind == "flora" then f.expression, f.layout = "flora", (rest ~= "" and rest or "left")
  elseif kind == "hero" then f.pattern, f.hero = "rosette_lattice", "rosette"
  elseif kind == "random-ink" then f.expression, f.randomInk = "flora", 1
  elseif kind == "dark" then f.pattern, f.backdrop = "rosette_lattice", "dark"
  end
  return f
end

-- The settings that have a value to try, in the guide's order.
local KEYS = {}
for _, row in ipairs(Settings.about) do
  if values_of(row[1]) then KEYS[#KEYS + 1] = row[1] end
end

-- The site's data file: a context with the modes it stands for and a line
-- per setting (1 changed, 0 not), and herogilding per hero, as the image
-- shows it. A missing setting, pattern or hero shows the control (the site
-- says so and asks for a new measure).
local function write_data(path, cells, work, order)
  local lines = { "{", '  "rule": 2,', }
  local rows = {}
  for _, name in ipairs(order) do
    local cell = cells[name]
    if cell and not name:find("^ref/") then
      local f = fields_of(name)
      local kv = {}
      for _, k in ipairs(KEYS) do
        -- "?" (a row cut short) is left out: a missing entry shows the control.
        if cell[k] == "1" then kv[#kv + 1] = string.format('"%s": 1', k)
        elseif cell[k] == "0" then kv[#kv + 1] = string.format('"%s": 0', k)
        elseif cell[k] == "E" then kv[#kv + 1] = string.format('"%s": "E"', k) end
      end
      rows[#rows + 1] = string.format('    { "name": "%s", "rule": 2, "project": "%s", "expression": "%s", "layout": "%s", "backdrop": "%s", "pattern": "%s", "hero": "%s", "randomInk": %d, "keys": { %s } }',
        name, f.project, f.expression, f.layout, f.backdrop, f.pattern, f.hero, f.randomInk, table.concat(kv, ", "))
    end
  end
  local refs = {}
  for _, name in ipairs(order) do
    local cell = cells[name]
    if cell and name:find("^ref/") then
      if cell.seed == "0" or cell.layout == "0" then
        io.stderr:write("the row ", name, " is no measurement (seed ", tostring(cell.seed), ", layout ", tostring(cell.layout), ")\n")
        os.exit(1)
      end
      local f = fields_of(name)
      local kv = {}
      for _, k in ipairs(KEYS) do
        -- "?" (a row cut short) is left out: a missing entry shows the control.
        if cell[k] == "1" then kv[#kv + 1] = string.format('"%s": 1', k)
        elseif cell[k] == "0" then kv[#kv + 1] = string.format('"%s": 0', k)
        elseif cell[k] == "E" then kv[#kv + 1] = string.format('"%s": "E"', k) end
      end
      refs[#refs + 1] = string.format('    { "name": "%s", "rule": 2, "expression": "%s", "project": "%s", "layout": "%s", "backdrop": "%s", "pattern": "%s", "hero": "%s", "randomInk": %d, "keys": { %s } }',
        name, f.expression, f.project, f.layout, f.backdrop, f.pattern, f.hero, f.randomInk, table.concat(kv, ", "))
    end
  end
  lines[#lines + 1] = '  "reference": ['
  lines[#lines + 1] = table.concat(refs, ",\n")
  lines[#lines + 1] = '  ],'
  lines[#lines + 1] = '  "contexts": ['
  lines[#lines + 1] = table.concat(rows, ",\n")
  lines[#lines + 1] = '  ],'
  -- The pattern cells measured over every mode (pm/ contexts): a zero
  -- stands only where every mode measures zero, so the verdict per
  -- pattern, backdrop and key is 1 if any mode changed the page.
  local pats = {}
  for name, cell in pairs(cells) do
    local pat, _, _, bd = name:match("^pm/([^/]+)/([^/]+)/([^/]+)/([^/]+)/")
    if pat then
      pats[pat] = pats[pat] or {}
      pats[pat][bd] = pats[pat][bd] or {}
      for k, v in pairs(cell) do
        if v == "1" then pats[pat][bd][k] = 1
        elseif (v == "0" or v == "E") and pats[pat][bd][k] == nil then pats[pat][bd][k] = 0 end
      end
    end
  end
  local patnames = {}
  for p in pairs(pats) do patnames[#patnames + 1] = p end
  table.sort(patnames)
  local patlines = {}
  for _, p in ipairs(patnames) do
    local bds = {}
    for _, bd in ipairs({ "dark", "light" }) do
      if pats[p][bd] then
        local kv = {}
        local ks = {}
        for k in pairs(pats[p][bd]) do ks[#ks + 1] = k end
        table.sort(ks)
        for _, k in ipairs(ks) do kv[#kv + 1] = string.format('"%s": %d', k, pats[p][bd][k]) end
        bds[#bds + 1] = string.format('"%s": { %s }', bd, table.concat(kv, ", "))
      end
    end
    patlines[#patlines + 1] = string.format('    "%s": { %s }', p, table.concat(bds, ", "))
  end
  lines[#lines + 1] = '  "patterns": {'
  lines[#lines + 1] = table.concat(patlines, ",\n")
  lines[#lines + 1] = '  },'
  local hs = {}
  for _, h in ipairs(require("flora.pattern_hero").names()) do
    if h ~= "none" then
      local base = "pattern=rosette_lattice, hero=" .. h
      local n = image_diff(copy(A4), base, "herogilding=on", work)
      hs[#hs + 1] = string.format('    "%s": { "herogilding": %d }', h, n > 0 and 1 or 0)
      io.stderr:write("hero ", h, ": ", n, " px differ\n")
    end
  end
  lines[#lines + 1] = '  "heroes": {'
  lines[#lines + 1] = table.concat(hs, ",\n")
  lines[#lines + 1] = '  }'
  lines[#lines + 1] = "}"
  local f = assert(io.open(path, "w"))
  f:write(table.concat(lines, "\n"), "\n")
  f:close()
end

if opts.list then
  for _, c in ipairs(CONTEXTS) do io.write(c.name, "\n") end
  return
end

-- A saved table, as the cells of the data file: context -> key -> "1".
local function parse_table(text)
  local cells, head = {}, nil
  for line in text:gmatch("[^\n]+") do
    local f = {}
    for x in (line .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = x end
    if not head then
      head = f
    else
      for col = 2, #head - 1 do
        cells[head[col]] = cells[head[col]] or {}
        cells[head[col]][f[1]] = f[col]
      end
    end
  end
  return cells, head and { table.unpack(head, 2, #head - 1) } or {}
end

if opts.from then
  if not opts.data then usage_error("--from needs --data: the file it writes") end
  local cells, order, seen = {}, {}, {}
  for path in opts.from:gmatch("[^,]+") do
    local f = assert(io.open(path))
    local text = f:read("a")
    f:close()
    local more, names = parse_table(text)
    for name, row in pairs(more) do cells[name] = row end
    for _, name in ipairs(names) do
      if not seen[name] then seen[name] = true; order[#order + 1] = name end
    end
  end
  local work = opts.work or "build/settings-effect"
  os.execute("mkdir -p " .. work)
  write_data(opts.data, cells, work, order)
  return
end

-- The withheld selection: states not used to build the data file, so the
-- site's rule can be checked where it was not fitted. Two forms:
--   --sample N      N states drawn at random, painted for every key; and
--   --sample FILE   a list (site/tests/sample-states.mjs) of states with
--                   only the keys the rule hides in each, painted
--                   exhaustively (every value, three seeds for a zero):
--                   a hidden control with an effect is the failure, and
--                   those are the only keys it needs to paint. A state
--                   over 15 minutes is reported unsound (T) and left.
-- Pattern keys on a flora state are the reference rows' shortcut (the
-- engine reads them only under a pattern): written 0, named in the mode
-- column, unpainted.
if opts.sample then
  if not opts.out then usage_error("--sample needs --out: the fixture it writes") end
  local jobs = {}
  local listed = tonumber(opts.sample) == nil
  if listed then
    local lf = assert(io.open(opts.sample), "the sample list " .. opts.sample)
    local byid, order = {}, {}
    for line in lf:lines() do
      local pr, ex, lay, pat, hero, bd, key = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)")
      if pr and pr ~= "project" then
        local id = table.concat({ pr, ex, lay, pat, hero, bd }, "\t")
        if not byid[id] then
          byid[id] = { project = pr, expression = ex, layout = lay, pattern = pat, hero = hero, backdrop = bd, keys = {} }
          order[#order + 1] = byid[id]
        end
        byid[id].keys[#byid[id].keys + 1] = key
      end
    end
    lf:close()
    jobs = order
  else
    local n = tonumber(opts.sample)
    math.randomseed(tonumber(opts.seed or 1) or 1)
    local layouts, heroes, projects, expressions = {}, { "none" }, { "article", "book", "beamer" }, { "flora", "geometry" }
    for _, l in ipairs(Catalog.layouts) do layouts[#layouts + 1] = l.name end
    for _, h in ipairs(require("flora.pattern_hero").names()) do if h ~= "none" then heroes[#heroes + 1] = h end end
    for _ = 1, n do
      local expression = expressions[math.random(#expressions)]
      jobs[#jobs + 1] = {
        project = projects[math.random(#projects)], expression = expression,
        layout = layouts[math.random(#layouts)],
        pattern = expression == "geometry" and Catalog.patterns[math.random(#Catalog.patterns)].name or "-",
        hero = expression == "geometry" and heroes[math.random(#heroes)] or "none",
        backdrop = math.random(2) == 1 and "light" or "dark", keys = KEYS,
      }
    end
  end
  -- --realsize: the baked pages the mixer shows, per the manifest (the
  -- same spec files the mixer fetches), so proof and panel cannot drift.
  local realspec, spec_cache = {}, {}
  if opts.realsize then
    local mf = assert(io.open("site/public/bake/manifest.json"), "--realsize needs site/public/bake/manifest.json (just site-bake first)")
    local text = mf:read("a"); mf:close()
    for chunk in text:gmatch("%b{}") do
      local lay, page, proj = chunk:match('"layout":"([^"]+)"'), chunk:match('"page":(%d+)'), chunk:match('"project":"([^"]+)"')
      if lay and page and proj then realspec[proj .. "/" .. lay] = page end
    end
  end
  local function spec_for(project, layout)
    local key = (project == "beamer" and "beamer" or "article") .. "/" .. layout
    local page = assert(realspec[key], "--realsize: no baked page for " .. key)
    if not spec_cache[page] then
      local path, sf = "site/public/bake/spec-" .. page .. ".lua", nil
      sf = io.open(path)
      if not sf then path, sf = "site/public/bake/spec-" .. page .. "-engraved-20.lua", io.open(path) end
      assert(sf, "--realsize: no spec for page " .. page .. " (just site-bake first)")
      spec_cache[page] = Serial.decode(sf:read("a")); sf:close()
    end
    return copy(spec_cache[page])
  end
  local f = assert(io.open(opts.out, "w"))
  f:write("project\texpression\tlayout\tpattern\thero\tbackdrop\tkey\tchanged" .. (listed and "\tmode" or "") .. "\n")
  for si, job in ipairs(jobs) do
    local project, expression, layout, pattern, hero, backdrop = job.project, job.expression, job.layout, job.pattern, job.hero, job.backdrop
    local spec = opts.realsize and spec_for(project, layout) or (project == "beamer" and copy(Slides) or copy(ARTICLE))
    local set = { "layout=" .. layout }
    if pattern ~= "-" then set[#set + 1] = "pattern=" .. pattern end
    -- A flora state is pattern=none even on the slide fixture, whose own
    -- pattern layer is not the mixer's flora page (see the reference rows).
    if pattern == "-" then set[#set + 1] = "pattern=none" end
    if hero ~= "none" then set[#set + 1] = "hero=" .. hero end
    if backdrop == "dark" then set[#set + 1] = "backdrop=dark" end
    local base_set = table.concat(set, ", ")
    local t0 = os.time()
    local timed_out = false
    local base = paint(spec, base_set)
    local seedbases = {}
    local function base_for(sv)
      if sv == 0 then return base end
      if not seedbases[sv] then seedbases[sv] = paint(spec, base_set .. ", seed=" .. sv) end
      return seedbases[sv]
    end
    local function emit(key, cell, mode)
      f:write(string.format("%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s%s\n", project, expression, layout, pattern, hero, backdrop, key, cell, listed and ("\t" .. mode) or ""))
    end
    if not base then
      for _, key in ipairs(job.keys) do emit(key, "E", "painted") end
    else
      for _, key in ipairs(job.keys) do
        if listed and expression == "flora" and Settings.PATTERN[key] ~= nil and key ~= "edge" then
          emit(key, "0", "flora-shortcut")
        elseif timed_out then
          emit(key, "T", "timeout")
        else
          local changed, failed = false, false
          for _, v in ipairs(values_of(key) or {}) do
            for _, sv in ipairs({ 0, 1, 2, 3 }) do
              local probe = base_set .. ", " .. v
              if sv ~= 0 then probe = probe .. ", seed=" .. sv end
              local body = paint(spec, probe)
              local b = base_for(sv)
              if not body or not b then
                failed = true
                io.stderr:write(key, " ", probe, ": a paint failed\n")
              elseif body ~= b then
                changed = true
                break
              end
              if os.time() - t0 > 900 then timed_out = true; break end
            end
            if changed or timed_out then break end
          end
          if timed_out and not changed then
            io.stderr:write("state ", si, " (", project, " ", expression, " ", layout, ") over 15 minutes at ", key, ": the rest unmeasured\n")
            emit(key, "T", "timeout")
          else
            emit(key, changed and "1" or (failed and "E" or "0"), "painted")
          end
        end
      end
      f:flush()
    end
    io.stderr:write("state ", si, " of ", #jobs, "\n")
  end
  f:close()
  return
end

-- The table an earlier run made (--zeros): its ones stand, its zeros and
-- unknowns are measured again, since a zero needs the whole rule.
local earlier
if opts.zeros then
  local f = assert(io.open(opts.zeros))
  local text = f:read("a")
  f:close()
  earlier = parse_table(text)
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
  local body
  c.base, body = paint(c.spec, c.set)
  if not c.base then usage_error("the base page of " .. c.name .. " does not paint") end
  -- A page that paints nothing (a perimeter band that does not fit the
  -- scaled page, say) measures every key at 0 and says nothing: refuse it.
  if #body == 0 then usage_error("the base page of " .. c.name .. " paints nothing") end
end

local hit = {}
local head = { "setting" }
for _, c in ipairs(ctxs) do head[#head + 1] = c.name end
head[#head + 1] = "s"
local written = {}
if not opts.row then
  written[1] = table.concat(head, "\t") .. "\n"
  out:write(written[1])
end
for _, row in ipairs(Settings.about) do
  local key = row[1]
  local values = values_of(key)
  -- The three the panel leaves out are not measured in the reference rows.
  local skip = opts.reference and (key == "tune" or key == "cache" or key == "giltdpi")
  if (not want or want[key]) and values and not skip then
    local t0, cells = os.clock(), { key }
    for _, c in ipairs(ctxs) do
      local changed, failed = false, false
      -- A flora reference row paints no pattern, and the pattern keys are
      -- read only by pattern.lua, which a page reaches only with a pattern
      -- set (compose.lua): they change nothing there and are written 0
      -- unpainted — edge and the perimeter keys excepted, which the band
      -- reads for flora too and which are measured.
      local shortcut = opts.reference and c.name:find("^ref/flora/", 1) and Settings.PATTERN[key] ~= nil and key ~= "edge"
      -- A one measured under an older rule is still a one: kept, not painted.
      local kept = not shortcut and earlier and earlier[c.name] and earlier[c.name][key] == "1"
      -- A one needs one value and one seed; a zero needs every value, and
      -- three seeds: what depends on the page's seed must hold for all.
      local function base_for(sv)
        if sv == 0 then return c.base end
        c.seedbases = c.seedbases or {}
        if not c.seedbases[sv] then c.seedbases[sv] = paint(c.spec, (c.set ~= "" and (c.set .. ", ") or "") .. "seed=" .. sv) end
        return c.seedbases[sv]
      end
      -- A one needs one value; a zero needs them all. The value that changed
      -- the left page is tried first, so a key with an effect is cheap.
      local vals = values
      if opts.reference and hit[key] then
        vals = { hit[key] }
        for _, v in ipairs(values) do if v ~= hit[key] then vals[#vals + 1] = v end end
      end
      for _, v in ipairs((kept or shortcut) and {} or vals) do
        for _, sv in ipairs({ 0, 1, 2, 3 }) do
          local set = (c.set ~= "" and (c.set .. ", ") or "") .. v
          if sv ~= 0 then set = set .. ", seed=" .. sv end
          local ok, body, err = pcall(paint, c.spec, set)
          if not ok or body == nil then
            io.stderr:write(key, " ", c.name, " ", set, ": ", tostring(ok and err or body), "\n")
            failed = true
          elseif body ~= base_for(sv) then
            changed = true
            if not hit[key] then hit[key] = v end
            break
          end
        end
        if changed then break end
      end
      cells[#cells + 1] = shortcut and "0" or ((kept or changed) and "1" or (failed and "E" or "0"))
    end
    io.stderr:write(key, " ", string.format("%.1f", os.clock() - t0), " s\n")
    cells[#cells + 1] = string.format("%.2f", os.clock() - t0)
    if opts.row then out:write(key, "\t", cells[2], "\t", cells[#cells], "\n")
    else
      written[#written + 1] = table.concat(cells, "\t") .. "\n"
      out:write(written[#written])
    end
    out:flush()
  end
end
if out ~= io.stdout then out:close() end
if opts.data then
  local work = opts.work or "build/settings-effect"
  os.execute("mkdir -p " .. work)
  local cells, order = parse_table(table.concat(written))
  write_data(opts.data, cells, work, order)
end
