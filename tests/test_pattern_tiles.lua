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
-- the usual neighbour radius, so their ring is their own nearest ring.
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

-- The neighbour rule, as a matrix: kinds (a dodecagon, a hexagon and a
-- square of stars_4_6_12, and a khatam cell of a uniform lattice) by
-- positions (full field; a hole beside; every ring neighbour left out
-- but still laid; a fragment in a clearing; a cell at the paper's
-- edge; a one-kind band), with the expected alone (isolated count)
-- and pruned (share 0) in each box, measured directly on
-- Pattern.field_edges -- and, for the band, on the painted page.
-- Alone (isolated count) and pruned (share 0) coincide while the ring
-- holds cells on the page; the clearing box, whose ring is empty in
-- the laid list itself, keeps share's convention of 1 there, and the
-- band box keeps its stated exception. The ring is per-cell, so a
-- dodecagon counts hexagon neighbours its hexagon target does not
-- return -- the boxes are kinds, not a symmetric relation.
do
  local function own_nearest(list, c)
    local best = math.huge
    for _, o in ipairs(list) do
      if o ~= c then
        local d = math.sqrt((o.x - c.x) ^ 2 + (o.y - c.y) ^ 2)
        if d > 1e-3 and d < best then best = d end
      end
    end
    return best
  end
  local function median_nearest(list)
    local ds = {}
    for _, c in ipairs(list) do ds[#ds + 1] = own_nearest(list, c) end
    table.sort(ds)
    return ds[math.max(1, math.floor(#ds / 2))]
  end
  local function ring_radius(list, c, med)
    return 1.6 * math.min(math.max(own_nearest(list, c), med), 1.6 * med)
  end
  local function records(list, skip)
    local g, by = {}, {}
    for _, c in ipairs(list) do
      if not (skip and skip[c]) then
        local r = { cell = c }
        g[#g + 1] = r
        by[c] = r
      end
    end
    return g, by
  end
  local function pick(list, kind, x, y)
    local best, bd = nil, math.huge
    for _, c in ipairs(list) do
      if kind == nil or c.kind == kind then
        local d = (c.x - x) ^ 2 + (c.y - y) ^ 2
        if d < bd then best, bd = c, d end
      end
    end
    return best
  end
  local function scenario(label, list, target, grounded, by, want_alone, want_iso, want_pruned)
    local info = Pattern.field_edges(list, grounded, {})
    local share = by and by[target] and info.share[by[target]]
    H.check((share == 0) == want_pruned, string.format("%s: share %s, pruned want %s",
      label, tostring(share), tostring(want_pruned)))
    H.check(info.isolated == want_iso, string.format("%s: %d isolated, want %d", label, info.isolated, want_iso))
    H.check(want_alone == (want_iso > 0), label .. ": alone expectation inconsistent")
  end

  local stars = Patterns.by_name.stars_4_6_12.cells({ x0 = -200, y0 = -200, x1 = 200, y1 = 200,
    size = 15, rng = Rng.new(1), opts = {}, style = {} })
  local khatam = Patterns.by_name.khatam.cells({ x0 = -200, y0 = -200, x1 = 200, y1 = 200,
    size = 28, rng = Rng.new(1), opts = {}, style = {} })
  local kinds = {
    { "dodecagon", stars, 12 }, { "hexagon", stars, 6 }, { "square", stars, 4 },
    { "khatam cell", khatam, nil },
  }
  for _, kd in ipairs(kinds) do
    local label, list, kind = kd[1], kd[2], kd[3]
    local med = median_nearest(list)
    local target = pick(list, kind, 15, 15)
    assert(target, label .. ": no cell of the kind")
    local ring = ring_radius(list, target, med)
    -- Full field: every cell grounded, nobody alone, nobody pruned.
    local g, by = records(list)
    scenario(label .. " full field", list, target, g, by, false, 0, false)
    -- A hole beside: the ring neighbours on one side left out.
    local skip = {}
    for _, c in ipairs(list) do
      if c ~= target and c.x > target.x and (c.x - target.x) ^ 2 + (c.y - target.y) ^ 2 < ring * ring then
        skip[c] = true
      end
    end
    g, by = records(list, skip)
    scenario(label .. " hole beside", list, target, g, by, false, 0, false)
    -- Every ring neighbour left out but still laid: alone and pruned.
    skip = {}
    for _, c in ipairs(list) do
      if c ~= target and (c.x - target.x) ^ 2 + (c.y - target.y) ^ 2 < ring * ring then skip[c] = true end
    end
    g, by = records(list, skip)
    scenario(label .. " neighbours left out", list, target, g, by, true, 1, true)
    -- A fragment in a clearing: the neighbours taken out of the laid
    -- list itself, four spacings wide. Alone by the count, but not
    -- pruned: its ring is empty in the list, so its share keeps the
    -- convention's 1 (see Pattern.field_edges' rule).
    local clear = {}
    local cd = 4 * own_nearest(list, target)
    for _, c in ipairs(list) do
      if c == target or (c.x - target.x) ^ 2 + (c.y - target.y) ^ 2 >= cd * cd then clear[#clear + 1] = c end
    end
    g, by = records(clear)
    scenario(label .. " fragment in a clearing", clear, target, g, by, true, 1, false)
    -- At the paper's edge: the outermost cell of the kind, all grounded.
    local edge = assert(target)
    for _, c in ipairs(list) do
      if (kind == nil or c.kind == kind) and c.x < edge.x then edge = c end
    end
    g, by = records(list)
    scenario(label .. " at the paper's edge", list, edge, g, by, false, 0, false)
  end

  -- A one-kind band: the 12 mm band on 16:9 with narrow margins, where
  -- only the dodecagons fit across. The dodecagon kept on the left side
  -- is alone by the count (none of its ring is kept) and stays kept by
  -- the band exception; the side is not empty.
  local B = dofile("tests/pattern_perimeter.lua")
  local Compose = require("flora.compose")
  local Paint = require("flora.paint")
  local spec = B.spec("stars_4_6_12", 12, { "16:9", 160, 90 }, "cell", "light", { 25, 10, 8, 12 })
  Paint.reset_resources()
  local pt = Compose.page(spec)
  local keptat = nil
  for _, k in ipairs(pt.pattern.kept) do
    if math.abs(k.cell.x - (-20.047814931462)) < 1 and math.abs(k.cell.y - 175.05948397316) < 1 then
      keptat = k.cell
    end
  end
  H.check(keptat ~= nil, "band: the left side's dodecagon row is kept (not pruned)")
  if keptat then
    local gg = {}
    for _, k in ipairs(pt.pattern.kept) do gg[#gg + 1] = { cell = k.cell } end
    local byk = {}
    for _, r in ipairs(gg) do byk[r.cell] = r end
    local info = Pattern.field_edges(pt.pattern.all, gg, pt.pattern.onpage or {})
    H.check(info.share[byk[keptat]] == 0, "band: the kept dodecagon is alone by the count (share 0)")
  end

  -- The band exception's invariant, on the painted page: in a band, no
  -- alone cell remains kept except of the sparser kind (the dodecagon),
  -- at every width, both margin sets and both hard edges. A hexagon or
  -- square left alone in a band is a loose tile the exception must not
  -- save -- its ring exceeding the usual radius by rounding noise
  -- (1e-14 pt) is not the sparser kind.
  for _, w in ipairs({ 6, 8, 10, 12, 16 }) do
    for mi, margins in ipairs({ false, { 25, 10, 8, 12 } }) do
      for _, ed in ipairs({ "cell", "fade" }) do
        local sp = B.spec("stars_4_6_12", w, { "16:9", 160, 90 }, ed, "light", margins or nil)
        Paint.reset_resources()
        local p2 = Compose.page(sp)
        local info = Pattern.field_edges(p2.pattern.all, p2.pattern.kept, p2.pattern.onpage or {})
        for _, k in ipairs(p2.pattern.kept) do
          if info.share[k] == 0 then
            H.check(k.cell.kind == 12, string.format(
              "band %dmm margins=%d edge=%s: alone %s cell kept at %.1f,%.1f",
              w, mi, ed, tostring(k.cell.kind), k.cell.x, k.cell.y))
          end
        end
      end
    end
  end
end

H.done("pattern tiles")
