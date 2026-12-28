-- The title layouts after engraved title pages (frames.lua): flank,
-- wreath, bouquet and scrollwork; the oval their curved frames follow
-- (oval.lua); and \floraletters' options (letters.lua).
local H = dofile("tests/helper.lua")
local Compose = require("flora.compose")
local Paint = require("flora.paint")
local Frames = require("flora.frames")
local Oval = require("flora.oval")
local Ribbon = require("flora.orn_ribbon")
local Settings = require("flora.settings")
local Letters = require("flora.letters")

local W, PH = 595.28, 841.89
local LAYOUTS = { "flank", "wreath", "bouquet", "scrollwork" }

-- A title page: 2.5 cm margins, a three-line title in the middle, an
-- author's line under it and an imprint at the foot, under the middle of
-- the page.
local function title_page(seed)
  local title = {
    { x0 = 220, x1 = 375, y0 = 560, y1 = 600 },
    { x0 = 250, x1 = 345, y0 = 520, y1 = 540 },
    { x0 = 200, x1 = 395, y0 = 470, y1 = 500 },
  }
  local imprint = { x0 = 255, x1 = 340, y0 = 72, y1 = 80 }
  -- An author's line under the title, in the bouquet's reach.
  local author = { x0 = 245, x1 = 350, y0 = 380, y1 = 392 }
  local lines = { title[1], title[2], title[3], author, imprint }
  return {
    width = W, height = PH, seed = seed, page = 1,
    text = { x0 = 71, y0 = 71, x1 = 524, y1 = 771 },
    lines = lines, title = { x0 = 200, y0 = 470, x1 = 395, y1 = 600 },
  }, title, imprint, author
end

