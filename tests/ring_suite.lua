-- The ring of wreath and scrollwork (frames.lua's M.oval) round titles of
-- every width, high, midway and low on the page, over a line at the text
-- block's foot or none. Returns a function of the test's name and its layout.
--
-- On the curve alone, at every width and margin:
--   kept   an oval that clears the lines and lies on the paper is kept
--   clear  a ring's band clears the lines, and its reach keeps on the paper
--   hop    the curve does not jump between neighbouring widths and margins,
--          but where the line at the foot changes side, and least of all
--          where an oval gives way to a ring
-- On pages painted, paper x margin x width, with the rest dealt in turn:
--   lines  the paint keeps off the lines
--   paper  and on the paper, as every main stem does
--   hero   every main stem reaches its bloom, with no corner on the way
--   leafy  no stretch of the ring is left bare
--   closed a reservation over the ring stays clear
--
-- FLORA_MATRIX_VERBOSE=1 prints what each page measures.

local H = dofile("tests/helper.lua")
local S = dofile("tests/surround_page.lua")
local Frames = require("flora.frames")

local PLACES = { "mid", "high", "low" }
-- The band's inner half that the lines keep clear of, as a share.
local CLEAR = 0.45
-- How far the curve may move, pt, as a title grows by 1/50 of the text block
-- or a margin by 1 mm (16 in this grid; 370 before the ring). A line at
-- the foot that changes side moves it by up to 85.
local HOP = 30
-- How far the curve, and the band's width, may move where an oval gives way
-- to a ring (10 here; 20 were the ring taken whole at once).
local SWITCH = 15
-- Raster gilt's images have a clear rim.
local RIM = { wreath = 0.05, scrollwork = 2 }
-- The least paint a twenty-fourth of the ring may have (S.leafy).
local LEAFY = 100

local verbose = os.getenv("FLORA_MATRIX_VERBOSE")

local function curve(ov)
  local q = {}
  for i = 0, 71 do
    local x, y, _, _, k = ov:point(math.pi * i / 36)
    q[i + 1] = { x, y, k or 1 }
  end
  return q
end

-- How far the points of curve p lie from curve q's chords, at most.
local function moved(p, q)
  local far = 0
  for _, a in ipairs(p) do
    local least = math.huge
    for j, b in ipairs(q) do
      local c = q[j % #q + 1]
      local dx, dy = c[1] - b[1], c[2] - b[2]
      local u = math.max(0, math.min(1, ((a[1] - b[1]) * dx + (a[2] - b[2]) * dy) / (dx * dx + dy * dy)))
      least = math.min(least, (a[1] - b[1] - u * dx) ^ 2 + (a[2] - b[2] - u * dy) ^ 2)
    end
    far = math.max(far, least)
  end
  return math.sqrt(far)
end

return function(name, layout)
  local inset = layout == "scrollwork" and 40 or nil
  local function ring(spec)
    local ov, mw, xc = Frames.oval(spec, spec.title, inset)
    return ov, mw, xc
  end

  local ovals, rings = 0, 0
  -- The curve of a page, and whether its foot line lies inside it.
  local function check(tag, spec, bare)
    local ov, mw, xc = ring(spec)
    local q = curve(ov)
    local d = 16 + mw + 9 - xc
    if ov.n then rings = rings + 1 else ovals = ovals + 1 end
    local least = math.huge
    for _, l in ipairs(spec.lines) do
      for _, p in ipairs(q) do
        local dx, dy = math.max(l.x0 - p[1], p[1] - l.x1, 0), math.max(l.y0 - p[2], p[2] - l.y1, 0)
        least = math.min(least, math.sqrt(dx * dx + dy * dy) / (d * p[3]))
      end
    end
    H.check(least >= CLEAR, string.format("%s: the curve comes within %.2f of its band of a line", tag, least))
    local up, down = spec.height - ov.cy - ov.b, ov.cy - ov.b
    H.check(up >= (xc - 16) * ov.kt - 0.01 and down >= (xc - 16) * ov.kf - 0.01,
      string.format("%s: the band reaches off the paper (%.1f over, %.1f under the curve)", tag, up, down))
    return q, not bare and spec.lines[#spec.lines].y0 > ov.cy - ov.b, ov, d
  end

  for _, paper in ipairs(S.PAPERS) do
    for n, place in ipairs(PLACES) do
      local bare = n == 2
      local function walk(what, from, to, step, make)
        local was, side, last
        for i = 0, math.floor((to - from) / step + 0.5) do
          local v = from + i * step
          local tag = string.format("%s, %s, %s, %s %g", layout, paper[1], place, what, v)
          local q, inside, ov, d = check(tag, make(v), bare)
          if was then
            local far = moved(q, was)
            H.check(far < HOP or inside ~= side, string.format("%s: the curve jumps %.0f pt", tag, far))
            if inside == side and (ov.n ~= nil) ~= (last.n ~= nil) then
              for j, p in ipairs(q) do far = math.max(far, d * math.abs(p[3] - was[j][3])) end
              H.check(far < SWITCH, string.format("%s: the page moves %.0f pt between oval and ring", tag, far))
            end
          end
          was, side, last = q, inside, ov
        end
      end
      for _, mm in ipairs({ 8, 20, 40 }) do
        walk(mm .. " mm, width", 0.4, 1, 0.02, function(v) return S.title_page(paper, mm, v, 1, layout, place, bare) end)
      end
      for _, w in ipairs({ 0.45, 1 }) do
        walk("width " .. w .. ", mm", 8, 40, 1, function(v) return S.title_page(paper, v, w, 1, layout, place, bare) end)
      end
    end
  end
  H.check(ovals > 50 and rings > 50, string.format("%d pages keep their oval and %d get a ring", ovals, rings))
  -- A ring is round where the title has room over and under it, and squared
  -- where it lies at the page's foot, so that its band is full at the corners.
  for n, c in ipairs({ { S.PAPERS[3], "mid" }, { S.PAPERS[1], "low" } }) do
    local s = S.title_page(c[1], 8, 1, 1, layout, c[2])
    local ov = ring(s)
    H.check(ov.n and (n == 1 and ov.n < 3 or n == 2 and ov.n > 8), string.format("%s, %s: a ring of n %s", c[1][1], c[2], tostring(ov.n)))
  end
  -- A title over the whole paper leaves a ring no room, but gets one.
  do
    local s = S.title_page(S.PAPERS[1], 8, 1, 1, layout)
    s.title = { x0 = 0, y0 = 0, x1 = s.width, y1 = s.height }
    local ov = ring(s)
    H.check(ov.a > 0 and ov.b > 0 and ov.len < math.huge, "a title over the whole paper gets no ring")
  end

  local n = 0
  for p, paper in ipairs(S.PAPERS) do
    for _, mm in ipairs({ 8, 20 }) do
      for _, w in ipairs({ 0.6, 1 }) do
        n = n + 1
        -- Dealt so that A4 keeps an oval, and the widest titles by the least
        -- margin lie high and low, where a ring has least room.
        local place, bare, seed = PLACES[(n + p + 1) % 3 + 1], n % 4 == 0, n % 3 + 1
        local tag = string.format("%s, %s, %d mm, width %g, %s%s, seed %d", layout, paper[1], mm, w, place, bare and "" or ", line", seed)
        local spec = S.title_page(paper, mm, w, seed, layout, place, bare)
        local ov, mw = ring(spec)
        -- A reservation over the ring's side.
        local closed = n % 5 == 0 and { 0, ov.cy - 12, 60, ov.cy + 12 }
        if closed then spec.reserve = { closed } end
        local pt, stem = S.page(spec)
        local lines, off = S.ink_in(spec, pt, spec.lines), S.off_paper(spec, pt)
        local least = S.leafy(spec, pt, ov, mw)
        if verbose then
          io.stderr:write(string.format("%-62s %s lines %d off %.1f turn %.0f missed %d leafy %d\n", tag, ov.n and "ring" or "oval",
            lines, off, stem.turn, stem.missed, least))
        end
        H.check(lines <= 4, string.format("%s: %d mm2 of the lines hold paint", tag, lines))
        H.check(off <= RIM[layout], string.format("%s: paint runs %.1f pt off the paper", tag, off))
        H.check(math.min(stem.side, stem.foot) >= 0, string.format("%s: a main stem comes %.1f pt from the paper's edge", tag, math.min(stem.side, stem.foot)))
        H.check(stem.missed == 0 and stem.turn < S.TURN, string.format("%s: %d main stems miss their bloom, and one turns %.0f degrees", tag, stem.missed, stem.turn))
        H.check(not ov.n or closed or least >= LEAFY, string.format("%s: a stretch of the ring has %d path ends", tag, least))
      end
    end
  end
  H.done(name)
end
