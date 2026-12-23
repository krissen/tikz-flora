-- The running-head mark against the corner bloom (docs/testing.md): how far
-- the bloom paints from its place, and what lies under a mark. Run from a
-- tree's root so that its lua/ is used.
--
--   texlua tools/mark_measure.lua bloom [--seeds N] [--styles LIST]
--          [--radii LIST] [--tilts LIST]
--   texlua tools/mark_measure.lua under SPEC... [--seeds N] [--density LIST]
--
-- bloom  Paints the hero alone at seeds 1 to N for each style (tune.hero),
--        radius (pt) and tilt (degrees; the default is tune's), and prints the least, median and largest reach of
--        its paint left, down, right and up of its centre, as shares of the
--        radius: the numbers an outline of the bloom must hold. `oval` is
--        the paint's furthest point against compose.bloom_extent's oval, 1 being
--        on it: above 1, a petal is outside.
-- under  For each SPEC (a page written with FLORA_SPEC_DIR set, as for
--        tools/preview.lua) and density: the mark's size and centre
--        (compose.header_marks), then at how many of the seeds 1 to N the
--        page's own paint falls inside the mark's inscribed circle, and the
--        mean count of painted points there: `bloom` the hero's, `plant`
--        the rest of the plants'. One line a mark; "none" for a page
--        without one. The page's reserves shape the plants, but their
--        clips are left out so that the paint is seen; paint inside a
--        reserve is not counted.
--
-- Points are the path points the painter's probe sees, so a count says
-- where paint lies, not how dark it is.

package.path = "./lua/?.lua;" .. package.path
require("flora.tune").gilt_dpi = 100
local Compose = require("flora.compose")
local Flower = require("flora.flower")
local Paint = require("flora.paint")
local Rng = require("flora.rng")
local Serial = require("flora.serial")
local Tune = require("flora.tune")

local USAGE = "usage: mark_measure.lua bloom|under [SPEC...] [options]"
local mode, opts, specs = arg[1], { seeds = "40", styles = "wedge", radii = "28", tilts = tostring(Tune.hero.tilt), density = "" }, {}
do
  local i = 2
  while i <= #arg do
    local name = arg[i]:match("^%-%-(%a+)$")
    if name then
      assert(opts[name] and arg[i + 1], USAGE)
      opts[name], i = arg[i + 1], i + 2
    else
      specs[#specs + 1], i = arg[i], i + 1
    end
  end
end
local seeds = assert(math.tointeger(tonumber(opts.seeds)), USAGE)
assert(seeds >= 1, USAGE)

local function each(list, fn)
  for v in list:gmatch("[^,]+") do fn(v) end
end

local function bloom()
  print("style\tradius\ttilt\tside\tleast\tmedian\tlargest")
  each(opts.styles, function(style)
    each(opts.radii, function(radius) each(opts.tilts, function(tilt)
      local R, deg = assert(tonumber(radius), USAGE), assert(tonumber(tilt), USAGE)
      local reach = { left = {}, down = {}, right = {}, up = {}, oval = {} }
      Tune._with({ hero = { style = style, tilt = deg } }, function()
        local side, down, up = Compose.bloom_extent()
        for seed = 1, seeds do
          local far = { left = 0, down = 0, right = 0, up = 0, oval = 0 }
          local pt = Paint.new({ backend = "pdf" })
          pt.probe = function(x, y, pad)
            far.left, far.right = math.max(far.left, pad - x), math.max(far.right, pad + x)
            far.down, far.up = math.max(far.down, pad - y), math.max(far.up, pad + y)
            local u, v = (math.abs(x) + pad) / side, (math.abs(y) + pad) / (y < 0 and down or up)
            far.oval = math.max(far.oval, math.sqrt(u * u + v * v))
          end
          Flower.hero(pt, Rng.new(seed):fork("hero"), { 0, 0, R })
          for name, v in pairs(far) do reach[name][seed] = v / R end
        end
      end)
      for _, name in ipairs({ "left", "down", "right", "up", "oval" }) do
        local v = reach[name]
        table.sort(v)
        print(string.format("%s\t%g\t%g\t%s\t%.2f\t%.2f\t%.2f", style, R, deg, name, v[1], v[math.ceil(#v / 2)], v[#v]))
      end
    end) end)
  end)
end

-- Paints `spec`, calling see(x, y, tag) for every painted point outside its
-- reserves; "hero" is the tag of the bloom's own.
local function points(spec, see)
  local P = getmetatable(Paint.new({ backend = "pdf" })).__index
  local begin, hero = P.clip_begin, Flower.hero
  local open, in_hero = {}, false
  -- The page's own clips start at the paper's corner; the probe records
  -- nothing inside a clip, so those are not begun.
  P.clip_begin = function(pt, cmds)
    local c = cmds[1]
    open[#open + 1] = not (c[1] == "m" and c[2] == 0 and c[3] == 0)
    if open[#open] then return begin(pt, cmds) end
  end
  local finish = P.clip_end
  P.clip_end = function(pt)
    if table.remove(open) then return finish(pt) end
  end
  Flower.hero = function(...)
    in_hero = true
    hero(...)
    in_hero = false
  end
  spec.probe = function(x, y, _, tag)
    for _, r in ipairs(spec.reserve or {}) do
      if x > r[1] and x < r[3] and y > r[2] and y < r[4] then return end
    end
    see(x, y, in_hero and "hero" or tag)
  end
  local ok, err = pcall(Compose.page, spec)
  P.clip_begin, P.clip_end, Flower.hero = begin, finish, hero
  assert(ok, err)
end

local function under()
  assert(#specs > 0, USAGE)
  print("spec\tdensity\tsize\tx\ty\tbloom seeds\tbloom points\tplant seeds\tplant points\tseeds")
  for _, path in ipairs(specs) do
    local f = assert(io.open(path))
    local text = f:read("a")
    f:close()
    each(opts.density ~= "" and opts.density or "page", function(density)
      local function page(seed)
        local s = Serial.decode(text)
        s.seed = seed
        if density ~= "page" then
          s.mix = s.mix or {}
          s.mix.density = assert(tonumber(density), USAGE)
        end
        return s
      end
      local marks = Compose.header_marks(page(1))
      if #marks == 0 then print(path .. "\t" .. density .. "\tnone") end
      if #marks == 0 then return end
      -- The first frame's mark: the one in the paper's upper left corner.
      local m = marks[1]
      local mx, r = page(1).text.x0 - 6, m.size / 2
      local hit = { hero = { 0, 0 }, plant = { 0, 0 } }
      for seed = 1, seeds do
        local n = { hero = 0, plant = 0 }
        points(page(seed), function(x, y, tag)
          if tag == "ornaments" or tag == "title" or (x - mx) ^ 2 + (y - m.y) ^ 2 > r * r then return end
          local k = tag == "hero" and "hero" or "plant"
          n[k] = n[k] + 1
        end)
        for k, v in pairs(n) do
          hit[k][1], hit[k][2] = hit[k][1] + (v > 0 and 1 or 0), hit[k][2] + v / seeds
        end
      end
      print(string.format("%s\t%s\t%.1f\t%.1f\t%.1f\t%d\t%.0f\t%d\t%.0f\t%d", path, density, m.size, mx, m.y,
        hit.hero[1], hit.hero[2], hit.plant[1], hit.plant[2], seeds))
    end)
  end
end

assert(({ bloom = bloom, under = under })[mode], USAGE)()
