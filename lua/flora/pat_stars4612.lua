-- Twelve-, six- and four-pointed stars: Hankin's polygons-in-contact
-- method on the 4.6.12 tiling (dodecagons, hexagons and squares, edge to
-- edge), as in pat_stars.lua for 4.8.8: from the midpoint of every tile
-- edge two rays leave at the contact angle and meet their neighbours';
-- each tile keeps the star its rays outline, and the tiling itself is
-- never drawn. Kaplan, "Islamic star patterns from polygons in contact",
-- Graphics Interface 2005 (the source pat_stars.lua cites; read for
-- 4.8.8 there).
--
-- The tiling is generated from one dodecagon at the origin by adjacency:
-- a tile's neighbours alternate between the other two kinds round it, so
-- a neighbour's kind and turning follow from the edge it shares.
--
-- The contact angle is fixed at 44 degrees, the mock's; its tags
-- group it with stars_8_4, so it joins pattern={star=1} picks.

local sin, cos, pi, sqrt = math.sin, math.cos, math.pi, math.sqrt

local function apothem(n, s) return s / (2 * math.tan(pi / n)) end
local function circum(n, s) return s / (2 * sin(pi / n)) end

-- The regular n-gon of side s centred at (cx, cy), first vertex at a0
-- degrees, counter-clockwise (pat_stars.lua's regular).
local function regular(cx, cy, n, s, a0)
  local R = circum(n, s)
  local P = {}
  for k = 0, n - 1 do
    local a = (a0 + 360 * k / n) * pi / 180
    P[#P + 1] = { cx + R * cos(a), cy + R * sin(a) }
  end
  return P
end

-- The star of polygon P (counter-clockwise) at contact angle th:
-- pat_stars.lua's, unchanged.
local function star(P, th)
  local n, mids, dirs = #P, {}, {}
  for i = 1, n do
    local a, b = P[i], P[i % n + 1]
    local ex, ey = b[1] - a[1], b[2] - a[2]
    local l = sqrt(ex * ex + ey * ey)
    mids[i] = { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 }
    dirs[i] = { ex / l, ey / l }
  end
  local ct, st = cos(th), sin(th)
  local out = {}
  for i = 1, n do
    local j = i % n + 1
    local m1, e1, m2, e2 = mids[i], dirs[i], mids[j], dirs[j]
    local ax, ay = e1[1] * ct - e1[2] * st, e1[1] * st + e1[2] * ct
    local bx, by = -e2[1] * ct - e2[2] * st, e2[1] * st - e2[2] * ct
    local den = ax * (-by) + ay * bx
    local dx, dy = m2[1] - m1[1], m2[2] - m1[2]
    local t = math.abs(den) > 1e-9 and (dx * (-by) + dy * bx) / den or 0
    out[#out + 1] = m1
    out[#out + 1] = { m1[1] + t * ax, m1[2] + t * ay }
  end
  return out
end

local function path(pts)
  local c = { { "m", pts[1][1], pts[1][2] } }
  for i = 2, #pts do c[#c + 1] = { "l", pts[i][1], pts[i][2] } end
  c[#c + 1] = { "z" }
  return c
end

local OTHERS = { [12] = { 6, 4 }, [6] = { 12, 4 }, [4] = { 12, 6 } }

-- The direction of edge m's midpoint from the centre, in degrees.
local function mid_dir(a0, n, m) return a0 + (m + 0.5) * 360 / n end

-- The 4.6.12 tiles over the box grown by margin: breadth-first from a
-- dodecagon at the origin, flat edge up. A tile records the index m0 of
-- the edge it shares with the tile it was reached from and that tile's
-- kind: its neighbours alternate in kind round it, its parent's kind on
-- the edges of m0's parity, the third kind on the others.
local function tiling(x0, y0, x1, y1, s, margin)
  local list, queue = {}, {}
  -- One name per centre: the same bucket-and-distance match as
  -- K.nearset (kept local so tiling stands alone), because a "%.2f" key
  -- gave a centre on an axis two names ("-0.00" and "0.00" for the same
  -- tile reached by two paths a rounding error apart) and laid it
  -- twice; distinct centres stand at least a6+a4 apart, far past tol.
  local tol, buckets = s * 1e-6, {}
  local function seen(cx, cy, n)
    local bx0, bx1 = math.floor((cx - tol) / tol), math.floor((cx + tol) / tol)
    local by0, by1 = math.floor((cy - tol) / tol), math.floor((cy + tol) / tol)
    for ix = bx0, bx1 do
      for iy = by0, by1 do
        for _, t in ipairs(buckets[ix .. "," .. iy .. "#" .. n] or {}) do
          if (t.x - cx) ^ 2 + (t.y - cy) ^ 2 <= tol * tol then return true end
        end
      end
    end
    return false
  end
  local function add(cx, cy, n, a0, m0, ptype)
    if seen(cx, cy, n) then return nil end
    local t = { x = cx, y = cy, n = n, a0 = a0, m0 = m0, ptype = ptype }
    local bk = math.floor(cx / tol) .. "," .. math.floor(cy / tol) .. "#" .. n
    buckets[bk] = buckets[bk] or {}
    buckets[bk][#buckets[bk] + 1] = t
    list[#list + 1] = t
    queue[#queue + 1] = t
    return t
  end
  add(0, 0, 12, 75)
  local head = 1
  while head <= #queue do
    local t = queue[head]
    head = head + 1
    for m = 0, t.n - 1 do
      local nt
      if t.m0 then
        nt = (m - t.m0) % 2 == 0 and t.ptype or OTHERS[t.n][1] == t.ptype and OTHERS[t.n][2] or OTHERS[t.n][1]
      else
        nt = OTHERS[t.n][m % 2 + 1]
      end
      local angd = mid_dir(t.a0, t.n, m)
      local ang = angd * pi / 180
      local d = apothem(t.n, s) + apothem(nt, s)
      local cx, cy = t.x + d * cos(ang), t.y + d * sin(ang)
      if cx < x0 - margin or cx > x1 + margin or cy < y0 - margin or cy > y1 + margin then
        goto next_edge
      end
      local a0n = ((angd + 180) - 180 / nt) % (360 / nt)
      local m0n
      for mm = 0, nt - 1 do
        local diff = (mid_dir(a0n, nt, mm) - angd) % 360 - 180
        if math.abs(diff) < 1e-4 then m0n = mm; break end
      end
      add(cx, cy, nt, a0n, m0n, t.n)
      ::next_edge::
    end
  end
  return list
end

local K = require("flora.pat_kit")

local function paint(pt, c, ink)
  local fill = c.kind == 12 and ink.fill[1] or c.kind == 6 and ink.accent or ink.fill[2]
  K.fill(pt, c.path, fill, ink)
  K.band(pt, c.path, ink)
end

local function construct(pt, c, ink)
  pt:stroke(c.path, ink.line, K.cline(ink), 1)
end

return {
  name = "stars_4_6_12",
  title = "Twelve-, six- and four-pointed stars, by Hankin's method on the 4.6.12 tiling",
  tags = { "girih", "hankin", "star", "lattice" },
  roles = { "band", "core", "a", "b", "accent" },
  surface = true,
  scale = 15,
  width = 2.2, core = 0.45, bands = "strap", lines_bands = "line",
  cells = function(env)
    local s = env.size
    local th = 44 * pi / 180
    local out = {}
    for _, t in ipairs(tiling(env.x0, env.y0, env.x1, env.y1, s, 3 * s)) do
      local P = regular(t.x, t.y, t.n, s, t.a0)
      local S = star(P, th)
      out[#out + 1] = { x = t.x, y = t.y, kind = t.n, verts = S, tile = P, path = path(S),
        paint = paint, construct = construct }
    end
    return out
  end,
}
