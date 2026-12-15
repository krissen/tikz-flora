-- A pattern page's hero (pattern.lua): one large radial motif centred on
-- a top corner of the page, which the field of cells gives way to, as
-- flora gives way to its hero bloom (compose.lua). And the guilloche band
-- that edge=guilloche draws round the text in place of the ruled frame.
--
-- A motif is a list of rings, from the centre outward: { r = its outer
-- radius, paint = fn(pt), construct = fn(pt) }. Every point a motif
-- paints, strokes included, lies within the radius it was made for, so
-- the disc it is placed in is all the field and the text need to keep
-- clear of. Rings grow in turn from the centre, each its construction
-- lines first and then its colour.

local K = require("flora.pat_kit")
local Paint = require("flora.paint")
local sin, cos, pi, sqrt = math.sin, math.cos, math.pi, math.sqrt

local M = {}

-- The hero's radius at most, as a part of the page's smaller side, and
-- at least, in pt: a corner with less room than that gets none.
local MAX_FRAC, MIN_R = 0.5, 24

local function circle(x, y, r) return { { "o", x, y, r } } end

-- A petal from radius r0 to r1 along angle a about (cx, cy), dl radians
-- wide either side at its middle; it stays inside radius r1.
local function petal(cx, cy, r0, r1, a, dl)
  local rm = (r0 + r1) / 2
  local function at(r, b) return cx + r * cos(b), cy + r * sin(b) end
  local x0, y0 = at(r0, a)
  local x1, y1 = at(r1, a)
  local p1x, p1y = at(rm, a + dl)
  local q1x, q1y = at(rm * 1.08, a + dl)
  local p2x, p2y = at(rm, a - dl)
  local q2x, q2y = at(rm * 1.08, a - dl)
  return { { "m", x0, y0 }, { "c", p1x, p1y, q1x, q1y, x1, y1 }, { "c", q2x, q2y, p2x, p2y, x0, y0 }, { "z" } }
end

