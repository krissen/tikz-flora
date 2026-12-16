-- Whether a setting changes the page, in drawn states (--sample):
--
--   texlua tools/settings_effect.lua --sample FILE --realsize --out FILE
--
-- Run from the repository root. FILE is a list of states with the keys to
-- paint in each (site/tests/sample-states.mjs draws states and lists the
-- keys visibility.js hides there), or a number N for N states drawn at
-- random painted for every key. Every listed key is painted with every
-- value (every entry of a table key) against the same page at seeds
-- 0-3: a one needs one value and one seed, a zero every value and three
-- seeds; a failed paint is E, a state over fifteen minutes T. Pattern
-- keys on a flora state are written 0 by the reference shortcut (named
-- in the mode column): the engine reads them only under a pattern
-- (compose.lua), proved by painting three flora layouts. This tool is
-- the withheld proof's painter only; the visibility rule itself is
-- conditions in site/src/lib/visibility.js over the catalog's reads.
--
-- Options:
--   --sample FILE|N  the list, or N random states (--seed, default 1)
--   --realsize       paint on the baked pages the mixer shows (per the
--                     manifest's specs); the proof uses it, never --scale
--   --scale F        this tool's own pages F times as large
--   --seed S         the random sample's seed (default 1)
--   --out FILE       write the table there (required)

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
  if a == "--realsize" then
    opts.realsize = true
    i = i + 1
  elseif a == "-j" then
    usage_error("-j was for the measurement sweeps, which are gone")
  elseif a == "--scale" and v then
    opts.scale = tonumber(v) or usage_error("--scale takes a number")
    i = i + 2
  elseif a == "--sample" and v then
    opts.sample = v
    i = i + 2
  elseif a == "--seed" and v then
    opts.seed = v
    i = i + 2
  elseif a == "--out" and v then
    opts.out = v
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
-- The values of a key: every value the catalog lists for it, two for a
-- number, and a small table where it takes one.
-- One entry at a time, every entry: a key changes a page if any entry does.
local TABLES = {}
do
  local mix = {}
  for _, g in ipairs(Catalog.mix) do
    -- Density is its own key (the distance-to-text slider), painted under
    -- "density" below, not as one entry of "mix": a mix row that changes
    -- the page must mean a kind other than density did it.
    for _, k in ipairs(g.kinds) do if k.key ~= "density" then mix[#mix + 1] = "mix={" .. k.key .. "=3}" end end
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

-- The settings that have a value to try, in the guide's order.
local KEYS = {}
for _, row in ipairs(Settings.about) do
  if values_of(row[1]) then KEYS[#KEYS + 1] = row[1] end
end

-- The withheld selection: states drawn fresh (a new seed after any rule
-- change), so the site's rule is checked where it was not fitted. Two forms:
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
      -- Columns: project, expression, layout, pattern, hero, backdrop,
      -- stage, edge, key (stage and edge "-" when the state has neither;
      -- older lists without them are read with both "-").
      local pr, ex, lay, pat, hero, bd, stage, edge, key = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)")
      if not pr then
        pr, ex, lay, pat, hero, bd, key = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)")
        stage, edge = "-", "-"
      end
      if pr and pr ~= "project" then
        local id = table.concat({ pr, ex, lay, pat, hero, bd, stage, edge }, "\t")
        if not byid[id] then
          byid[id] = { project = pr, expression = ex, layout = lay, pattern = pat, hero = hero, backdrop = bd, stage = stage, edge = edge, keys = {} }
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
        backdrop = math.random(2) == 1 and "light" or "dark", stage = "-", edge = "-", keys = KEYS,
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
  local function spec_page(page)
    if not spec_cache[page] then
      local path = "site/public/bake/spec-" .. page .. ".lua"
      local sf = io.open(path)
      if not sf then path = "site/public/bake/spec-" .. page .. "-engraved-20.lua"; sf = io.open(path) end
      assert(sf, "--realsize: no spec for page " .. page .. " (just site-bake first)")
      spec_cache[page] = Serial.decode(sf:read("a")); sf:close()
    end
    return copy(spec_cache[page])
  end
  local function spec_for(project, layout)
    local key = (project == "beamer" and "beamer" or "article") .. "/" .. layout
    local page = assert(realspec[key], "--realsize: no baked page for " .. key)
    return spec_page(page)
  end
  local f = assert(io.open(opts.out, "w"))
  f:write("project\texpression\tlayout\tpattern\thero\tbackdrop\tstage\tedge\tkey\tchanged" .. (listed and "\tmode" or "") .. "\n")
  -- The layouts the stage does not apply to (the theme stages no title
  -- page), as in the mixer (state.js).
  local TITLE_LAYOUTS = { flank = true, wreath = true, bouquet = true, scrollwork = true, title = true }
  for si, job in ipairs(jobs) do
    local project, expression, layout, pattern, hero, backdrop = job.project, job.expression, job.layout, job.pattern, job.hero, job.backdrop
    local stage, edge = job.stage or "-", job.edge or "-"
    -- A staged Beamer page is painted as its side layout on the staged
    -- bake (23 right, 24 left), as the mixer shows it.
    local staged = project == "beamer" and (stage == "left" or stage == "right") and not TITLE_LAYOUTS[layout]
    local painted = staged and stage or layout
    local spec
    if staged and opts.realsize then
      spec = spec_page(stage == "right" and 23 or 24)
    else
      spec = opts.realsize and spec_for(project, layout) or (project == "beamer" and copy(Slides) or copy(ARTICLE))
    end
    local set = { "layout=" .. painted }
    if pattern ~= "-" then set[#set + 1] = "pattern=" .. pattern end
    if pattern ~= "-" and edge ~= "-" then set[#set + 1] = "edge=" .. edge end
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
      f:write(string.format("%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s%s\n", project, expression, layout, pattern, hero, backdrop, stage, edge, key, cell, listed and ("\t" .. mode) or ""))
    end
    if not base then
      for _, key in ipairs(job.keys) do emit(key, "E", "painted") end
    else
      for _, key in ipairs(job.keys) do
        if listed and pattern == "-" and Settings.PATTERN[key] ~= nil and key ~= "edge" then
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

