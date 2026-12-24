-- Pattern.row_phase remembers the offsets it measured (pattern.lua): a band
-- of whole rows painted again finds its offset without measuring it again,
-- and whatever changes what it would measure (a tuned value that sizes the
-- cells, the page's pattern scale, the pattern's own values, its cells
-- function) is measured anew, so the page is the one painted with nothing
-- remembered.
local H = dofile("tests/helper.lua")
local Pattern = require("flora.pattern")
local Patterns = require("flora.patterns")
local Compose = require("flora.compose")
local Paint = require("flora.paint")
local B = dofile("tests/pattern_perimeter.lua")

local measured = 0
local measure = Pattern.measure_row_phase
Pattern.measure_row_phase = function(...)
  measured = measured + 1
  return measure(...)
end

local function spec(name)
  return B.spec(name or "kikko", 12, B.PAPERS[1], "rows", "light")
end
local function body(s)
  Paint.reset_resources()
  return Compose.page(s):body()
end
-- The page painted with nothing remembered.
local function fresh(s)
  Pattern.forget_row_phases()
  return body(s)
end

Pattern.forget_row_phases()
measured = 0
local first = body(spec())
H.check(measured > 0, "a band of whole rows measured no offset")
local n = measured
H.check(body(spec()) == first, "the same page painted again differs")
H.check(measured == n, "the same page painted again measured its offset again")

-- Each change, made between two paintings in one process: the offset is
-- measured again and the page is the one painted with nothing remembered.
local function changed(what, apply, undo)
  Pattern.forget_row_phases()
  body(spec())
  apply()
  local before = measured
  local got = body(spec())
  H.check(measured > before, what .. ": the offset was not measured again")
  H.check(got == fresh(spec()), what .. ": the page differs from the one painted with nothing remembered")
  undo()
end

local FS = Pattern.FIELD_SCALE
local ref = FS.ref
changed("the field scale's reference width", function() FS.ref = ref * 0.3 end, function() FS.ref = ref end)
local floor = FS.floor
changed("the field scale's floor", function() FS.floor = 0.9 end, function() FS.floor = floor end)

local kikko = Patterns.by_name.kikko
local scale = kikko.scale
changed("the pattern's own scale", function() kikko.scale = scale * 1.25 end, function() kikko.scale = scale end)
-- A value of the pattern's own that is not among the arguments: the cells
-- function may read it, so it is part of the key.
local core = kikko.core
changed("a value of the pattern's own", function() kikko.core = core + 0.1 end, function() kikko.core = core end)
-- Values that differ only in what they are: a number and the string that
-- reads the same, and a string with a comma and an equals sign in it and the
-- two values it imitates.
kikko.va = 1
changed("a value that turns from a number to a string", function() kikko.va = "1" end, function() kikko.va = nil end)
kikko.va = "1,vb=2"
changed("a string that imitates two values", function() kikko.va = 1; kikko.vb = 2 end, function() kikko.va, kikko.vb = nil, nil end)
kikko.va = nil
local cells = kikko.cells
changed("a cells function swapped", function()
  kikko.cells = function(env)
    local out = cells(env)
    for _, c in ipairs(out) do for _, v in ipairs(c.verts) do v[2] = v[2] - 0.5 end end
    return out
  end
end, function() kikko.cells = cells end)

-- The page's own pattern scale.
do
  Pattern.forget_row_phases()
  body(spec())
  local before = measured
  local s = spec()
  s.pattern_scale = 1.5
  local got = body(s)
  H.check(measured > before, "pattern scale 1.5: the offset was not measured again")
  local s2 = spec()
  s2.pattern_scale = 1.5
  H.check(got == fresh(s2), "pattern scale 1.5: the page differs from the one painted with nothing remembered")
end

-- The chosen offset does not move when the period is perturbed by a
-- relative 1e-14 (another platform's last bits): shares within the
-- tolerance count as equal and the smallest t among them is chosen.
-- The configs below are ones where the strict choice moved.
do
  local function t_of(name, w, sc)
    local p = Patterns.by_name[name]
    local sp = B.spec(name, w, B.PAPERS[1], "rows", "light")
    sp.pattern_scale = sc
    local band = Pattern.perimeter_band(sp, p, {})
    H.check(band ~= nil, name .. " " .. w .. " mm: no band")
    if not band then return end
    local plan = Pattern.row_plan(sp, p, band.w)
    H.check(plan ~= nil, name .. " " .. w .. " mm: no row plan")
    if not plan then return end
    local bw, along, period0 = band.w, plan.along, plan.period
    local size = p.scale * (sc or 1) * plan.f
    local function chosen(period, ds, da)
      local oy = Pattern.measure_row_phase(p, size * (1 + (ds or 0)), bw, period, along * (1 + (da or 0)))
      return math.floor((bw - oy) / period * 48 + 0.5)
    end
    local t = chosen(period0)
    for _, eps in ipairs({ 1e-14, -1e-14 }) do
      local where = name .. " " .. w .. " mm, scale " .. (sc or 1) .. ": the row offset moved under a " .. eps
      H.check(chosen(period0 * (1 + eps)) == t, where .. " period change")
      H.check(chosen(period0, eps) == t, where .. " size change")
      H.check(chosen(period0, 0, eps) == t, where .. " along change")
      H.check(chosen(period0 * (1 + eps), eps, eps) == t, where .. " change of all three")
    end
  end
  t_of("hexagram_lattice", 12)
  t_of("hexagram_lattice", 20)
  t_of("khatam", 8)
  -- Where the next free offset straddled the threshold of equal shares.
  t_of("hexagram_lattice", 12, 0.5)
  t_of("hexagram_lattice", 15, 0.5)
  t_of("hexagram_lattice", 17, 0.7)
end

-- A hexagram_lattice band of whole rows lays no star's flat side on the
-- paper's edge, where half its contour shows as dashes. One paper: the
-- three give the same geometry.
for _, paper in ipairs({ B.PAPERS[1] }) do
  for _, w in ipairs({ 6, 12, 20 }) do
    local p = Patterns.by_name.hexagram_lattice
    local sp = B.spec(p.name, w, paper, "rows", "light")
    local band = Pattern.perimeter_band(sp, p, {})
    local plan = band and Pattern.row_plan(sp, p, band.w)
    assert(band and plan, "no band of whole rows")
    local size = p.scale * plan.f
    local oy = measure(p, size, band.w, plan.period, plan.along)
    local laid = p.cells({ x0 = -plan.along, y0 = -oy - plan.period, x1 = plan.along, y1 = plan.period - oy,
      size = size, opts = {}, style = {} })
    Pattern.shift_cells(laid, 0, oy)
    local edged = false
    for _, c in ipairs(laid) do
      local a = c.verts[#c.verts]
      for _, b in ipairs(c.verts) do
        edged = edged or math.abs(a[2]) < 1e-6 and math.abs(b[2]) < 1e-6
        a = b
      end
    end
    H.check(not edged, "hexagram_lattice " .. paper[1] .. " " .. w .. " mm: a cell's edge lies on the paper's edge")
  end
end

Pattern.measure_row_phase = measure
H.done("test_row_phase")