-- Every painted point of a page as {x, y, r, tag}, with the frame being
-- painted when it was (nil outside the frames).
local function points(spec)
  local pts, label = {}, nil
  spec.on_frame = function(f) label = f.label end
  spec.probe = function(x, y, r, tag)
    -- Only plants paint inside frames; "under", "over" and "title" are the
    -- layout's own pieces.
    local plant = tag ~= "under" and tag ~= "over" and tag ~= "title"
    pts[#pts + 1] = { x, y, r or 0, tag, plant and label or nil }
  end
  Paint.reset_resources()
  local pt = Compose.page(spec)
  return pts, pt
end

local function on_box(p, b, pad)
  pad = pad or 1
  return p[1] + p[3] > b.x0 + pad and p[1] - p[3] < b.x1 - pad and p[2] + p[3] > b.y0 + pad and p[2] - p[3] < b.y1 - pad
end

-- Each layout's page, painted once with its points recorded, on its own
-- seed; the checks below share them.
local pages = {}
for i, lay in ipairs(LAYOUTS) do
  local spec, title, imprint, author = title_page(i)
  spec.layout = lay
  local pts, pt = points(spec)
  pages[lay] = { spec = spec, title = title, imprint = imprint, author = author, pts = pts, pt = pt }
end

-- No title layout paints on the page's lines; the bouquet's plants grow
-- behind its title lines, which its ribbons cover, but never on the
-- author's line or the imprint. A runner rising by the page's middle
-- would cross the imprint.
for _, lay in ipairs(LAYOUTS) do
  local pg = pages[lay]
  local check = lay == "bouquet" and { pg.author, pg.imprint } or pg.spec.lines
  local where
  for _, p in ipairs(pg.pts) do
    for _, l in ipairs(check) do
      if not where and on_box(p, l) then where = string.format("(%.1f, %.1f) %s", p[1], p[2], tostring(p[4])) end
    end
  end
  H.check(not where, string.format("%s paints on text at %s", lay, tostring(where)))
  H.check(#pg.pts > 2000, string.format("%s paints only %d points", lay, #pg.pts))
end

-- A page on a curved frame reproduces.
do
  local spec = title_page(7)
  spec.layout = "wreath"
  Paint.reset_resources()
  local a = Compose.page(spec):code()
  Paint.reset_resources()
  H.check(Compose.page(spec):code() == a, "wreath does not reproduce")
end

-- The outer-corner runner is left out when it would cross text, and only
-- then.
do
  local Layout = require("flora.layout")
  local Rng = require("flora.rng")
  local spec = { width = 300, height = 842, text = { x0 = 190, y0 = 71, x1 = 300, y1 = 771 }, lines = {} }
  local g, m = Layout.region(spec)
  local r = Layout.runners(Rng.new(1), m, { 190, 24 }, 300, 16, g)
  H.check(#r == 1, "a runner clear of text was left out")
  local mid = r[1].pts[math.floor(#r[1].pts * 0.6)]
  spec.lines = { { x0 = mid[1] - 20, y0 = mid[2] - 4, x1 = mid[1] + 20, y1 = mid[2] + 4 } }
  g, m = Layout.region(spec)
  H.check(#Layout.runners(Rng.new(1), m, { 190, 24 }, 300, 16, g) == 0, "a runner crossing a line was kept")
end

-- Every new layout parses, and a wrong one names them all.
do
  for _, lay in ipairs(Frames.order) do
    H.check(Settings.parse("layout=" .. lay).layout == lay, "layout=" .. lay .. " does not parse")
  end
  local ok, err = pcall(Settings.parse, "layout=oval")
  H.check(not ok and tostring(err):find("scrollwork", 1, true), "a wrong layout's error does not list scrollwork: " .. tostring(err))
end

-- The oval's maps: a frame point goes to the page and back, on both
-- sides, and frame x grows inward.
do
  local ov = Oval.new(W / 2, 430, 240, 300)
  H.check(math.abs(ov.len - 2 * math.pi * math.sqrt((240 ^ 2 + 300 ^ 2) / 2)) < ov.len * 0.01, "oval perimeter is off")
  for _, mirror in ipairs({ false, true }) do
    local fn, inv = ov:maps(-20, 50, mirror)
    for _, q in ipairs({ { 10, 0 }, { 50, 100 }, { 90, 400 }, { 30, ov.len / 2 - 30 }, { 70, -10 } }) do
      local px, py = fn(q[1], q[2])
      local x, y = inv(px, py)
      H.check(math.abs(x - q[1]) < 1e-6 and math.abs(y - q[2]) < 1e-6,
        string.format("oval map (mirror %s) sends (%g, %g) back as (%.4f, %.4f)", tostring(mirror), q[1], q[2], x, y))
    end
    -- Inward: further along frame x is nearer the centre.
    local ax, ay = fn(20, 300)
    local bx, by = fn(80, 300)
    local da = (ax - ov.cx) ^ 2 / ov.a ^ 2 + (ay - ov.cy) ^ 2 / ov.b ^ 2
    local db = (bx - ov.cx) ^ 2 / ov.a ^ 2 + (by - ov.cy) ^ 2 / ov.b ^ 2
    H.check(da > 1 and db < 1, "frame x does not run from outside the oval to inside it")
    -- The left frame climbs the left side, the right one the right.
    local mx = fn(50, ov.len / 4)
    H.check(mirror and mx > ov.cx or not mirror and mx < ov.cx, "frame is on the wrong side")
  end
  -- An arclength's angle lies between the samples either side of it.
  for i = 1, #ov.s - 1 do
    H.check(ov:theta(ov.s[i]) == ov.th[i], "theta misses sample " .. i)
    local mid = ov:theta((ov.s[i] + ov.s[i + 1]) / 2)
    H.check(mid < ov.th[i] and mid > ov.th[i + 1], "theta leaves the samples round " .. i)
  end
  -- A point past the foot maps below the frame, not past its top.
  local _, inv = ov:maps(0, 50, false)
  local x, y = ov:point(ov:theta(ov.len - 30))
  local _, fy = inv(x, y)
  H.check(fy < 0 and fy > -40, string.format("a point past the foot maps to frame y %.1f", fy))
end

-- A ring's maps go there and back too, its band scaled as at that point; and
-- a ring with an oval's shape is the oval.
do
  local ring = Oval.ring({ cx = 200, cy = 130, a = 180, b = 90, n = 5, kx = 0.3, kt = 0.9, kf = 0.6 })
  for _, mirror in ipairs({ false, true }) do
    local fn, inv = ring:maps(-20, 50, mirror)
    for _, y in ipairs({ -10, 0, 60, 200, 350, 500, ring.ylen / 2 - 20 }) do
      for _, x in ipairs({ 20, 50, 70 }) do
        local px, py = fn(x, y)
        local bx, by = inv(px, py)
        H.check(math.abs(bx - x) < 0.5 and math.abs(by - y) < 0.5,
          string.format("ring map (mirror %s) sends (%g, %g) back as (%.3f, %.3f)", tostring(mirror), x, y, bx, by))
      end
    end
  end
  for th, k in pairs({ [0] = 0.3, [math.pi] = 0.3, [math.pi / 2] = 0.9, [-math.pi / 2] = 0.6 }) do
    local x, y, nx, ny, at = ring:point(th)
    H.check(math.abs(at - k) < 1e-9, string.format("the ring's band is %.3f wide at angle %.2f, not %.1f", at, th, k))
    H.check(math.abs(math.abs(x - 200) - 180) < 1e-9 or math.abs(math.abs(y - 130) - 90) < 1e-9, "the ring does not reach its half axes")
    H.check(math.abs(nx * nx + ny * ny - 1) < 1e-9 and nx * (200 - x) + ny * (130 - y) > 0, "a ring's normal is not a unit inward")
  end
  local ov = Oval.new(200, 130, 180, 90)
  local same = Oval.ring({ cx = 200, cy = 130, a = 180, b = 90, n = 2, kx = 1, kt = 1, kf = 1 })
  for i = 0, 35 do
    local x, y = same:point(math.pi * i / 18)
    H.check(math.abs(((x - 200) / 180) ^ 2 + ((y - 130) / 90) ^ 2 - 1) < 1e-9, "a ring of n 2 is no ellipse")
  end
  H.check(math.abs(same.len - ov.len) < ov.len * 1e-3 and math.abs(same.ylen - same.len) < 1e-6, "a ring of n 2 is not as long as the oval")
end

-- On a circle the samples lie at the starts of theta's table, so an
-- arclength a rounding under a sample can look itself up one sample too
-- far along, and must step back. The angle itself would hide a missing
-- step (it moves by less than a rounding), so the samples' angles are
-- set to 0 and 1 in turn: read from the wrong side, one leaves 0 to 1.
do
  local late, wrong = 0, 0
  for r = 290, 310 do
    local ov = Oval.new(0, 0, r, r)
    local S, n = ov.s, #ov.s - 1
    for i = 1, n + 1 do ov.th[i] = i % 2 end
    for i = 2, n do
      local s = S[i] - S[i] * 2 ^ -53
      if s == S[i] then s = S[i] - S[i] * 2 ^ -52 end
      if S[ov.from[math.floor(s / ov.len * n)]] > s then late = late + 1 end
      local th = ov:theta(s)
      if th < 0 or th > 1 then wrong = wrong + 1 end
    end
  end
  H.check(late > 0, "no arclength looks itself up a sample too far along")
  H.check(wrong == 0, wrong .. " arclengths just under a sample are read from the wrong side of it")
end

-- The oval's seam: an angle a rounding off the foot, on either side and
-- any whole turn, has an arclength in [0, len]; and a wreath whose frame
-- meets such an angle (seven or eight title rows on a slide) is painted.
do
  local ov = Oval.new(226.77, 128, 200, 100)
  local off
  for turns = -2, 2 do
    for e = -40, 40 do
      local ok, s = pcall(ov.arclength, ov, -math.pi / 2 + turns * 2 * math.pi + e * 2 ^ -52)
      if not (ok and s >= 0 and s <= ov.len) then off = off or string.format("turns %d, %d ulps: %s", turns, e, tostring(s)) end
    end
  end
  H.check(not off, "arclength at the foot: " .. tostring(off))
  local w, h = 453.54, 256.07
  for _, rows in ipairs({ 7, 8 }) do
    local lines = {}
    for i = 1, rows do
      local y1 = h / 2 + rows * 7 - (i - 1) * 14
      lines[i] = { x0 = 120, x1 = w - 120, y0 = y1 - 10, y1 = y1 }
    end
    Paint.reset_resources()
    local ok, err = pcall(function()
      return Compose.page({ width = w, height = h, seed = 1, page = 1, layout = "wreath",
        text = { x0 = 28, y0 = 20, x1 = w - 28, y1 = h - 20 }, lines = lines }):code()
    end)
    H.check(ok, string.format("wreath round %d title rows: %s", rows, tostring(err)))
  end
end

-- Wreath: each plant keeps to its own half of the oval, and inside the
-- band round it.
do
  local pg = pages.wreath
  local ov = Frames.of(pg.spec).oval
  local pts = pg.pts
  local stray = {}
  for _, p in ipairs(pts) do
    local side = p[5]
    if side == "left" and p[1] > W / 2 + 70 or side == "right" and p[1] < W / 2 - 70 then
      stray[side] = (stray[side] or 0) + 1
    end
  end
  H.check(not stray.left and not stray.right,
    string.format("wreath plants stray to the other side (left %d, right %d)", stray.left or 0, stray.right or 0))
  H.check(ov.a > 200 and ov.b <= ov.a * 1.3 + 1e-6, "wreath oval is not page-wide or is taller than 1.3 of its width")
end

-- An oval keeps to the room between the lines round the title.
do
  local spec, _, imprint = title_page(1)
  local ov, mw, xc = Frames.oval(spec, spec.title)
  H.check(ov.cy - ov.b - xc >= imprint.y1, string.format("oval's band (%.1f) reaches the imprint (%.1f)", ov.cy - ov.b - xc, imprint.y1))
  H.check(mw > 0, "no band")
end

-- Flank: the plants keep to the side margins, out of the contents'
-- column, and the foot piece sits between their roots, clear of the
-- lines.
do
  local spec = pages.flank.spec
  local fs = Frames.of(spec)
  local piece = fs.title and fs.title[1]
  H.check(piece, "flank has no foot piece")
  local b = piece.box
  H.check(math.abs((b[1] + b[3]) / 2 - W / 2) < 1e-6, "foot piece is not centred")
  for _, l in ipairs(spec.lines) do
    H.check(not (b[3] > l.x0 and b[1] < l.x1 and b[4] > l.y0 and b[2] < l.y1), "foot piece overlaps a line")
  end
  local pts = pages.flank.pts
  local inside = 0
  local half = 395 - W / 2 + 12
  for _, p in ipairs(pts) do
    if p[5] and math.abs(p[1] - W / 2) < half - 14 and p[2] > spec.text.y0 + 14 then inside = inside + 1 end
  end
  H.check(inside == 0, string.format("flank plants paint %d points in the contents' column", inside))
end

-- Bouquet: one ribbon per title line, whose face holds the line; the
-- plants stay inside the bouquet's outline; the right half stands lower.
do
  local spec, title = pages.bouquet.spec, pages.bouquet.title
  local fs = Frames.of(spec)
  H.check(#Frames.lines_in(spec, spec.title) == #title, "bouquet does not find every title line")
  for i, l in ipairs(title) do
    local r = Ribbon.shape(l, i % 2 == 1 and -1 or 1)
    local f = r.face
    H.check(f[1][1] <= l.x0 - 4 and f[2][1] >= l.x1 + 4 and f[1][2] <= l.y0 - 3 and f[3][2] >= l.y1 + 3,
      "ribbon face does not hold its line")
  end
  H.check(fs[2].spec.height < fs[1].spec.height, "bouquet halves stand level")
  local mw = fs[1].spec.text.x0 - 4 - 9
  local base, h = fs[1].map[6], fs[1].spec.height
  local pts = pages.bouquet.pts
  local out, low = 0, 0
  for _, p in ipairs(pts) do
    if p[5] then
      local dx = math.abs(p[1] - W / 2)
      if dx > mw * 1.25 + 30 then out = out + 1 end
      -- Its outline narrows to the tie: the lowest fifth is under half its
      -- width (the tie's bow, painted over the plants, is not counted).
      if p[2] < base + h * 0.2 and dx > mw * 0.5 + 20 then low = low + 1 end
    end
  end
  H.check(out == 0, string.format("bouquet plants paint %d points outside the bouquet", out))
  H.check(low == 0, string.format("bouquet plants paint %d points wide of its narrow foot", low))
end

-- Scrollwork: the band is painted first, under the plants, and the plants
-- keep out of the head and foot pieces' boxes.
do
  local spec = pages.scrollwork.spec
  local plan = Frames.of(spec).scrollwork
  local pts, pt = pages.scrollwork.pts, pages.scrollwork.pt
  H.check(pt.boxes[1] and pt.boxes[1].tag == "under", "scrollwork band is not painted first")
  local last = pt.boxes[#pt.boxes]
  H.check(last and last.tag == "over", "scrollwork head and foot are not painted last")
  local hits = 0
  for _, p in ipairs(pts) do
    if p[5] then
      for _, k in ipairs({ plan.head, plan.foot }) do
        if on_box(p, { x0 = k[1], y0 = k[2], x1 = k[3], y1 = k[4] }, 2) then hits = hits + 1 end
      end
    end
  end
  H.check(hits == 0, string.format("scrollwork plants paint %d points in the head or foot", hits))
end

-- \floraletters' options are checked.
do
  local o = assert(Letters.options(""))
  H.check(o.style == "shaded" and o.arch == 0 and o.ink == nil, "lettering defaults changed")
  o = assert(Letters.options("style=engraved, arch=-30, ink=momiji"))
  H.check(o.style == "engraved" and o.arch == -30 and o.ink == "momiji", "lettering options did not parse")
  H.check(Letters.options("ink=black").ink == nil, "ink=black is not the default black")
  for _, bad in ipairs({ "style=gothic", "arch=200", "arch=wide", "ink=plaid", "size=3", "engraved" }) do
    H.check(not Letters.options(bad), "lettering accepted \"" .. bad .. "\"")
  end
end

H.done("titles")
