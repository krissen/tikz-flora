-- An oval as a plant's frame (frames.lua): the plant grows along the curve
-- as it grows up a straight margin. A frame point (x, y) lies at arclength
-- s0 + y along the oval, x - xc along the inward normal; so the frame's
-- left margin wraps round the outside of the oval and its text block lies
-- inside it.
--
-- The oval is walked clockwise from its foot: arclength 0 is the bottom
-- centre, a quarter of the way round is the leftmost point. Positions and
-- normals are taken from the ellipse itself, so the map is smooth; only
-- the arclength-to-angle table is sampled.

local G = require("flora.geom")

local M = {}
local O = {}
O.__index = O
-- The band's scale at the sides, the top and the foot (M.ring).
O.kx, O.kt, O.kf = 1, 1, 1
local pi = math.pi
local N = 1440

-- For each of N equal parts of the rising table S, the last sample at or
-- before its start: where a search for a value starts looking.
local function starts(S)
  local from, lo = {}, 1
  for i = 0, N do
    while lo < N and S[lo + 1] <= S[N + 1] * i / N do lo = lo + 1 end
    from[i] = lo
  end
  return from
end

-- The angle among `th` where table S, 0 at its first sample, reaches s, any
-- real s; `from` is starts(S).
local function angle_at(th, S, from, s)
  local len = S[N + 1]
  s = s % len
  local lo = from[math.floor(s / len * N)]
  -- Rounding can land one length too far along.
  while S[lo] > s do lo = lo - 1 end
  while lo < N and S[lo + 1] <= s do lo = lo + 1 end
  local hi = lo + 1
  local u = (s - S[lo]) / (S[hi] - S[lo])
  return th[lo] + (th[hi] - th[lo]) * u
end

-- The oval centred at (cx, cy) with half-width a and half-height b.
function M.new(cx, cy, a, b)
  local o = setmetatable({ cx = cx, cy = cy, a = a, b = b, th = {}, s = { 0 } }, O)
  local px, py
  for i = 0, N do
    local th = -pi / 2 - 2 * pi * i / N
    local x, y = cx + a * math.cos(th), cy + b * math.sin(th)
    o.th[i + 1] = th
    if i > 0 then o.s[i + 1] = o.s[i] + math.sqrt((x - px) ^ 2 + (y - py) ^ 2) end
    px, py = x, y
  end
  o.len = o.s[N + 1]
  -- Its length in a frame laid along it.
  o.ylen = o.len
  o.from = starts(o.s)
  return o
end

-- The angle at arclength s, any real s.
function O:theta(s)
  return angle_at(self.th, self.s, self.from, s)
end

-- The arclength at angle th, in [0, len]: both ends are the foot.
function O:arclength(th)
  -- % 1 rounds up to 1 an ulp past the foot; % N brings that back to 0.
  local k = (-pi / 2 - th) / (2 * pi) % 1 * N % N
  local i = math.floor(k)
  return self.s[i + 1] + (self.s[i + 2] - self.s[i + 1]) * (k - i)
end

-- The point and inward unit normal at angle th.
function O:point(th)
  local x, y = self.cx + self.a * math.cos(th), self.cy + self.b * math.sin(th)
  -- Walking clockwise the heading is (a sin, -b cos); inward is its right.
  local tx, ty = self.a * math.sin(th), -self.b * math.cos(th)
  local l = math.sqrt(tx * tx + ty * ty)
  return x, y, ty / l, -tx / l
end

-- The angle of the oval point nearest (px, py).
function O:nearest(px, py)
  local best, bd = 0, math.huge
  for i = 0, 359 do
    local th = -pi / 2 - 2 * pi * i / 360
    local x, y = self.cx + self.a * math.cos(th), self.cy + self.b * math.sin(th)
    local d = (x - px) ^ 2 + (y - py) ^ 2
    if d < bd then best, bd = th, d end
  end
  -- Newton steps on (P - p) . P' = 0.
  local a, b = self.a, self.b
  for _ = 1, 6 do
    local c, s = math.cos(best), math.sin(best)
    local ex, ey = self.cx + a * c - px, self.cy + b * s - py
    local f = ex * (-a * s) + ey * (b * c)
    local df = (a * s) ^ 2 + (b * c) ^ 2 + ex * (-a * c) + ey * (-b * s)
    if math.abs(df) < 1e-9 then break end
    best = best - f / df
  end
  return best
end

