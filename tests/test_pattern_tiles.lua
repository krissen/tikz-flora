-- No tile laid twice, and no tile lost.
--
-- A tile laid twice at one centre (stars_4_6_12's "%.2f" key gave a
-- centre on an axis two names, "-0.00" and "0.00") and a tile lost by a
-- matching rule that turns strict are the same fault from two sides:
-- points that are one place must have one name in the code. This test
-- measures sameness by distance and outline directly -- never by the
-- key the code under test uses -- over every pattern that lays cells,
-- at several sizes and boxes, and holds the tile counts of the two
-- patterns whose laying changed (the twelve-star tiling, the rhomb
-- pairing) to the distinct-tile counts measured by distance before
-- the change, so a fix that drops tiles fails here.
local H = dofile("tests/helper.lua")
local Patterns = require("flora.patterns")
local Pattern = require("flora.pattern")
local Rng = require("flora.rng")

local TOL = 0.01

-- Two cells are one tile twice when their centres coincide to TOL and
-- their outlines coincide vertex for vertex to TOL. (Two different
-- cells can share a centre -- a kolam dot inside its loop -- with
-- different outlines; those are not one tile twice.)
local function same_tile(a, b)
  if #a.verts ~= #b.verts then return false end
  local used = {}
  for _, v in ipairs(a.verts) do
    local hit = false
    for j, w in ipairs(b.verts) do
      if not used[j] and (v[1] - w[1]) ^ 2 + (v[2] - w[2]) ^ 2 <= TOL * TOL then
        used[j] = true
        hit = true
        break
      end
    end
    if not hit then return false end
  end
  return true
end

local function duplicates(cells)
  local grid, dup = {}, 0
  for _, c in ipairs(cells) do
    local gx, gy = math.floor(c.x), math.floor(c.y)
    local hit = false
    for i = -1, 1 do
      for j = -1, 1 do
        for _, o in ipairs(grid[(gx + i) .. "," .. (gy + j)] or {}) do
          if math.abs(o.x - c.x) <= TOL and math.abs(o.y - c.y) <= TOL and same_tile(o, c) then hit = true end
        end
      end
    end
    if hit then dup = dup + 1 end
    local k = gx .. "," .. gy
    grid[k] = grid[k] or {}
    grid[k][#grid[k] + 1] = c
  end
  return dup
end

local BOXES = { { -300, -210, 300, 210 }, { 0, 0, 480, 360 } }

for _, p in ipairs(Patterns.list) do
  for _, f in ipairs({ 0.63, 1, 1.37 }) do
    for bi, box in ipairs(BOXES) do
      local cells = p.cells({ x0 = box[1], y0 = box[2], x1 = box[3], y1 = box[4],
        size = p.scale * f, rng = Rng.new(11), opts = {}, style = {} })
      local dup = duplicates(cells)
      H.check(dup == 0, string.format("%s size=%.2f box=%d: %d tiles laid twice (of %d cells)",
        p.name, p.scale * f, bi, dup, #cells))
    end
  end
end

-- stars_4_6_12 keeps every tile: the distinct-centre counts by distance
-- before the dedup fix, at these sizes and boxes.
local STARS = {
  { 12, 723, 531 }, { 15, 483, 360 }, { 20, 291, 228 }, { 13.7, 553, 424 },
}
for _, row in ipairs(STARS) do
  for bi, box in ipairs(BOXES) do
    local cells = Patterns.by_name.stars_4_6_12.cells({ x0 = box[1], y0 = box[2], x1 = box[3], y1 = box[4],
      size = row[1], rng = Rng.new(3), opts = {}, style = {} })
    H.check(#cells == row[bi + 1], string.format("stars_4_6_12 size=%s box=%d: %d tiles, %d places",
      row[1], bi, #cells, row[bi + 1]))
  end
end

-- penrose_rhombs keeps every rhomb its pairing made before (seed 5, as
-- measured): the count at these sizes and boxes.
local PENROSE = {
  { 12, 2685, 1918 }, { 16, 1615, 1169 }, { 20, 1105, 801 },
}
for _, row in ipairs(PENROSE) do
  for bi, box in ipairs(BOXES) do
    local cells = Patterns.by_name.penrose_rhombs.cells({ x0 = box[1], y0 = box[2], x1 = box[3], y1 = box[4],
      size = row[1], rng = Rng.new(5), opts = {}, style = {} })
    H.check(#cells == row[bi + 1], string.format("penrose_rhombs size=%s box=%d: %d rhombs, %d before",
      row[1], bi, #cells, row[bi + 1]))
  end
end

-- No stars_4_6_12 cell stands alone in a full field: the dodecagons'
-- nearest centres stand 1.73 times the median nearest distance, past
-- the usual neighbour radius, so they take their own nearest ring.
do
  local cells = Patterns.by_name.stars_4_6_12.cells({ x0 = -200, y0 = -200, x1 = 200, y1 = 200,
    size = 15, rng = Rng.new(1), opts = {}, style = {} })
  local grounded = {}
  for _, c in ipairs(cells) do grounded[#grounded + 1] = { cell = c } end
  local info = Pattern.field_edges(cells, grounded, {})
  H.check(info.isolated == 0, string.format("stars_4_6_12: %d cells stand alone in a full field", info.isolated))
end

-- Its period along x is found again (the shifted centres keyed "-0.0"
-- against a "0.0" lookup): 2(a12+a4) at its own size 15. Along y the
-- repeat stands past the search bound, so there is none.
do
  local px, py = Pattern.periods(Patterns.by_name.stars_4_6_12)
  H.check(px ~= nil and math.abs(px - 70.980762113533) < 1e-6,
    "stars_4_6_12: period along x is " .. tostring(px) .. ", not 70.980762113533")
  H.check(py == nil, "stars_4_6_12: period along y is " .. tostring(py) .. ", not nil")
end

H.done("pattern tiles")