-- Rings of petals, each ring twice the petals of the one inside it from
-- the second on, a ring of dots, and a gold centre.
local function rosette(x, y, R, ink)
  local u = R / 80
  local specs = {
    { 0.07, 0.30, 8, 0, ink.fill[1] },
    { 0.26, 0.52, 16, 0.5, ink.fill[2] },
    { 0.47, 0.74, 16, 0, ink.accent },
    { 0.70, 0.90, 32, 0.5, ink.fill[1] },
  }
  local rings = {}
  for i, s in ipairs(specs) do
    local r0, r1, n, off, fill = s[1] * R, s[2] * R, s[3], s[4], s[5]
    local petals, spokes = {}, {}
    for k = 0, n - 1 do
      local a = 2 * pi * (k + off) / n
      petals[#petals + 1] = petal(x, y, r0, r1, a, 0.8 * pi / n)
      spokes[#spokes + 1] = K.seg({ x + r0 * cos(a), y + r0 * sin(a) }, { x + r1 * cos(a), y + r1 * sin(a) })
    end
    local rim = r1 + 0.02 * R
    rings[#rings + 1] = { r = rim + u,
      construct = function(pt)
        pt:stroke(spokes, ink.line, 0.4, 1, { many = true })
        pt:stroke(circle(x, y, rim), ink.line, 0.4, 1)
      end,
      paint = function(pt)
        K.fill(pt, petals, fill, ink, { many = true, outline = true })
        pt:stroke(petals, ink.band, 0.5 * u, 1, { many = true })
        pt:stroke(circle(x, y, rim), ink.band, 0.7 * u, 1)
        if i == 1 then
          K.fill(pt, circle(x, y, 0.07 * R), ink.accent, ink, { outline = true })
          pt:stroke(circle(x, y, 0.07 * R), ink.band, 0.6 * u, 1)
        end
      end }
  end
  local dots = {}
  for k = 0, 47 do
    local a = 2 * pi * k / 48
    dots[#dots + 1] = circle(x + 0.96 * R * cos(a), y + 0.96 * R * sin(a), 0.012 * R)
  end
  rings[#rings + 1] = { r = 0.972 * R,
    construct = function(pt) pt:stroke(circle(x, y, 0.96 * R), ink.line, 0.4, 1) end,
    paint = function(pt) K.fill(pt, dots, ink.accent, ink, { many = true, outline = true }) end }
  return rings
end

-- Seeds set as a sunflower sets them: the k-th at radius c sqrt(k) and
-- k golden angles round, larger outward, in bands of colour from the gold
-- centre to the blooms' ink.
-- Prototype options (pattern_opts, for the pattern audit's sheets; no
-- option is a setting yet): phyllotaxis_n (the seed count, today's 420 by
-- default), phyllotaxis_curve (the mock t-07's size curve instead of
-- today's: a seed's radius as a share of R, 0.010 + 0.024 t^0.65 for the
-- k-th of N, t = k/N -- measured on the mock, very small at the centre,
-- large at the rim, almost touching), phyllotaxis_today_colour (with the
-- curve, today's colour direction, accent to fill, instead of the
-- mock's gold centre to red rim), and phyllotaxis_outline = false (no
-- contour line round the seeds).
local function phyllotaxis(x, y, R, ink, opts)
  opts = opts or {}
  local N, BANDS = math.floor(opts.phyllotaxis_n or 420), 6
  local curve = opts.phyllotaxis_curve
  -- The outermost seed, its outline and its construction line within R.
  local c = (R - 0.5) / (sqrt(N) + 0.6)
  local ga = pi * (3 - sqrt(5))
  local bands = {}
  for b = 1, BANDS do bands[b] = {} end
  for k = 1, N do
    local t = k / N
    local b = math.min(BANDS, math.floor(sqrt(t) * BANDS) + 1)
    local r, a = c * sqrt(k), k * ga
    local rad = curve and R * (0.010 + 0.024 * t ^ 0.65) or c * (0.25 + 0.3 * t)
    table.insert(bands[b], circle(x + r * cos(a), y + r * sin(a), rad))
  end
  local outline = opts.phyllotaxis_outline ~= false
  local goldred = curve and not opts.phyllotaxis_today_colour
  local rings = {}
  for b = 1, BANDS do
    local t = (b - 1) / (BANDS - 1)
    local fill = goldred and Paint.mix(ink.fill[1], ink.accent, t)
      or Paint.mix(ink.accent, ink.fill[1], t)
    local rim = c * sqrt(N * (b / BANDS) ^ 2)
    rings[b] = { r = math.min(R, rim + 0.6 * c + 0.3),
      construct = function(pt) pt:stroke(bands[b], ink.line, 0.4, 1, { many = true }) end,
      paint = function(pt)
        K.fill(pt, bands[b], fill, ink, { many = true, outline = outline })
        if outline then pt:stroke(bands[b], ink.band, 0.06 * c, 1, { many = true }) end
      end }
  end
  return rings
end

-- A rose window: a ring of glass roundels, each with four foils of
-- tracery, round a smaller rose of six, on a dark ground with spokes
-- between the roundels, inside a heavy rim.
local function rose(x, y, R, ink)
  local u = R / 80
  local Rr = R - 2 * u
  local n, m = 12, 6
  local s = sin(pi / n)
  local r = Rr * s / (1 + s)
  local ri = (Rr - 2 * r) * 0.62
  local sm = sin(pi / m)
  local rr = ri * sm / (1 + sm)
  -- The window is a dark disc (the role `dark`, pattern.lua) with the
  -- paper's light tracery, painted as it is on any backdrop, so its ground
  -- stays darker than its tracery on a dark page too.
  -- Under the lines finish there is no disc, and the tracery is line work.
  local light = ink.lines and ink.band or ink.paper or ink.core
  local dark = ink.dark or ink.band
  local rings = {}
  -- The inner rose.
  local foils = {}
  for k = 0, m - 1 do
    local a = pi / 2 + 2 * pi * k / m
    foils[#foils + 1] = { x + (ri - rr) * cos(a), y + (ri - rr) * sin(a) }
  end
  rings[1] = { r = ri + math.max(0.6 * u, 0.2),
    construct = function(pt)
      pt:stroke(circle(x, y, ri), ink.line, 0.4, 1)
      for _, f in ipairs(foils) do pt:stroke(circle(f[1], f[2], rr), ink.line, 0.4, 1) end
    end,
    paint = function(pt)
      K.fill(pt, circle(x, y, ri), dark, ink)
      local glass = {}
      for _, f in ipairs(foils) do glass[#glass + 1] = circle(f[1], f[2], rr * 0.9) end
      K.fill(pt, glass, ink.fill[2], ink, { many = true })
      pt:stroke(glass, light, 0.8 * u, 1, { many = true })
      K.fill(pt, circle(x, y, 0.28 * ri), ink.accent, ink)
      pt:stroke(circle(x, y, 0.28 * ri), light, 0.8 * u, 1)
      pt:stroke(circle(x, y, ri), light, 1.2 * u, 1)
    end }
  -- The dark ground between the roses, and its spokes.
  local spokes, centres = {}, {}
  for k = 0, n - 1 do
    local a = pi / 2 + 2 * pi * k / n
    centres[#centres + 1] = { x + (Rr - r) * cos(a), y + (Rr - r) * sin(a), a }
    local b = a + pi / n
    spokes[#spokes + 1] = K.seg({ x + ri * cos(b), y + ri * sin(b) }, { x + (Rr - r) * cos(b), y + (Rr - r) * sin(b) })
  end
  local ground = { { "o", x, y, Rr }, { "o", x, y, ri } }
  rings[2] = { r = Rr,
    construct = function(pt) pt:stroke(spokes, ink.line, 0.4, 1, { many = true }) end,
    paint = function(pt)
      K.fill(pt, ground, dark, ink, { evenodd = true })
      pt:stroke(spokes, light, 0.9 * u, 1, { many = true })
    end }
  -- The roundels with their foils.
  rings[3] = { r = Rr,
    construct = function(pt)
      for _, q in ipairs(centres) do pt:stroke(circle(q[1], q[2], r * 0.92), ink.line, 0.4, 1) end
    end,
    paint = function(pt)
      for i, q in ipairs(centres) do
        local cx, cy, a = q[1], q[2], q[3]
        K.fill(pt, circle(cx, cy, r * 0.92), i % 2 == 1 and ink.fill[1] or ink.fill[2], ink)
        local r2, tracery = r * 0.42, {}
        for j = 0, 3 do
          local b = a + pi / 4 + j * pi / 2
          tracery[#tracery + 1] = circle(cx + r2 * 0.95 * cos(b), cy + r2 * 0.95 * sin(b), r2)
        end
        pt:stroke(tracery, light, 0.7 * u, 1, { many = true })
        pt:stroke(circle(cx, cy, r * 0.92), light, 1.1 * u, 1)
      end
    end }
  -- The rim.
  rings[4] = { r = R,
    construct = function(pt) pt:stroke(circle(x, y, R - u), ink.line, 0.4, 1) end,
    paint = function(pt)
      pt:stroke(circle(x, y, R - u), dark, 2 * u, 1)
      pt:stroke(circle(x, y, R - u), ink.accent, 0.6 * u, 1)
    end }
  for _, ring in ipairs(ink.lines and {} or rings) do
    for _, k in ipairs({ "paint", "construct" }) do
      local f = ring[k]
      ring[k] = function(pt)
        pt.metal = pt.metal + 1
        local ok, err = pcall(f, pt)
        pt.metal = pt.metal - 1
        if not ok then error(err, 0) end
      end
    end
  end
  return rings
end

-- A hypotrochoid about (x, y): the point at radius d on a circle rolling
-- round inside another, `lobes` + 1 lobes between radius rho - d and
-- rho + d, turned by `phase`. As a closed smooth curve.
local function trochoid(x, y, rho, d, lobes, phase)
  local pts, n = {}, (lobes + 1) * 6
  for i = 0, n - 1 do
    local t = 2 * pi * i / n
    pts[#pts + 1] = { x + rho * cos(t) + d * cos(lobes * t + phase), y + rho * sin(t) - d * sin(lobes * t + phase) }
  end
  return K.smooth(pts)
end

-- Guilloche rings: three families of hypotrochoids, each of ten fine
-- curves turned a little apart, as an engraver's rose engine cuts them,
-- in alternate inks inside a ruled rim.
local function guilloche(x, y, R, ink)
  local u = R / 80
  local rings = {}
  local fams = { { 0.27, 0.15, 0.16 }, { 0.6, 0.13, 0.11 }, { 0.84, 0.07, 0.07 } }
  for i, f in ipairs(fams) do
    local rho, d = f[1] * R, f[2] * R
    local lobes = math.max(5, math.floor(2 * pi * rho / (f[3] * R) + 0.5))
    local curves = {}
    for j = 0, 9 do curves[#curves + 1] = trochoid(x, y, rho, d, lobes, pi * j / 10) end
    rings[i] = { r = rho + d + u,
      construct = function(pt)
        pt:stroke(circle(x, y, rho - d), ink.line, 0.4, 1)
        pt:stroke(circle(x, y, rho + d), ink.line, 0.4, 1)
      end,
      paint = function(pt)
        for j, cv in ipairs(curves) do
          pt:stroke(cv, j % 2 == 1 and ink.band or ink.fill[1], 0.22 * u, 1)
        end
        if i == 1 then
          K.fill(pt, circle(x, y, 0.06 * R), ink.accent, ink, { outline = true })
          pt:stroke(circle(x, y, 0.06 * R), ink.band, 0.5 * u, 1)
        end
      end }
  end
  rings[#rings + 1] = { r = R,
    construct = function(pt) pt:stroke(circle(x, y, 0.96 * R), ink.line, 0.4, 1) end,
    paint = function(pt)
      pt:stroke(circle(x, y, 0.96 * R), ink.band, 0.9 * u, 1)
      pt:stroke(circle(x, y, 0.96 * R - 2 * u), ink.accent, 0.5 * u, 1)
    end }
  return rings
end

-- Turned circles (ORDER #12, after the study's sketch t-09): forty equal
-- circles whose centres stand on a circle, turned evenly about the
-- centre, so that together they fill a ring from a third of the radius
-- to the whole; each circle a narrow band of fine lines. Not the
-- guilloche, whose rings are three families of hypotrochoids.
local function turned_circles(x, y, R, ink)
  local N, u = 40, R / 80
  local w = 2.4 * u -- the band's width
  local rc = 0.34 * (R - w) -- each circle's radius, and its centre's
  local dc = (R - w) - rc
  local function at(k) local a = 2 * pi * k / N return x + dc * cos(a), y + dc * sin(a) end
  return { { r = R,
    construct = function(pt)
      pt:stroke(circle(x, y, dc), ink.line, 0.4, 1)
      for k = 0, N - 1 do local cx, cy = at(k) pt:stroke(circle(cx, cy, rc), ink.line, 0.3, 1) end
    end,
    paint = function(pt)
      for k = 0, N - 1 do
        local cx, cy = at(k)
        pt:stroke(circle(cx, cy, rc), ink.fill[1], w, 1)
        for _, o in ipairs({ -0.5, -1 / 6, 1 / 6, 0.5 }) do
          pt:stroke(circle(cx, cy, rc + o * (w - 0.3 * u)), ink.band, 0.3 * u, 1)
        end
      end
    end } }
end

-- A disc of overlapping circles (ORDER #12, after the study's sketch
-- t-01): the circles of the overlapping-circles lattice, each through its
-- six neighbours' centres, cut to a disc of three of their radii, inside a rim of two rings; the seven middle circles in
-- the accent. A finite figure: the pattern overlapping_circles is the
-- lattice without end.
-- The part of the circle about (cx, cy), radius r, d from (x, y), that
-- lies inside the disc of radius D about (x, y): an arc in steps of a
-- tenth of a turn's quarter at most, so that no Bezier control point
-- strays more than a few hundredths of r outside the disc.
local function inside_arc(x, y, cx, cy, r, d, D)
  local toward = math.atan(y - cy, x - cx)
  local a0, a1
  if d + r <= D then a0, a1 = 0, 2 * pi
  else
    local half = math.acos(math.max(-1, math.min(1, (d * d + r * r - D * D) / (2 * d * r))))
    a0, a1 = toward - half, toward + half
  end
  local n = math.max(1, math.ceil((a1 - a0) / (pi / 18)))
  local step = (a1 - a0) / n
  local k = 4 / 3 * math.tan(step / 4) * r
  local path = { { "m", cx + r * cos(a0), cy + r * sin(a0) } }
  for i = 0, n - 1 do
    local s, e = a0 + step * i, a0 + step * (i + 1)
    path[#path + 1] = { "c", cx + r * cos(s) - k * sin(s), cy + r * sin(s) + k * cos(s),
      cx + r * cos(e) + k * sin(e), cy + r * sin(e) - k * cos(e), cx + r * cos(e), cy + r * sin(e) }
  end
  return path
end

local function circle_disc(x, y, R, ink)
  local function inside(cx, cy, r, d, D) return inside_arc(x, y, cx, cy, r, d, D) end
  local u = R / 80
  local r = (R - 1.2 * u) / 3.1
  local disc = circle(x, y, 3 * r)
  local seed, rest = {}, {}
  local h = sqrt(3) / 2
  for j = -4, 4 do
    for i = -5, 5 do
      local cx, cy = x + r * (i + j / 2), y + r * h * j
      local d = sqrt((cx - x) ^ 2 + (cy - y) ^ 2)
      if d < r + 1e-6 then
        seed[#seed + 1] = circle(cx, cy, r)
      elseif d < 4 * r - 1e-6 then
        rest[#rest + 1] = inside(cx, cy, r, d, 3 * r)
      end
    end
  end
  local lw = 0.6 * u
  return {
    { r = 2 * r + lw + 0.2,
      construct = function(pt) pt:stroke(seed, ink.line, 0.4, 1, { many = true }) end,
      paint = function(pt) pt:stroke(seed, ink.accent, lw, 1, { many = true }) end },
    { r = R,
      construct = function(pt) pt:stroke(rest, ink.line, 0.4, 1, { many = true }) end,
      paint = function(pt)
        pt:stroke(rest, ink.band, lw, 1, { many = true })
        pt:stroke(seed, ink.accent, lw, 1, { many = true })
      end },
    { r = R,
      construct = function(pt) pt:stroke(disc, ink.line, 0.4, 1) end,
      paint = function(pt)
        pt:stroke(disc, ink.fill[1], 1.6 * u, 1)
        pt:stroke(circle(x, y, R - 0.5 * u), ink.fill[1], 0.6 * u, 1)
      end },
  }
end

-- The cosmatesque roundel (mock t-12; pat_cosmatesque.lua's cell is the
-- same figure): a hexagon of Sierpinski triangles in a ring of pointed
-- triangles on a dark ground. The hexagon is six sectors; each sector is
-- subdivided like a Sierpinski gasket to `depth`, its smallest upward
-- triangles coloured in turn. The holes keep the hexagon's dark ground
-- at every level but the smallest, whose inverted triangles are the
-- paper, as in the mock. The ring is one dark annulus with 96 pointed
-- triangles on it -- base on the outer rim, point to the centre,
-- alternating rust and slate -- inside a thin inner circle; there is
-- no outer circle beyond the rim.
--
-- The grounds (hexagon and ring) are the dark role, painted as-is on
-- any backdrop (the rose window's way, below), so the figure does not
-- turn inside out on a dark page; pattern_opts.cosmatesque_today_dark
-- keeps the band role there instead, for comparison. Depth is
-- pattern_opts.cosmatesque_depth, or by size where unset: the smallest
-- triangle's side kept at least about 2.8 pt (1 mm), between 1 and 4
-- levels, so a hero disc carries four and a roundel in a 12 mm band two.
local function cosmatesque(x, y, R, ink, opts)
  opts = opts or {}
  local u = R / 80
  local Rh = 0.74 * R
  local depth = opts.cosmatesque_depth
  if depth then
    depth = math.max(1, math.floor(depth))
  else
    depth = math.max(1, math.min(4, math.floor(math.log(math.max(Rh / 2.8, 1)) / math.log(2))))
  end
  local ground = opts.cosmatesque_today_dark and ink.band or (ink.dark or ink.band)
  local hex = {}
  for k = 0, 5 do
    local a = pi / 2 + k * pi / 3
    hex[#hex + 1] = { x + Rh * cos(a), y + Rh * sin(a) }
  end
  local palette = { ink.accent, ink.fill[1], ink.fill[2] }
  local leaves, holes = { {}, {}, {} }, {}
  local function mid(a, b) return { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 } end
  local function sub(a, b, c, d, code)
    local ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
    if d == 1 then
      local ci = code % 3 + 1
      leaves[ci][#leaves[ci] + 1] = K.path({ a, ab, ca })
      leaves[ci][#leaves[ci] + 1] = K.path({ b, bc, ab })
      leaves[ci][#leaves[ci] + 1] = K.path({ c, ca, bc })
      holes[#holes + 1] = K.path({ ab, bc, ca })
      return
    end
    sub(a, ab, ca, d - 1, code * 3)
    sub(b, bc, ab, d - 1, code * 3 + 1)
    sub(c, ca, bc, d - 1, code * 3 + 2)
  end
  for k = 1, 6 do
    sub({ x, y }, hex[k], hex[k % 6 + 1], depth, 0)
  end
  -- The ring: one dark annulus (0.86R to 0.97R) with a pointed triangle
  -- on it every 3.75 degrees, base on the outer rim, point at the
  -- annulus's inner edge, rust and slate alternating.
  local r1, r2, NT = 0.86 * R, 0.97 * R, 96
  local tris = { {}, {} }
  for k = 0, NT - 1 do
    local a = 2 * pi * k / NT
    local half = 0.34 * 2 * pi / NT
    local apex = { x + r1 * cos(a), y + r1 * sin(a) }
    local b0 = { x + r2 * cos(a - half), y + r2 * sin(a - half) }
    local b1 = { x + r2 * cos(a + half), y + r2 * sin(a + half) }
    tris[k % 2 + 1][#tris[k % 2 + 1] + 1] = K.path({ b0, b1, apex })
  end
  local annulus = { { "o", x, y, r2 }, { "o", x, y, r1 } }
  local spokes = {}
  for k = 1, 6 do spokes[#spokes + 1] = K.seg({ x, y }, hex[k]) end
  local rings = {
    { r = Rh + 0.6 * u,
      construct = function(pt)
        pt:stroke(K.path(hex), ink.line, 0.4, 1)
        pt:stroke(spokes, ink.line, 0.4, 1, { many = true })
      end,
      paint = function(pt)
        K.fill(pt, K.path(hex), ground, ink)
        if #holes > 0 then K.fill(pt, holes, ink.paper, ink, { many = true }) end
        for ci = 1, 3 do
          if #leaves[ci] > 0 then K.fill(pt, leaves[ci], palette[ci], ink, { many = true, outline = true }) end
        end
        pt:stroke(K.path(hex), ground, 1.2 * u, 1)
      end },
    { r = R,
      construct = function(pt)
        pt:stroke(circle(x, y, r1), ink.line, 0.4, 1)
        pt:stroke(circle(x, y, r2), ink.line, 0.4, 1)
      end,
      paint = function(pt)
        K.fill(pt, annulus, ground, ink, { evenodd = true })
        K.fill(pt, tris[1], ink.accent, ink, { many = true })
        K.fill(pt, tris[2], ink.fill[2], ink, { many = true })
        pt:stroke(circle(x, y, r2), ground, 1.8 * u, 1)
        pt:stroke(circle(x, y, r1), ground, 0.7 * u, 1)
      end },
  }
  if not ink.lines and not opts.cosmatesque_today_dark then
    for _, ring in ipairs(rings) do
      for _, k in ipairs({ "paint", "construct" }) do
        local f = ring[k]
        ring[k] = function(pt)
          pt.metal = pt.metal + 1
          local ok, err = pcall(f, pt)
          pt.metal = pt.metal - 1
          if not ok then error(err, 0) end
        end
      end
    end
  end
  return rings
end

M.motifs = { rosette = rosette, phyllotaxis = phyllotaxis, rose = rose, guilloche = guilloche,
  turned_circles = turned_circles, circle_disc = circle_disc, cosmatesque = cosmatesque }

-- The roles (pattern.lua's M.roles) each motif paints with.
M.roles = {
  rosette = { "band", "line", "a", "b", "accent" },
  phyllotaxis = { "band", "line", "a", "accent" },
  rose = { "dark", "paper", "line", "a", "b", "accent" },
  guilloche = { "band", "line", "a", "accent" },
  turned_circles = { "band", "line", "a" },
  circle_disc = { "band", "line", "a", "accent" },
  cosmatesque = { "dark", "paper", "band", "line", "a", "b", "accent" },
}

-- The names hero= accepts, sorted, then none.
function M.names()
  local out = {}
  for k in pairs(M.motifs) do out[#out + 1] = k end
  table.sort(out)
  out[#out + 1] = "none"
  return out
end

-- Where the hero goes, as a disc {x, y, r, name}, or nil. It sits on the
-- top corner of the field's side (`side`, as pattern.lua's sides gives
-- it: the top right for right, the top left for left), or the top right
-- where the field takes both sides or the whole page; `top` is the page's
-- painted top. With `margin` (outer=margin) it lies wholly on the page,
-- `margin` in from its edges; else it is centred on the corner and runs
-- off it. Its radius is half the page's smaller side, or less where it
-- would come nearer than `gap` to any of the rectangles `keep`.
function M.place(name, spec, side, top, keep, gap, margin)
  if not M.motifs[name] then return nil end
  local left = side and side.left and not side.right
  local function centre(R)
    if not margin then return left and 0 or spec.width, top end
    return left and margin + R or spec.width - margin - R, top - margin - R
  end
  local function fits(R)
    local x, y = centre(R)
    for _, r in ipairs(keep) do
      local dx = math.max(r[1] - x, 0, x - r[3])
      local dy = math.max(r[2] - y, 0, y - r[4])
      if sqrt(dx * dx + dy * dy) - R < gap then return false end
    end
    return true
  end
  local R = MAX_FRAC * math.min(spec.width, spec.height)
  if margin then R = math.min(R, (math.min(spec.width, top) - 2 * margin) / 2) end
  if not margin then
    -- On the corner the centre stays put: the radius is the nearest
    -- rectangle's distance less the gap.
    local x, y = centre(R)
    for _, r in ipairs(keep) do
      local dx = math.max(r[1] - x, 0, x - r[3])
      local dy = math.max(r[2] - y, 0, y - r[4])
      R = math.min(R, sqrt(dx * dx + dy * dy) - gap)
    end
  elseif not fits(R) then
    -- Inside the margin the centre moves in as the disc grows, and its
    -- clearance falls, so the largest radius that fits is found by halving.
    local lo, hi = 0, R
    for _ = 1, 40 do
      local mid = (lo + hi) / 2
      if fits(mid) then lo = mid else hi = mid end
    end
    R = lo
  end
  if R < MIN_R then return nil end
  local x, y = centre(R)
  return { x, y, R, name = name }
end

-- The hero's rings for disc `d`, painted in `ink` (pattern.lua's inks);
-- `opts` (pattern.lua's pattern_opts) reaches only the motifs that read it.
function M.rings(d, ink, opts)
  return M.motifs[d.name](d[1], d[2], d[3], ink, opts)
end

-- When ring i of n is born, as the field's cells are (pattern.lua): from
-- the centre outward, early, as the hero is at the page's outer edge.
function M.birth(i, n)
  return 0.02 + 0.5 * (i - 1) / n
end

-- The guilloche band round text block t: two strands winding about the
-- line `o` out from the text, `a` to either side of it, crossing over and
-- under in turn, with a dot in each eye between them and a fine rule
-- inside and out. All of it lies between o - a - 1.5 - w/2 and
-- o + a + 1.5 + w/2 from the text, w the strands' width.
--
-- Each strand is one closed path, so no stroke ends, and no round cap
-- shows, anywhere along the band. The strand painted second lies on top
-- at every crossing; where the first should, its piece across that
-- crossing is painted again through a disc of radius `clip` round it, the
-- piece's ends lying outside the disc. Returns the strands (by side, 1
-- and -1), the crossings {x, y, over = side, piece, clip}, the dots and
-- the rules, as polylines.
function M.band(t, o, a, w)
  local x0, y0, x1, y1 = t.x0, t.y0, t.x1, t.y1
  local sw, sh, q = x1 - x0, y1 - y0, pi * o / 2
  -- The line o out from the text: four sides and four quarter turns,
  -- from the bottom left; at(s) is the point of the text the line's
  -- point s along is o out from, and the outward normal there.
  local legs = {
    { sw, function(u) return x0 + u, y0, 0, -1 end },
    { q, function(u) local b = -pi / 2 + u / o; return x1, y0, cos(b), sin(b) end },
    { sh, function(u) return x1, y0 + u, 1, 0 end },
    { q, function(u) local b = u / o; return x1, y1, cos(b), sin(b) end },
    { sw, function(u) return x1 - u, y1, 0, 1 end },
    { q, function(u) local b = pi / 2 + u / o; return x0, y1, cos(b), sin(b) end },
    { sh, function(u) return x0, y1 - u, -1, 0 end },
    { q, function(u) local b = pi + u / o; return x0, y0, cos(b), sin(b) end },
  }
  local L = 2 * (sw + sh) + 4 * q
  local function at(s)
    s = s % L
    for _, g in ipairs(legs) do
      if s <= g[1] then return g[2](s) end
      s = s - g[1]
    end
    return legs[#legs][2](legs[#legs][1])
  end
  local function point(s, off)
    local px, py, nx, ny = at(s)
    return { px + nx * (o + off), py + ny * (o + off) }
  end
  -- An even number of crossings, about three strand widths apart.
  local nz = 2 * math.max(2, math.floor(L / (6 * a) + 0.5))
  local Z = L / nz
  -- A strand's points from s0 to s1, n of them; a closed strand starts
  -- at an eye, where the two strands lie apart.
  local function strand(sign, s0, s1, n, closed)
    local pts = {}
    for i = 0, closed and n - 1 or n do
      local s = s0 + (s1 - s0) * i / n
      local p = point(s, sign * a * sin(pi * s / Z))
      pts[#pts + 1] = (i == 0) and { "m", p[1], p[2] } or { "l", p[1], p[2] }
    end
    if closed then pts[#pts + 1] = { "z" } end
    return pts
  end
  local strands = { [1] = strand(1, Z / 2, Z / 2 + L, nz * 12, true), [-1] = strand(-1, Z / 2, Z / 2 + L, nz * 12, true) }
  local crossings, dots = {}, {}
  for k = 0, nz - 1 do
    local c = point(k * Z, 0)
    local over = k % 2 == 0 and 1 or -1
    local piece = strand(over, (k - 0.5) * Z, (k + 0.5) * Z, 12)
    -- The clip disc: a + w round the crossing, less where a tight corner
    -- brings the piece's ends nearer, so they and their caps stay outside.
    local r = a + w
    for _, e in ipairs({ piece[1], piece[#piece] }) do
      r = math.min(r, sqrt((e[2] - c[1]) ^ 2 + (e[3] - c[2]) ^ 2) - w / 2 - 0.25)
    end
    crossings[#crossings + 1] = { x = c[1], y = c[2], over = over, piece = piece, clip = r }
    local e = point((k + 0.5) * Z, 0)
    dots[#dots + 1] = circle(e[1], e[2], 0.38 * a)
  end
  local function rule(off)
    local pts, n = {}, math.ceil(L)
    for i = 0, n - 1 do
      local p = point(L * i / n, off)
      pts[#pts + 1] = (i == 0) and { "m", p[1], p[2] } or { "l", p[1], p[2] }
    end
    pts[#pts + 1] = { "z" }
    return pts
  end
  return { strands = strands, crossings = crossings, dots = dots,
    rules = { rule(-(a + 1.5)), rule(a + 1.5) }, w = w }
end

-- Paint the guilloche band round text block t, in `ink`.
function M.paint_band(pt, t, o, a, ink)
  local w = math.min(ink.width, 1.6)
  local b = M.band(t, o, a, w)
  local colour = { [1] = ink.fill[1], [-1] = ink.fill[2] }
  pt:stroke(b.rules, ink.band, 0.5, 1, { many = true })
  -- Side -1 first, so side 1 lies on top wherever it is not painted again.
  for _, side in ipairs({ -1, 1 }) do
    pt:stroke(b.strands[side], ink.band, w, 1)
    pt:stroke(b.strands[side], colour[side], w * 0.55, 1)
  end
  for _, c in ipairs(b.crossings) do
    if c.over == -1 then
      pt:clip_begin(circle(c.x, c.y, c.clip))
      pt:stroke(c.piece, ink.band, w, 1)
      pt:stroke(c.piece, colour[-1], w * 0.55, 1)
      pt:clip_end()
    end
  end
  K.fill(pt, b.dots, ink.accent, ink, { many = true, outline = true })
  pt:stroke(b.dots, ink.band, 0.35, 1, { many = true })
  return b
end

return M