-- The maps between a frame laid along the oval and the page: the frame's
-- y = 0 lies at arclength s0, its x = xc on the curve. `mirror` reflects
-- the result about the oval's vertical axis, for the right-hand plant.
-- The inverse returns frame y in (-len/4, 3 len/4], so a point past the
-- frame's foot comes back below it rather than beyond its top.
function O:maps(s0, xc, mirror)
  local cx = self.cx
  local function fn(x, y)
    local px, py, nx, ny = self:point(self:theta(s0 + y))
    local d = x - xc
    px, py = px + nx * d, py + ny * d
    if mirror then px = 2 * cx - px end
    return px, py
  end
  local function inv(px, py)
    if mirror then px = 2 * cx - px end
    local th = self:nearest(px, py)
    local x, y, nx, ny = self:point(th)
    local s = self:arclength(th)
    if s > self.len * 0.75 then s = s - self.len end
    return xc + (px - x) * nx + (py - y) * ny, s - s0
  end
  return fn, inv
end

-- A ring: the oval squared, |x/a|^n + |y/b|^n = 1 (n = 2 is the oval), whose
-- band is drawn at scale kx at the sides, kt at the top and kf at the foot.
-- A frame's length along it is scaled as its width is, so what grows there
-- keeps its shape. `shape` holds cx, cy, a, b, n, kx, kt and kf.
local R = setmetatable({}, { __index = O })
R.__index = R

-- The curve alone, for R:point.
function M.shaped(shape) return setmetatable(shape, R) end

-- The curve with the tables that let a frame be laid along it.
function M.ring(shape)
  local o = M.shaped(shape)
  o.th, o.s, o.y, o.px, o.py = {}, {}, {}, {}, {}
  local px, py
  for i = 0, N do
    local th = -pi / 2 - 2 * pi * i / N
    local x, y = o:point(th)
    local d = i > 0 and math.sqrt((x - px) ^ 2 + (y - py) ^ 2) or 0
    local _, _, _, _, k = o:point(th + pi / N)
    o.th[i + 1], o.px[i + 1], o.py[i + 1] = th, x, y
    o.s[i + 1], o.y[i + 1] = (o.s[i] or 0) + d, (o.y[i] or 0) + d / k
    px, py = x, y
  end
  o.len, o.ylen = o.s[N + 1], o.y[N + 1]
  o.from, o.yfrom = starts(o.s), starts(o.y)
  return o
end

-- The point and inward unit normal at angle th, and the band's scale there.
function R:point(th)
  local c, s = math.cos(th), math.sin(th)
  local a, b, n = self.a, self.b, self.n
  local u, v = math.abs(c) / a, math.abs(s) / b
  local un, vn = u ^ (n - 1), v ^ (n - 1)
  local r = (un * u + vn * v) ^ (-1 / n)
  local gx, gy = un / a, vn / b
  local l = math.sqrt(gx * gx + gy * gy)
  gx, gy = gx / l, gy / l
  local k = self.kx + ((s > 0 and self.kt or self.kf) - self.kx) * G.smoothstep(0.1, 0.7, gy * gy)
  return self.cx + r * c, self.cy + r * s, c > 0 and -gx or gx, s > 0 and -gy or gy, k
end

-- The sample, 1 to N + 1 and between, of the ring's point nearest (px, py).
function R:nearest(px, py)
  local X, Y = self.px, self.py
  local best, bd = 1, math.huge
  for i = 1, N, 4 do
    local d = (X[i] - px) ^ 2 + (Y[i] - py) ^ 2
    if d < bd then best, bd = i, d end
  end
  local lo, hi = best - 4, best + 4
  for _ = 1, 24 do
    local p, q = lo + (hi - lo) / 3, hi - (hi - lo) / 3
    local x0, y0 = self:point(-pi / 2 - 2 * pi * (p - 1) / N)
    local x1, y1 = self:point(-pi / 2 - 2 * pi * (q - 1) / N)
    if (x0 - px) ^ 2 + (y0 - py) ^ 2 < (x1 - px) ^ 2 + (y1 - py) ^ 2 then hi = q else lo = p end
  end
  return (lo + hi) / 2
end

-- As O:maps, y0 the frame length along the ring where the frame's y is 0.
function R:maps(y0, xc, mirror)
  local cx, th, Y, from = self.cx, self.th, self.y, self.yfrom
  local function fn(x, y)
    local px, py, nx, ny, k = self:point(angle_at(th, Y, from, y0 + y))
    local d = (x - xc) * k
    px, py = px + nx * d, py + ny * d
    if mirror then px = 2 * cx - px end
    return px, py
  end
  local function inv(px, py)
    if mirror then px = 2 * cx - px end
    local i = self:nearest(px, py)
    local x, y, nx, ny, k = self:point(-pi / 2 - 2 * pi * (i - 1) / N)
    i = (i - 1) % N
    local j = math.floor(i)
    local v = Y[j + 1] + (Y[j + 2] - Y[j + 1]) * (i - j)
    if v > self.ylen * 0.75 then v = v - self.ylen end
    return xc + ((px - x) * nx + (py - y) * ny) / k, v - y0
  end
  return fn, inv
end

return M
