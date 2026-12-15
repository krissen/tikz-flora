-- Counting a pattern's units at the field's edge (tests/pattern_matrix.lua,
-- tools/unit_measure.lua), on pattern.lua's kept cells:
--
--   M.count(kept, box) -> lone, open
--
-- lone: kolam dots with no kept loop round them; open: line ends (the
-- first and last point of every piece a cell draws: celtic's c.lines,
-- truchet's c.arcs) that meet no other end, inside box {x0, y0, x1, y1}
-- (the page: a line running off the paper ends there by design).

local M = {}

local function inside(x, y, P)
  local c, j = false, #P
  for i = 1, #P do
    local a, b = P[i], P[j]
    if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then c = not c end
    j = i
  end
  return c
end

local function ends(path)
  local first = path[1]
  local last = path[#path]
  local lx, ly = last[#last - 1], last[#last]
  return { first[2], first[3] }, { lx, ly }
end

function M.count(kept, box)
  local loops, dots, pieces = {}, {}, {}
  for _, k in ipairs(kept) do
    local c = k.cell
    if c.rests and c.verts and c.path and not c.circle then loops[#loops + 1] = c end
    if c.circle and c.paint and c.under then dots[#dots + 1] = c end
    for _, p in ipairs(c.lines or c.arcs or {}) do pieces[#pieces + 1] = p end
  end
  for _, l in ipairs(loops) do
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, q in ipairs(l.verts) do x0, y0, x1, y1 = math.min(x0, q[1]), math.min(y0, q[2]), math.max(x1, q[1]), math.max(y1, q[2]) end
    l._box = { x0, y0, x1, y1 }
  end
  local lone = 0
  for _, d in ipairs(dots) do
    local found = false
    for _, l in ipairs(loops) do
      local b = l._box
      if d.x > b[1] and d.x < b[3] and d.y > b[2] and d.y < b[4] and inside(d.x, d.y, l.verts) then found = true; break end
    end
    if not found then lone = lone + 1 end
  end
  local count = {}
  local function key(q) return string.format("%.1f,%.1f", q[1], q[2]) end
  for _, p in ipairs(pieces) do
    local a, b = ends(p)
    count[key(a)] = (count[key(a)] or 0) + 1
    count[key(b)] = (count[key(b)] or 0) + 1
  end
  local open = 0
  for k, n in pairs(count) do
    local x, y = k:match("^(.-),(.-)$")
    x, y = tonumber(x), tonumber(y)
    local inbox = not box or (x > box[1] and x < box[3] and y > box[2] and y < box[4])
    if n % 2 == 1 and inbox then open = open + 1 end
  end
  return lone, open
end

-- Truchet under ends=closed (pat_truchet.lua's reweave): every band end
-- inside the field is shared by exactly two arcs (its own and the arc or
-- hairpin it turns into), and no arc crosses, coincides with or touches
-- another except at the ends where bands join. On kept cells and
-- an inset box as M.count's:
--
--   M.truchet(kept, box, deep) -> open, crossings
--
-- A branching hairpin (one per pair of neighbouring ends, as the first
-- prototype drew) gives the ends it touches three arcs, and a hairpin on
-- the kept side crosses the tiles' own arcs: both fail here. `deep`
-- false skips the crossing count (the expensive part).
local function polyline(path)
  local pts, cur = {}, nil
  for _, c in ipairs(path) do
    if c[1] == "m" then
      cur = { c[2], c[3] }; pts[#pts + 1] = cur
    elseif c[1] == "c" and cur then
      local p0, p1, p2, p3 = cur, { c[2], c[3] }, { c[4], c[5] }, { c[6], c[7] }
      for i = 1, 12 do
        local t, u = i / 12, 1 - i / 12
        pts[#pts + 1] = { u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1],
          u * u * u * p0[2] + 3 * u * u * t * p1[2] + 3 * u * t * t * p2[2] + t * t * t * p3[2] }
      end
      cur = p3
    elseif c[1] == "l" then
      cur = { c[2], c[3] }; pts[#pts + 1] = cur
    end
  end
  return pts
end

-- A path's sampled points, for checks that measure where it runs.
M.polyline = polyline

-- With `bw` (the painted band's full width) a third value comes back:
-- the least centreline distance between sampled points of pieces that
-- share no end, searched within a band width (buckets a band wide:
-- every pair closer than that is in neighbouring buckets). Bands
-- touch in the paint exactly when that distance is no more than bw.
function M.truchet(kept, box, deep, bw)
  local pieces = {}
  for _, k in ipairs(kept) do
    for _, p in ipairs(k.cell.arcs or {}) do pieces[#pieces + 1] = p end
  end
  -- Ends clustered within 0.2 pt: the same point computed from a
  -- tile arc's trigonometry and from a hairpin's midpoint can differ
  -- by a few hundredths, straddling any rounding key; distinct ends
  -- stand at least half a tile apart.
  local epts = {}
  for _, p in ipairs(pieces) do
    local a, b = ends(p)
    epts[#epts + 1] = a
    epts[#epts + 1] = b
  end
  local parent = {}
  local function root(i)
    while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end
    return i
  end
  local egrid = {}
  for i, q in ipairs(epts) do
    parent[i] = i
    local gx, gy = math.floor(q[1]), math.floor(q[2])
    for ix = gx - 1, gx + 1 do
      for iy = gy - 1, gy + 1 do
        for _, j in ipairs(egrid[ix .. "," .. iy] or {}) do
          local o = epts[j]
          if math.abs(o[1] - q[1]) < 0.2 and math.abs(o[2] - q[2]) < 0.2 then
            local ri, rj = root(i), root(j)
            if ri ~= rj then parent[rj] = ri end
          end
        end
      end
    end
    local bk = gx .. "," .. gy
    egrid[bk] = egrid[bk] or {}
    egrid[bk][#egrid[bk] + 1] = i
  end
  local clusters = {}
  for i, q in ipairs(epts) do
    local r = root(i)
    local c = clusters[r]
    if not c then c = { n = 0, x = q[1], y = q[2] }; clusters[r] = c end
    c.n = c.n + 1
  end
  local open = 0
  for c in pairs(clusters) do
    local cl = clusters[c]
    local inbox = not box or (cl.x > box[1] and cl.x < box[3] and cl.y > box[2] and cl.y < box[4])
    if inbox and cl.n ~= 2 then open = open + 1 end
  end
  -- Each piece as a polyline (its cubics sampled), then every pair of
  -- segments the buckets bring together: a proper crossing, segments
  -- lying on each other (coincident, in whole or in part), or any
  -- touching at all counts — except the one meeting two bands have:
  -- at a point that is an end of both pieces, where they join. A
  -- meeting at a sampled point in either piece's middle (a tangency
  -- at a hairpin's apex, say) is a crossing here, as is an end landing
  -- on another segment.
  if deep == false then return open, 0 end
  local segs, buckets, piece_ends, piece_pts = {}, {}, {}, {}
  local BS = 24
  for pi_, p in ipairs(pieces) do
    local pts = polyline(p)
    piece_ends[pi_] = { pts[1], pts[#pts] }
    piece_pts[pi_] = pts
    for i = 1, #pts - 1 do
      local a, b = pts[i], pts[i + 1]
      local id = #segs + 1
      segs[id] = { a, b, pi_ }
      for ix = math.floor(math.min(a[1], b[1]) / BS), math.floor(math.max(a[1], b[1]) / BS) do
        for iy = math.floor(math.min(a[2], b[2]) / BS), math.floor(math.max(a[2], b[2]) / BS) do
          local bk = ix .. "," .. iy
          buckets[bk] = buckets[bk] or {}
          buckets[bk][#buckets[bk] + 1] = id
        end
      end
    end
  end
  local function near(p, q) return math.abs(p[1] - q[1]) < 1e-6 and math.abs(p[2] - q[2]) < 1e-6 end
  local function at_end(p, piece)
    local e = piece_ends[piece]
    return e and (near(p, e[1]) or near(p, e[2]))
  end
  local function cross(o, a, b) return (a[1] - o[1]) * (b[2] - o[2]) - (a[2] - o[2]) * (b[1] - o[1]) end
  local EPS = 1e-7
  local function on(p, q, r)
    return math.abs(cross(p, q, r)) < EPS and r[1] >= math.min(p[1], q[1]) - 1e-6
      and r[1] <= math.max(p[1], q[1]) + 1e-6 and r[2] >= math.min(p[2], q[2]) - 1e-6
      and r[2] <= math.max(p[2], q[2]) + 1e-6
  end
  local function hits(s1, s2)
    if s1[3] == s2[3] then return false end
    local a, b, c, d = s1[1], s1[2], s2[1], s2[2]
    -- Coincident segments: collinear, with a positive length in common
    -- (identical segments are the whole of it). A collinear meeting at
    -- a point only is judged by the touches below.
    if math.abs(cross(a, b, c)) < EPS and math.abs(cross(a, b, d)) < EPS then
      local ax = math.abs(b[1] - a[1]) >= math.abs(b[2] - a[2]) and 1 or 2
      local lo = math.max(math.min(a[ax], b[ax]), math.min(c[ax], d[ax]))
      local hi = math.min(math.max(a[ax], b[ax]), math.max(c[ax], d[ax]))
      if hi - lo > 1e-6 then return true end
    end
    local d1, d2, d3, d4 = cross(c, d, a), cross(c, d, b), cross(a, b, c), cross(a, b, d)
    if ((d1 > EPS and d2 < -EPS) or (d1 < -EPS and d2 > EPS)) and ((d3 > EPS and d4 < -EPS) or (d3 < -EPS and d4 > EPS)) then
      return true
    end
    -- A touch: an end of one segment on the other, endpoints included.
    -- Not a hit only where the point ends both pieces: two bands
    -- joining there.
    local function touch(p, q, r)
      return on(q, r, p) and not (at_end(p, s1[3]) and at_end(p, s2[3]))
    end
    if touch(a, c, d) or touch(b, c, d) then return true end
    if touch(c, a, b) or touch(d, a, b) then return true end
    return false
  end
  local crossings, seen = 0, {}
  for _, list in pairs(buckets) do
    for i = 1, #list do
      for j = i + 1, #list do
        local a, b = list[i], list[j]
        if a ~= b and not seen[a .. "|" .. b] then
          seen[a .. "|" .. b] = true
          if hits(segs[a], segs[b]) then crossings = crossings + 1 end
        end
      end
    end
  end
  local mind = math.huge
  if bw and bw > 0 then
    local joined = {}
    local function is_joined(i, j)
      local k = i .. "|" .. j
      if joined[k] == nil then
        local jn = false
        for _, p in ipairs(piece_ends[i]) do
          for _, q in ipairs(piece_ends[j]) do if near(p, q) then jn = true end end
        end
        joined[k] = jn
      end
      return joined[k]
    end
    local grid = {}
    for pi_, pts in ipairs(piece_pts) do
      for _, q in ipairs(pts) do
        local bk = math.floor(q[1] / bw) .. "," .. math.floor(q[2] / bw)
        grid[bk] = grid[bk] or {}
        grid[bk][#grid[bk] + 1] = { q, pi_ }
      end
    end
    for pi_, pts in ipairs(piece_pts) do
      for _, q in ipairs(pts) do
        local gx, gy = math.floor(q[1] / bw), math.floor(q[2] / bw)
        for ix = gx - 1, gx + 1 do
          for iy = gy - 1, gy + 1 do
            for _, o in ipairs(grid[ix .. "," .. iy] or {}) do
              if o[2] > pi_ and not is_joined(pi_, o[2]) then
                local d = math.sqrt((o[1][1] - q[1]) ^ 2 + (o[1][2] - q[2]) ^ 2)
                if d < mind then mind = d end
              end
            end
          end
        end
      end
    end
  end
  return open, crossings, mind
end

-- The least distance from any point painted by the kept cells' arcs
-- (sampled as M.truchet samples them) to any rectangle in `rects`
-- (each {x0, y0, x1, y1}): the centreline clearance the field's gap
-- is told against, before the band's half width is taken off it.
function M.clearance(kept, rects)
  local function point_d(q, r)
    local dx = math.max(r[1] - q[1], 0, q[1] - r[3])
    local dy = math.max(r[2] - q[2], 0, q[2] - r[4])
    return math.sqrt(dx * dx + dy * dy)
  end
  local function seg_d(q, a, b)
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and ((q[1] - a[1]) * dx + (q[2] - a[2]) * dy) / l2 or 0
    t = math.max(0, math.min(1, t))
    return math.sqrt((q[1] - a[1] - t * dx) ^ 2 + (q[2] - a[2] - t * dy) ^ 2)
  end
  local function seg_rect(a, b, r)
    local function inrect(q) return q[1] >= r[1] and q[1] <= r[3] and q[2] >= r[2] and q[2] <= r[4] end
    if inrect(a) or inrect(b) then return 0 end
    local function cross(o, p, q) return (p[1] - o[1]) * (q[2] - o[2]) - (p[2] - o[2]) * (q[1] - o[1]) end
    local function hits(c, d)
      local d1, d2, d3, d4 = cross(c, d, a), cross(c, d, b), cross(a, b, c), cross(a, b, d)
      return ((d1 > 0 and d2 <= 0) or (d1 < 0 and d2 >= 0) or d1 == 0 or d2 == 0)
        and ((d3 > 0 and d4 <= 0) or (d3 < 0 and d4 >= 0) or d3 == 0 or d4 == 0)
        and math.min(a[1], b[1]) <= math.max(c[1], d[1]) and math.max(a[1], b[1]) >= math.min(c[1], d[1])
        and math.min(a[2], b[2]) <= math.max(c[2], d[2]) and math.max(a[2], b[2]) >= math.min(c[2], d[2])
    end
    local corners = { { r[1], r[2] }, { r[3], r[2] }, { r[3], r[4] }, { r[1], r[4] } }
    for i = 1, 4 do
      if hits(corners[i], corners[i % 4 + 1]) then return 0 end
    end
    local best = math.min(point_d(a, r), point_d(b, r))
    for _, c in ipairs(corners) do best = math.min(best, seg_d(c, a, b)) end
    return best
  end
  local best = math.huge
  for _, k in ipairs(kept) do
    for _, p in ipairs(k.cell.arcs or {}) do
      local pts = polyline(p)
      for i = 1, #pts - 1 do
        for _, r in ipairs(rects) do
          local d = seg_rect(pts[i], pts[i + 1], r)
          if d < best then best = d end
        end
      end
      if #pts == 1 then
        for _, r in ipairs(rects) do best = math.min(best, point_d(pts[1], r)) end
      end
    end
  end
  return best
end

return M
