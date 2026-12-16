-- Counting a pattern's units at the field's edge (tests/pattern_matrix.lua,
-- tools/unit_measure.lua), on pattern.lua's kept cells:
--
--   M.count(kept, box) -> lone, open
--
-- lone: kolam dots with no kept loop round them; open: line ends (the
-- first and last point of every piece a cell draws: celtic's c.lines,
-- truchet's c.arcs) that meet no other end, inside box {x0, y0, x1, y1}
-- (the page: a line running off the paper ends there by design).

local K = require("flora.pat_kit")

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
  -- Ends meeting counted by nearness (K.nearset): one end computed
  -- from the two pieces' own points differs by rounding noise, which
  -- a printed decimal key splits at its boundaries.
  local seen = K.nearset(1e-4)
  for _, p in ipairs(pieces) do
    local a, b = ends(p)
    for _, q in ipairs({ a, b }) do
      local e = seen:find(q[1], q[2])
      if e then e.n = e.n + 1 else seen:add(q[1], q[2], { n = 1 }) end
    end
  end
  local open = 0
  for _, e in ipairs(seen.entries) do
    local inbox = not box or (e.x > box[1] and e.x < box[3] and e.y > box[2] and e.y < box[4])
    if e.v.n % 2 == 1 and inbox then open = open + 1 end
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
        local lst = egrid[ix * 100003 + iy]
        if lst then
          for _, j in ipairs(lst) do
            local o = epts[j]
            if math.abs(o[1] - q[1]) < 0.2 and math.abs(o[2] - q[2]) < 0.2 then
              local ri, rj = root(i), root(j)
              if ri ~= rj then parent[rj] = ri end
            end
          end
        end
      end
    end
    local bk = gx * 100003 + gy
    local lst = egrid[bk]
    if not lst then lst = {}; egrid[bk] = lst end
    lst[#lst + 1] = i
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
      segs[id] = { a, b, pi_,
        math.min(a[1], b[1]), math.max(a[1], b[1]), math.min(a[2], b[2]), math.max(a[2], b[2]) }
      for ix = math.floor(segs[id][4] / BS), math.floor(segs[id][5] / BS) do
        for iy = math.floor(segs[id][6] / BS), math.floor(segs[id][7] / BS) do
          local bk = ix * 100003 + iy
          local lst = buckets[bk]
          if not lst then lst = {}; buckets[bk] = lst end
          lst[#lst + 1] = id
        end
      end
    end
  end
  local EPS = 1e-7
  -- Whether segments a-b and c-d cross, coincide over a length, or
  -- touch at an end on the other -- except a touch at a point ending
  -- both pieces, where two bands join. Scalar arithmetic throughout
  -- (the crosses the old nested helpers recomputed are taken once),
  -- with the same values and comparisons as the helpers it replaces.
  local function hits(ax, ay, bx, by, cx, cy, dx, dy, e1, e2)
    local dabc = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
    local dabd = (bx - ax) * (dy - ay) - (by - ay) * (dx - ax)
    -- Coincident segments: collinear, with a positive length in common
    -- (identical segments are the whole of it). A collinear meeting at
    -- a point only is judged by the touches below.
    if math.abs(dabc) < EPS and math.abs(dabd) < EPS then
      local lo, hi
      if math.abs(bx - ax) >= math.abs(by - ay) then
        lo = math.max(math.min(ax, bx), math.min(cx, dx))
        hi = math.min(math.max(ax, bx), math.max(cx, dx))
      else
        lo = math.max(math.min(ay, by), math.min(cy, dy))
        hi = math.min(math.max(ay, by), math.max(cy, dy))
      end
      if hi - lo > 1e-6 then return true end
    end
    local dcda = (dx - cx) * (ay - cy) - (dy - cy) * (ax - cx)
    local dcdb = (dx - cx) * (by - cy) - (dy - cy) * (bx - cx)
    if ((dcda > EPS and dcdb < -EPS) or (dcda < -EPS and dcdb > EPS))
      and ((dabc > EPS and dabd < -EPS) or (dabc < -EPS and dabd > EPS)) then
      return true
    end
    -- A touch: an end of one segment on the other (collinear within
    -- EPS and inside its box expanded by 1e-6), endpoints included,
    -- unless the point ends both pieces.
    local function at_end(px, py, e)
      return (math.abs(px - e[1][1]) < 1e-6 and math.abs(py - e[1][2]) < 1e-6)
        or (math.abs(px - e[2][1]) < 1e-6 and math.abs(py - e[2][2]) < 1e-6)
    end
    local function touch(px, py, qx, qy, rx, ry, cr)
      return math.abs(cr) < EPS
        and px >= math.min(qx, rx) - 1e-6 and px <= math.max(qx, rx) + 1e-6
        and py >= math.min(qy, ry) - 1e-6 and py <= math.max(qy, ry) + 1e-6
        and not (at_end(px, py, e1) and at_end(px, py, e2))
    end
    if touch(ax, ay, cx, cy, dx, dy, dcda) then return true end
    if touch(bx, by, cx, cy, dx, dy, dcdb) then return true end
    if touch(cx, cy, ax, ay, bx, by, dabc) then return true end
    if touch(dx, dy, ax, ay, bx, by, dabd) then return true end
    return false
  end
  local crossings, seen = 0, {}
  local nsegs = #segs
  for _, list in pairs(buckets) do
    for i = 1, #list do
      for j = i + 1, #list do
        local a, b = list[i], list[j]
        if a ~= b then
          local sa, sb = segs[a], segs[b]
          -- Segment boxes more than the touch tolerance apart cannot
          -- cross, coincide or touch; same-piece segments never hit.
          if sa[3] ~= sb[3]
            and not (sa[5] + 2e-6 < sb[4] or sb[5] + 2e-6 < sa[4]
              or sa[7] + 2e-6 < sb[6] or sb[7] + 2e-6 < sa[6]) then
            local key = a * (nsegs + 1) + b
            if not seen[key] then
              seen[key] = true
              if hits(sa[1][1], sa[1][2], sa[2][1], sa[2][2], sb[1][1], sb[1][2], sb[2][1], sb[2][2],
                  piece_ends[sa[3]], piece_ends[sb[3]]) then
                crossings = crossings + 1
              end
            end
          end
        end
      end
    end
  end
  local mind = math.huge
  if bw and bw > 0 then
    local function near(p, q) return math.abs(p[1] - q[1]) < 1e-6 and math.abs(p[2] - q[2]) < 1e-6 end
    local joined = {}
    local npieces = #piece_ends
    local function is_joined(i, j)
      local k = i * (npieces + 1) + j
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
        local bk = math.floor(q[1] / bw) * 100003 + math.floor(q[2] / bw)
        local lst = grid[bk]
        if not lst then lst = {}; grid[bk] = lst end
        lst[#lst + 1] = { q, pi_ }
      end
    end
    -- Squared distances throughout: the least distance is the square
    -- root of the least squared distance.
    local best2 = math.huge
    for pi_, pts in ipairs(piece_pts) do
      for _, q in ipairs(pts) do
        local gx, gy = math.floor(q[1] / bw), math.floor(q[2] / bw)
        for ix = gx - 1, gx + 1 do
          for iy = gy - 1, gy + 1 do
            local lst = grid[ix * 100003 + iy]
            if lst then
              for _, o in ipairs(lst) do
                if o[2] > pi_ and not is_joined(pi_, o[2]) then
                  local d2 = (o[1][1] - q[1]) ^ 2 + (o[1][2] - q[2]) ^ 2
                  if d2 < best2 then best2 = d2 end
                end
              end
            end
          end
        end
      end
    end
    mind = math.sqrt(best2)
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
  -- One rectangle at a time, its corners taken once: a segment in or
  -- crossing the rectangle settles the whole measure at 0, as the
  -- per-segment measure's minimum did.
  local best = math.huge
  for _, r in ipairs(rects) do
    local rx0, ry0, rx1, ry1 = r[1], r[2], r[3], r[4]
    local c1x, c1y, c2x, c2y, c3x, c3y, c4x, c4y = rx0, ry0, rx1, ry0, rx1, ry1, rx0, ry1
    local function seg_hits(ax, ay, bx, by)
      -- Segment a-b against the rectangle's four edges, as the old
      -- per-segment hits judged them (crosses and box overlaps).
      local edges = { c1x, c1y, c2x, c2y, c2x, c2y, c3x, c3y, c3x, c3y, c4x, c4y, c4x, c4y, c1x, c1y }
      for e = 1, 7, 2 do
        local cx, cy, dx, dy = edges[e], edges[e + 1], edges[e + 2], edges[e + 3]
        local d1 = (dx - cx) * (ay - cy) - (dy - cy) * (ax - cx)
        local d2 = (dx - cx) * (by - cy) - (dy - cy) * (bx - cx)
        local d3 = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        local d4 = (bx - ax) * (dy - ay) - (by - ay) * (dx - ax)
        if (((d1 > 0 and d2 <= 0) or (d1 < 0 and d2 >= 0) or d1 == 0 or d2 == 0)
          and ((d3 > 0 and d4 <= 0) or (d3 < 0 and d4 >= 0) or d3 == 0 or d4 == 0)
          and math.min(ax, bx) <= math.max(cx, dx) and math.max(ax, bx) >= math.min(cx, dx)
          and math.min(ay, by) <= math.max(cy, dy) and math.max(ay, by) >= math.min(cy, dy)) then
          return true
        end
      end
      return false
    end
    for _, k in ipairs(kept) do
      for _, p in ipairs(k.cell.arcs or {}) do
        local pts = polyline(p)
        if #pts == 1 then
          local d = point_d(pts[1], r)
          if d < best then best = d end
        end
        for i = 1, #pts - 1 do
          local a, b = pts[i], pts[i + 1]
          if (a[1] >= rx0 and a[1] <= rx1 and a[2] >= ry0 and a[2] <= ry1)
            or (b[1] >= rx0 and b[1] <= rx1 and b[2] >= ry0 and b[2] <= ry1)
            or seg_hits(a[1], a[2], b[1], b[2]) then
            return 0
          end
          local d = math.min(point_d(a, r), point_d(b, r),
            seg_d({ c1x, c1y }, a, b), seg_d({ c2x, c2y }, a, b),
            seg_d({ c3x, c3y }, a, b), seg_d({ c4x, c4y }, a, b))
          if d < best then best = d end
        end
      end
    end
  end
  return best
end

return M
