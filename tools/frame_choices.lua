-- Looks tried for the frames before one is built into the engine, for
-- tools/frame_flora.lua. Nothing in lua/flora/ calls them: each stands in
-- for an engine function while one page is painted (M.with).
--
-- Edge (#92): how far the main stem of a plant drawn whole keeps from the
-- paper. The engine limits a scaled plant's alone (layout.margins).
--   a     the scaled plant's limits at every width
--   b     from those limits, eased over EASE of the threshold, to c's
--   c     no limit but the paper's edge
-- Ring (#91): what wreath and scrollwork do where the title leaves the
-- oval no room beside it, or the oval runs off the paper. A page whose oval
-- clears the title on the paper is left alone.
--   open  a garland over the title and one under it, open at the sides
--   thin  one ring in the margins, narrowed towards the sides
--   even  the same ring, as narrow all the way round as at the sides

local Frames = require("flora.frames")
local G = require("flora.geom")
local Layout = require("flora.layout")
local Orn = require("flora.ornaments")
local Oval = require("flora.oval")
local Scroll = require("flora.orn_scroll")
local Scrollwork = require("flora.orn_scrollwork")

local M = {}
local pi = math.pi
local MM = 72 / 25.4

local function copy(t)
  local s = {}
  for k, v in pairs(t) do s[k] = v end
  return s
end

-- ------------------------------------------------------------------
-- Edge

-- frames.lua's FIT, FOOT_FULL and STEM_EDGE, and the pad a page with a
-- header keeps (layout.margins' paper_pad).
local FIT, FOOT_FULL, STEM_EDGE, ON_PAPER = 70, 15 * MM, 12, 3
local EASE = { 1, 1.4 }
-- The layouts whose foot counts in full only at FIT, and those whose plants
-- have none that counts (frames.lua's rooms).
local FOOT = { surround = FIT, title = FIT, flank = 0 }

-- How far past the threshold for a whole plant frame f of `layout` is:
-- 1 at it, 1.4 where the margin is 1.4 times as wide.
local function over(layout, f)
  local t, full = f.spec.text, FOOT[layout] or FOOT_FULL
  local side = (t.x0 + (layout == "flank" and 12 or 0)) / FIT
  return full == 0 and side or math.min(side, t.y0 / full)
end

local margins, frames_of = Layout.margins, Frames.of

local function edged(choice)
  return {
    { Frames, "of", function(spec)
      local fs = frames_of(spec)
      for _, f in ipairs(fs) do
        if f.spec.bend_fits and not f.spec.stem_edge then f.spec.edge_over = over(spec.layout or "left", f) end
      end
      return fs
    end },
    { Layout, "margins", function(spec)
      local m = margins(spec)
      if not spec.edge_over then return m end
      if choice == "c" then
        m.paper_pad = m.paper_pad or ON_PAPER
        return m
      end
      local s = copy(spec)
      s.stem_edge = STEM_EDGE
      local held = margins(s)
      local u = choice == "a" and 0 or G.smoothstep(EASE[1], EASE[2], spec.edge_over)
      held.y0 = held.y0 + (m.y0 - held.y0) * u
      held.paper_pad = held.paper_pad + (ON_PAPER - held.paper_pad) * u
      held.text_pad = u < 1 and held.text_pad + (spec.gutter or 9) * u or nil
      return held
    end },
  }
end

-- ------------------------------------------------------------------
-- Ring

-- The title clears the oval when its corners lie CLEAR of the band's inner
-- half or more from the oval's line.
local CLEAR = 0.6

-- A closed curve |x/a|^n + |y/b|^n = 1 as a plant's frame, walked as
-- oval.lua's oval is; n = 2 is that oval, and a larger n squares it.
local Ring = setmetatable({}, { __index = getmetatable(Oval.new(0, 0, 1, 1)).__index })
Ring.__index = Ring
local N = 1440

-- kx, kt, kf: the band's scale at the sides, the top and the foot.
local function ring(cx, cy, a, b, n, kx, kt, kf)
  local o = setmetatable({ cx = cx, cy = cy, a = a, b = b, n = n, kx = kx, kt = kt, kf = kf, th = {}, s = {}, y = {} }, Ring)
  local px, py
  for i = 0, N do
    local th = -pi / 2 - 2 * pi * i / N
    local x, y = o:point(th)
    local d = i > 0 and math.sqrt((x - px) ^ 2 + (y - py) ^ 2) or 0
    o.th[i + 1], o.s[i + 1] = th, (o.s[i] or 0) + d
    -- Length along the frame: a point's scale is the same both ways.
    o.y[i + 1] = (o.y[i] or 0) + d / o:scale(th + pi / N)
    px, py = x, y
  end
  o.len, o.ylen = o.s[N + 1], o.y[N + 1]
  return o
end

function Ring:point(th)
  local c, s = math.cos(th), math.sin(th)
  local u, v = math.abs(c) / self.a, math.abs(s) / self.b
  local r = (u ^ self.n + v ^ self.n) ^ (-1 / self.n)
  local gx, gy = u ^ (self.n - 1) / self.a, v ^ (self.n - 1) / self.b
  local l = math.sqrt(gx * gx + gy * gy)
  return self.cx + r * c, self.cy + r * s, (c > 0 and -gx or gx) / l, (s > 0 and -gy or gy) / l
end

function Ring:scale(th)
  local _, _, _, ny = self:point(th)
  return self.kx + ((ny < 0 and self.kt or self.kf) - self.kx) * G.smoothstep(0.1, 0.7, ny * ny)
end

-- The angle where table `t` (s or y) reaches v, any real v.
local function angle_at(self, t, v)
  v = v % t[N + 1]
  local lo, hi = 1, N + 1
  while hi - lo > 1 do
    local mid = (lo + hi) // 2
    if t[mid] <= v then lo = mid else hi = mid end
  end
  return self.th[lo] + (self.th[hi] - self.th[lo]) * (v - t[lo]) / (t[hi] - t[lo])
end
function Ring:theta(s) return angle_at(self, self.s, s) end

function Ring:maps(y0, xc, mirror)
  local function fn(x, y)
    local th = angle_at(self, self.y, y0 + y)
    local px, py, nx, ny = self:point(th)
    local d = (x - xc) * self:scale(th)
    px, py = px + nx * d, py + ny * d
    return mirror and 2 * self.cx - px or px, py
  end
  -- The nearest sample: the pages measured reserve nothing the inverse
  -- would have to carry in exactly.
  local function inv(px, py)
    if mirror then px = 2 * self.cx - px end
    local best, bd = 1, math.huge
    for i = 1, N + 1, 4 do
      local x, y = self:point(self.th[i])
      local d = (x - px) ^ 2 + (y - py) ^ 2
      if d < bd then best, bd = i, d end
    end
    local x, y, nx, ny = self:point(self.th[best])
    local v = self.y[best]
    if v > self.ylen * 0.75 then v = v - self.ylen end
    return xc + ((px - x) * nx + (py - y) * ny) / self:scale(self.th[best]), v - y0
  end
  return fn, inv
end

-- What a page of `spec` has for a ring: its title, the nearest lines over
-- and under it, and the band of its curve (frames.lua's M.oval): `out` from
-- the curve to the band's outer side and `d` to its inner.
local function room(spec)
  local B = copy(spec.title or Frames.top_block(spec))
  local edge, gutter = spec.edge or 16, spec.gutter or 9
  local mw = G.clamp(spec.width * 0.15, 56, 100)
  local xc = edge + mw * 0.4
  local lo, hi, line = 0, spec.height, nil
  for _, l in ipairs(spec.lines or {}) do
    if l.y1 < B.y0 - 0.5 and l.y1 + 4 > lo then lo, line = l.y1 + 4, l end
    if l.y0 > B.y1 + 0.5 then hi = math.min(hi, l.y0 - 4) end
  end
  return { B = B, edge = edge, gutter = gutter, mw = mw, xc = xc, d = edge + mw + gutter - xc, lo = lo, hi = hi, line = line,
    half = math.max(spec.width / 2 - B.x0, B.x1 - spec.width / 2) }
end

-- Whether the engine's own oval clears the title and lies on the paper.
local function clears(spec)
  local B = spec.title or Frames.top_block(spec)
  local ov, mw, xc = Frames.oval(spec, B, spec.layout == "scrollwork" and 40 or nil)
  local d = (spec.edge or 16) + mw + (spec.gutter or 9) - xc
  if ov.cy + ov.b > spec.height or ov.cy < ov.b then return false end
  for _, x in ipairs({ B.x0, B.x1 }) do
    for _, y in ipairs({ B.y0, B.y1 }) do
      local px, py, nx, ny = ov:point(ov:nearest(x, y))
      if (x - px) * nx + (y - py) * ny < CLEAR * d then return false end
    end
  end
  return true
end

local function seed_of(spec, i) return i == 2 and (tonumber(spec.seed) or 1) * 31 + 2 * 7907 or nil end

-- Two plants of `bare` frames along ring `o` from frame length y0 to y1.
local function pair(bare, spec, o, r, y0, y1, density, first)
  local fs = {}
  for i, side in ipairs({ "left", "right" }) do
    local fn, inv = o:maps(y0, r.xc, side == "right")
    local xi = r.edge + r.mw + r.gutter
    fs[i] = bare(spec, fn, inv, xi + 40, y1 - y0, xi, { label = first .. side, seed = seed_of(spec, i) or spec.seed,
      density = density, edge = r.edge, gutter = r.gutter, tune = spec.tune })
  end
  return fs
end

-- The scrollwork's plan on ring o, its head and foot drawn at the band's
-- scale there.
local function plan_on(spec, o)
  local plan = Scrollwork.plan(spec, o)
  local function about(b, y, k)
    return { o.cx + (b[1] - o.cx) * k, y + (b[2] - y) * k, o.cx + (b[3] - o.cx) * k, y + (b[4] - y) * k }
  end
  plan.head, plan.foot = about(plan.head, o.cy + o.b, o.kt), about(plan.foot, o.cy - o.b, o.kf)
  plan.w = plan.w * math.max(0.6, math.min(o.kt, o.kf))
  return plan
end

-- How far the scrollwork's head and foot reach out from the curve, pt.
local HEAD_OUT, FOOT_OUT = 49, 52

-- The scale of a ring's end between the title and `at`, whose band reaches
-- `out` beyond its curve.
local function end_scale(space, r, out) return math.min(1, space / (out + r.d)) end

-- A line too near the title for a ring's foot between them, `out` beyond its
-- curve, joins the title.
local function join(r, W, out)
  if not r.line or end_scale(r.B.y0 - r.lo, r, out) >= 0.5 then return end
  r.B.y0, r.lo = math.min(r.B.y0, r.line.y0), 0
  r.half = math.max(r.half, W / 2 - r.line.x0, r.line.x1 - W / 2)
end

local function closed_ring(spec, bare, even)
  local r = room(spec)
  local scroll = spec.layout == "scrollwork"
  local W, B = spec.width, r.B
  local ho, fo = scroll and HEAD_OUT or r.xc, scroll and FOOT_OUT or r.xc
  join(r, W, fo)
  local kx = G.clamp((W / 2 - r.half) / (r.edge + r.mw + r.gutter), 0.2, 1)
  local kt, kf = end_scale(r.hi - B.y1, r, ho), end_scale(B.y0 - r.lo, r, fo)
  if even then kx = math.min(kx, kt, kf); kt, kf = kx, kx end
  local a = W / 2 - r.xc * kx
  -- As tall as today's oval at most, and no nearer the title than its band.
  local mid = (B.y0 + B.y1) / 2
  local top = math.max(B.y1 + r.d * kt, math.min(r.hi - ho * kt, mid + 1.3 * a))
  local bot = math.min(B.y0 - r.d * kf, math.max(r.lo + fo * kf, mid - 1.3 * a))
  local b, cy = (top - bot) / 2, (top + bot) / 2
  -- The roundest curve that has come in no more than a gutter's part at the
  -- height of the title's corners.
  local hy = math.max(B.y1 - cy, cy - B.y0) / b
  local n = 2
  while n < 7 and a * (1 - (1 - hy ^ n) ^ (1 / n)) > 0.2 * r.d * kx do n = n + 0.1 end
  local o = ring(W / 2, cy, a, b, n, kx, kt, kf)
  local density = scroll and 0.55 or 0.75
  if not scroll then return pair(bare, spec, o, r, -(r.edge + 10), o.ylen / 2 - 12, density, "") end
  local plan = plan_on(spec, o)
  local fs = pair(bare, spec, o, r, (plan.foot[3] - plan.foot[1]) * 0.45 / o.kf,
    o.ylen / 2 - (plan.head[3] - plan.head[1]) * 0.7 / o.kt, density, "")
  fs.before = function(pt) Scrollwork.under(pt, spec, o, plan) end
  fs.after = function(pt) Scrollwork.over(pt, spec, o, plan) end
  return fs
end

local SHORTEST = 100  -- the least frame length a stretch of plants needs, pt
local function open_ring(spec, bare)
  local r = room(spec)
  local scroll = spec.layout == "scrollwork"
  local W, B = spec.width, r.B
  local ho, fo = scroll and HEAD_OUT or r.xc, scroll and FOOT_OUT or r.xc
  join(r, W, fo)
  local k = math.max(0.4, math.min(end_scale(r.hi - B.y1, r, ho), end_scale(B.y0 - r.lo, r, fo)))
  local a = W / 2 - r.xc * k - 4
  local mid = (B.y0 + B.y1) / 2
  local top, bot = math.min(r.hi - ho * k, mid + 1.3 * a), math.max(r.lo + fo * k, mid - 1.3 * a)
  local o = ring(W / 2, (top + bot) / 2, a, (top - bot) / 2, 2, k, k, k)
  -- Where the band, going up the left side, comes to the title and leaves it.
  local low, high
  for i = 1, N // 2 + 1 do
    local _, y = o:point(o.th[i])
    if y < B.y0 - 0.55 * r.d * k then low = i end
    if not high and y > B.y1 + 0.55 * r.d * k then high = i end
  end
  local density = scroll and 0.55 or 0.75
  local plan = scroll and plan_on(spec, o)
  local fs = {}
  local from = plan and (plan.foot[3] - plan.foot[1]) * 0.45 / k or -(r.edge + 10)
  local to = o.ylen / 2 - (plan and (plan.head[3] - plan.head[1]) * 0.7 / k or 12)
  -- A stretch shorter than its own bloom and root gets no plants.
  local function grow(y0, y1, name)
    if y1 - y0 < SHORTEST then return end
    for _, f in ipairs(pair(bare, spec, o, r, y0, y1, density, name)) do fs[#fs + 1] = f end
  end
  if low then grow(from, o.y[low], "foot ") end
  if high then grow(o.y[high], to, "head ") end
  if not plan then return fs end
  -- The gilt is cut where the plants stop, each end closed by a scroll.
  local _, y0 = o:point(o.th[low or 1])
  local _, y1 = o:point(o.th[high or N // 2 + 1])
  local function cut(pt, fn)
    pt:clip_begin({ { "m", 0, 0 }, { "l", W, 0 }, { "l", W, y0 }, { "l", 0, y0 }, { "z" },
      { "m", 0, y1 }, { "l", W, y1 }, { "l", W, spec.height }, { "l", 0, spec.height }, { "z" } })
    fn(pt, spec, o, plan)
    if pt.gilt_pending then require("flora.orn_raster").flush(pt) end
    pt:clip_end()
  end
  fs.before = function(pt) cut(pt, Scrollwork.under) end
  fs.after = function(pt)
    cut(pt, Scrollwork.over)
    Orn.draw({ draw = function(p)
      for _, e in ipairs({ { low, 1 }, { high, -1 } }) do
        if e[1] then
          local x, y = o:point(o.th[e[1]])
          local x2, y2 = o:point(o.th[e[1] + e[2]])
          for _, side in ipairs({ 1, -1 }) do
            local at = { side == 1 and x or 2 * o.cx - x, y }
            Scroll.scroll(p, at, math.atan(y2 - y, (x2 - x) * side), 34 * k, -side * e[2], plan.w * 0.9)
            if p.gilt_pending then require("flora.orn_raster").flush(p) end
          end
        end
      end
    end }, pt, nil, { 0, 0, 0, 0 })
  end
  return fs
end

local function ringed(choice, bare)
  return { { Frames, "of", function(spec)
    if clears(spec) then return frames_of(spec) end
    if choice == "open" then return open_ring(spec, bare) end
    return closed_ring(spec, bare, choice == "even")
  end } }
end

-- ------------------------------------------------------------------

M.EDGE = { a = true, b = true, c = true }
M.RING = { open = true, thin = true, even = true }

-- Calls fn(...) with `choice` in place; nil is the engine as it is. `bare`
-- makes a bare frame (tools/frame_flora.lua's).
function M.with(choice, bare, fn, ...)
  local swaps = {}
  if M.EDGE[choice] then swaps = edged(choice)
  elseif M.RING[choice] then swaps = ringed(choice, bare)
  elseif choice then error("no choice " .. choice) end
  for _, s in ipairs(swaps) do s[4] = s[1][s[2]]; rawset(s[1], s[2], s[3]) end
  local got = table.pack(pcall(fn, ...))
  for _, s in ipairs(swaps) do rawset(s[1], s[2], s[4]) end
  if not got[1] then error(got[2], 0) end
  return table.unpack(got, 2, got.n)
end

return M
