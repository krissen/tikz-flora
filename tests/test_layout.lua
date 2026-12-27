local H = dofile("tests/helper.lua")
local Compose = require("flora.compose")
local Paint = require("flora.paint")
local Frames = require("flora.frames")
local Settings = require("flora.settings")

local W = 595.28

-- Reservations are page boxes. Each plant closes only the inverse-mapped
-- portion in its own frame, including mirrors, rotations and ovals.
do
  local Layout = require("flora.layout")
  local Tune = require("flora.tune")
  local Serial = require("flora.serial")
  for _, name in ipairs(Frames.order) do
    local s = { width = 400, height = 300, layout = name, page = 1,
      text = { x0 = 80, y0 = 60, x1 = 320, y1 = 240 },
      reserve = { { 0, 80, 50, 160 }, { 390, 0, 410, 20 } } }
    local original = Serial.encode(s.reserve)
    Tune._with({ gesture = { top_inset = 70 } }, function()
      for _, f in ipairs(Frames.of(s)) do
        H.check(f.spec.top_inset ~= nil or not f.fn, name .. ': inherited a page inset')
        if f.map then
          local inv = Frames.invert(f.map)
          local expected = {}
          for _, r in ipairs(s.reserve) do
            local a,b = Frames.apply(inv,r[1],r[2])
            local c,d = Frames.apply(inv,r[3],r[4])
            local q = { math.max(0,math.min(a,c)), math.max(0,math.min(b,d)),
              math.min(f.spec.width,math.max(a,c)), math.min(f.spec.height,math.max(b,d)) }
            if q[1]<q[3] and q[2]<q[4] then expected[#expected+1]=q end
          end
          -- To a hair: a scaled frame (surround's) divides where this multiplies.
          local off = #f.spec.reserve == #expected and 0 or math.huge
          for i, q in ipairs(expected) do for j = 1, 4 do off = math.max(off, math.abs((f.spec.reserve[i] or q)[j] - q[j])) end end
          H.check(off < 1e-9, name .. ': reservation not mapped/clipped')
          if f.map[4] <= 0 then
            local _,m = Layout.region(f.spec)
            H.check(f.spec.top_inset==0 and m.y1==f.spec.height-(f.spec.edge or 16)-6,
              name .. ': page inset leaked into a turned frame')
          end
        elseif f.inv then
          for _, r in ipairs(f.spec.reserve) do
            H.check(r[1]>=0 and r[2]>=0 and r[3]<=f.spec.width and r[4]<=f.spec.height,
              name .. ': curved reservation escaped frame')
          end
        end
      end
    end)
    H.check(Serial.encode(s.reserve)==original,name .. ': mutated page reservations')
  end
  local s = {width=400,height=300,layout='centered',text={x0=80,y0=60,x1=320,y1=240},reserve={{0,80,50,160}}}
  local fs = Frames.of(s)
  H.check(#fs[1].spec.reserve==1 and #fs[2].spec.reserve==0,'left reservation closes right margin')
end

-- The helper's page with its text block (and lines) mirrored, so the wide
-- margin is on the right.
local function mirrored(seed)
  local s = H.page(seed)
  s.text = { x0 = W - s.text.x1, x1 = W - s.text.x0, y0 = s.text.y0, y1 = s.text.y1 }
  for _, l in ipairs(s.lines) do l.x0, l.x1 = W - l.x1, W - l.x0 end
  s.header_y = nil
  return s
end

-- A page with a centred text block and margins of 120pt on both sides.
local function centred(seed)
  local s = H.page(seed)
  s.text = { x0 = 120, y0 = 140, x1 = 475, y1 = 700 }
  local ls = {}
  for _, l in ipairs(s.lines) do
    if l.y0 > 140 and l.y1 < 700 then
      ls[#ls + 1] = { x0 = 120, x1 = math.min(475, l.x1 - 53), y0 = l.y0, y1 = l.y1 }
    end
  end
  s.lines, s.header_y = ls, nil
  return s
end

-- Every painted point of a page, in order.
local function points(spec)
  local pts = {}
  spec.probe = function(x, y, r) pts[#pts + 1] = { x, y, r } end
  Paint.reset_resources()
  Compose.page(spec)
  return pts
end

local function on_text(spec, pts)
  for _, p in ipairs(pts) do
    local x, y, r = p[1], p[2], p[3]
    for _, l in ipairs(spec.lines) do
      if x + r > l.x0 + 1 and x - r < l.x1 - 1 and y + r > l.y0 + 1 and y - r < l.y1 - 1 then
        return string.format("(%.1f, %.1f)", x, y)
      end
    end
  end
end

-- The default layout is the plain page: naming it changes nothing.
do
  Paint.reset_resources()
  local a = Compose.page(H.page(2)):code()
  local s = H.page(2)
  s.layout = "left"
  Paint.reset_resources()
  H.check(Compose.page(s):code() == a, "layout=left differs from the default")
end

-- layout=right on a mirrored page is the left layout mirrored: same seed,
-- same plant. Each layer's extents (paint.lua's boxes) match its mirror.
-- (Points themselves differ in number: a circle under a frame map is
-- painted as four curves rather than one centre and radius.)
do
  local base = H.page(4)
  base.header_y = nil
  Paint.reset_resources()
  local l = Compose.page(base).boxes
  local s = mirrored(4)
  s.layout = "right"
  Paint.reset_resources()
  local r = Compose.page(s).boxes
  H.check(#l == #r and #l >= 5, string.format("right has %d layers, left %d", #r, #l))
  local worst = 0
  for i = 1, math.min(#l, #r) do
    local a, b = l[i], r[i]
    H.check(a.tag == b.tag, "layers out of order: " .. a.tag .. " / " .. b.tag)
    worst = math.max(worst, math.abs(W - a.x1 - b.x0), math.abs(W - a.x0 - b.x1),
      math.abs(a.y0 - b.y0), math.abs(a.y1 - b.y1))
  end
  H.check(worst < 1e-6, string.format("right is not left mirrored (off by %.3g pt)", worst))
end

-- No layout paints over text, with and without the top inset.
for _, inset in ipairs({ 0, 48 }) do
  for _, lay in ipairs({ "right", "centered", "surround", "title", "split" }) do
    for seed = 1, 1 do
      local spec = (lay == "right" or lay == "split") and mirrored(seed) or centred(seed)
      if lay == "title" then
        spec.lines = { { x0 = 170, x1 = 425, y0 = 560, y1 = 600 }, { x0 = 230, x1 = 365, y0 = 530, y1 = 545 } }
      end
      spec.layout, spec.page = lay, 1
      if inset > 0 then spec.tune = { gesture = { top_inset = inset } } end
      local where = on_text(spec, points(spec))
      H.check(not where, string.format("%s seed %d inset %d paints on text at %s",
        lay, seed, inset, tostring(where)))
    end
  end
end

-- A reservation on the oval's seam closes only the arc near it.
do
  local s = {width=400,height=300,layout='wreath',text={x0=160,y0=110,x1=240,y1=190},reserve={{350,0,400,300}}}
  local fs, n = Frames.of(s), 0
  for _, f in ipairs(fs) do
    for _, r in ipairs(f.spec.reserve) do
      n = n + 1
      local x = f.fn((r[1] + r[3]) / 2, (r[2] + r[4]) / 2)
      H.check(x > 300, string.format('seam reservation closed the far arc at page x=%.0f', x))
    end
  end
  H.check(n > 0, 'seam reservation closed nothing')
end

-- A reserved rectangle stays empty.
do
  local spec = H.page(7)
  local r = { 200, 400, 350, 500 }
  spec.reserve = { r }
  local inside = 0
  spec.probe = function(x, y)
    if x > r[1] and x < r[3] and y > r[2] and y < r[4] then inside = inside + 1 end
  end
  Paint.reset_resources()
  Compose.page(spec)
  H.check(inside == 0, string.format("flora paints %d points inside a reserved rectangle", inside))
end

-- Plants scaled to narrow margins (frames.lua's fitted; tests/margin_suite.lua
-- sweeps them).
do
  local S = dofile("tests/surround_page.lua")
  local SLIDE, A4 = S.PAPERS[1], S.PAPERS[3]
  -- A gap between paragraphs under layout.lua's CLEARING at the page's size
  -- does not open to the plant, though in its own units it is a large one.
  local spec = S.text_page(A4, 12, false, 1, "left")
  local lines, gaps, y, n = {}, {}, spec.text.y1, 0
  while y - 8 >= spec.text.y0 do
    n = n + 1
    lines[n] = { x0 = spec.text.x0, y0 = y - 8, x1 = spec.text.x1, y1 = y }
    local down = n % 6 == 0 and 40 or 14
    if n % 6 == 0 and y - 48 >= spec.text.y0 then gaps[#gaps + 1] = { x0 = spec.text.x0, y0 = y - 40, x1 = spec.text.x1, y1 = y - 8 } end
    y = y - down
  end
  spec.lines = lines
  local ink = S.ink_in(spec, (S.page(spec)), gaps)
  H.check(#gaps > 3 and ink == 0, string.format("%d mm2 of the gaps between paragraphs hold paint", ink))
  -- A reserved box in the margin stays clear of a scaled plant itself, not
  -- only of what the page's clip shows of it.
  for _, layout in ipairs({ "left", "right", "centered", "flank", "title" }) do
    local make = (layout == "flank" or layout == "title") and S.title_page or S.text_page
    local s = make(SLIDE, 12, layout == "flank", 1, layout)
    local r = layout == "title" and { 60, s.height - 30, 110, s.height } or layout == "left" and { 0, 110, 34, 150 }
      or { s.width - 34, 110, s.width, 150 }
    local function inside(reserve)
      local count = 0
      s.reserve = reserve
      -- The main stem runs on past a box; what grows from it does not.
      s.probe = function(px, py, _, tag)
        if tag ~= "stems" and px > r[1] + 2 and px < r[3] - 2 and py > r[2] + 2 and py < r[4] - 2 then count = count + 1 end
      end
      Paint.reset_resources()
      Compose.page(s)
      return count
    end
    local free, kept = inside({}), inside({ r })
    H.check(free > 100 and kept <= 0.1 * free, string.format("%s: %d of %d points stay in a reserved box", layout, kept, free))
  end
  -- flank's foot run is lowered under the text, but its lower edge at the
  -- foot of its sway stays on the paper.
  for _, foot in ipairs({ 4, 5, 6, 7 }) do
    for _, f in ipairs(Frames.of(S.title_page(SLIDE, { 28, 28, foot, 25 }, true, 1, "flank"))) do
      if not f.spec.bare and (f.map or not f.fn) then
        local Tune = require("flora.tune")
        local low = Tune._with(f.map and f.spec.tune or nil, function()
          local run = require("flora.plant").foot_run(require("flora.layout").margins(f.spec), f.spec.width)
          return run.y - run.sway - Tune.plant.root_width / 2
        end)
        H.check(low >= 0, string.format("flank, foot %d mm: the foot run reaches %.1f pt off the paper", foot, -low))
      end
    end
  end
  -- What a scaled plant keeps clear of lies where the page has it: the header
  -- clip, and the piece flank sets under its column.
  for _, layout in ipairs({ "left", "right", "centered" }) do
    local s = S.text_page(SLIDE, 12, true, 1, layout)
    require("flora.tune")._with(s.tune, function()
      for _, f in ipairs(Frames.of(s)) do
        local at = Frames.header_clip_y(f.spec) * f.spec.scale
        H.check(math.abs(at - Frames.header_clip_y(s)) < 0.01, string.format("%s: a scaled plant's header clip lies at %.1f", layout, at))
      end
    end)
  end
  do
    local s = S.title_page(A4, 12, true, 1, "flank")
    for _ = 1, 8 do table.remove(s.lines, 12) end
    local fs = Frames.of(s)
    assert(fs.title, "flank has no piece in a gap between lines")
    local b, c = fs.title[1].box, fs[1].spec.closed[1]
    local x1, y0, y1 = c[3] * fs[1].spec.scale, c[2] * fs[1].spec.scale, c[4] * fs[1].spec.scale
    H.check(math.abs(y0 - b[2]) < 9 and math.abs(y1 - b[4]) < 9 and x1 > b[1],
      string.format("flank keeps clear of %.0f to %.0f, and its piece lies at %.0f to %.0f", y0, y1, b[2], b[4]))
  end
  -- A scaled frame is the page's own, measured in units of k pt: every length
  -- the page's frame has is in it too, over k. A new field of a page's spec is
  -- a length until it is named here. (Title's and flank's frames are cut by the
  -- plant's own lengths too; their blocks are checked below.)
  do
    local Tune = require("flora.tune")
    local plain = { seed = true, page = true }
    local function same(tag, at, own, k)
      for key, v in pairs(at) do
        local name = tag .. "." .. tostring(key)
        if type(v) == "number" and not plain[key] then
          H.check(type(own[key]) == "number" and math.abs(own[key] * k - v) < 1e-6,
            string.format("%s is %s on the page and %s in the plant's units of %.2f", name, v, own[key], k))
        elseif type(v) == "table" and key ~= "tune" and key ~= "ornaments" and key ~= "closed" then
          same(name, v, own[key] or {}, k)
        end
      end
    end
    for _, layout in ipairs({ "left", "right", "centered" }) do
      for _, header in ipairs({ "margin", "body" }) do
        local s = S.text_page(SLIDE, 12, true, 1, layout)
        s.header, s.reserve = header, { { 60, 5, 90, 20 }, { 300, 5, 330, 20 } }
        -- The inset in the tune alone, as settings give it.
        s.top_inset, s.tune.gesture.top_inset = nil, 20
        Tune._with(s.tune, function()
          for _, f in ipairs(Frames.of(s)) do
            local tag = layout .. ", header=" .. header
            H.check(f.spec.scale < 1 and next(f.spec.at_size.reserve) ~= nil, tag .. ": nothing to compare")
            same(tag, f.spec.at_size, f.spec, f.spec.scale)
          end
        end)
      end
    end
  end
  -- An empty foot under 140 pt has no strand wandering into it, whatever the
  -- plant's scale.
  for _, room in ipairs({ 120, 160 }) do
    local s = S.text_page(A4, 12, false, 1, "left")
    while s.lines[#s.lines].y0 < s.text.y0 + room do table.remove(s.lines) end
    local own = Frames.of(s)[1].spec
    local strand = require("flora.layout").excursion(require("flora.rng").new(1), own, { 300, 20 })
    H.check((strand ~= nil) == (room > 140), string.format("an empty foot of %d pt %s a strand", room, strand and "has" or "has not"))
  end
  -- A last line up to 2 pt under the block, on the page, still ends the text:
  -- no strand and no open room over it.
  do
    local Lay = require("flora.layout")
    local s = S.text_page(A4, 12, false, 1, "left")
    local t = s.text
    local function own(y0, y1)
      s.lines = { { x0 = t.x0, x1 = t.x1, y0 = t.y0 + 30, y1 = t.y1 }, { x0 = t.x0, x1 = t.x1, y0 = y0, y1 = y1 } }
      return Frames.of(s)[1].spec
    end
    s.lines = {}
    local f = own(t.y0 - 10, t.y0 - 1.5)
    local g = Lay.region(f)
    H.check(not g:open_at((t.x0 + t.x1) / 2 / f.scale, (t.y0 + 8) / f.scale), "the room over a last line just under the block is open")
    f = own(t.y0 - 1.5, t.y0 + 7)
    f.lines[1].y0 = (t.y0 + 200) / f.scale
    H.check(not Lay.excursion(require("flora.rng").new(1), f, { 300, 20 }), "a strand crosses a last line that ends just under the block")
  end
  -- The first line of a title, or of flank's column, belongs to it up to 2 pt
  -- over the text block, on the page: a plant drawn small sees the same block.
  for _, over in ipairs({ 0.5, 1, 1.5, 2.5 }) do
    local s = S.title_page(SLIDE, 14, false, 1, "title")
    local top = s.text.y1
    s.lines = { { x0 = 120, x1 = 330, y0 = top + over, y1 = top + over + 8 }, { x0 = 140, x1 = 310, y0 = top - 24, y1 = top - 14 } }
    s.title = nil
    local B = Frames.top_block(s)
    for _, f in ipairs(Frames.of(s)) do
      -- The frame is turned: the band over the title is its side margin.
      local y1 = s.height - f.spec.text.x0 * f.spec.scale
      H.check(math.abs(y1 - B.y1) < 0.01, string.format("title: a line %.1f pt over the block: the plant keeps to %.1f, the title ends at %.1f", over, y1, B.y1))
    end
    s = S.title_page(SLIDE, 14, true, 1, "flank")
    for _, l in ipairs(s.lines) do l.x0, l.x1 = s.width / 2 - 110, s.width / 2 + 110 end
    s.lines[1] = { x0 = s.text.x0, x1 = s.text.x1, y0 = top + over, y1 = top + over + 9 }
    local f = Frames.of(s)[1].spec
    local wide, x0 = over < 2, f.text.x0 * (f.scale or 1)
    H.check((x0 < 60) == wide, string.format("flank: a wide line %.1f pt over the block: the plant's margin goes to %.1f", over, x0))
  end
  -- Split is right on odd pages and left on even ones, scaled alike.
  for page, twin in ipairs({ "right", "left" }) do
    local function body(layout)
      local s = S.text_page(SLIDE, 12, true, 1, layout)
      s.page = page
      return (S.page(s)):body()
    end
    H.check(body("split") == body(twin), "split on page " .. page .. " is not " .. twin)
  end
  -- The log is told of a margin too narrow, and of no other.
  for _, layout in ipairs(Frames.order) do
    local make = (layout == "flank" or layout == "title") and S.title_page or S.text_page
    local function told(mm) return Frames.narrow(make(A4, mm, true, 1, layout)) end
    local fitted = ({ left = 1, right = 1, split = 1, centered = 1, surround = 1, flank = 1, title = 1 })[layout]
    H.check(not told(8.1), layout .. ": told of a margin of 8.1 mm")
    H.check((told(7) ~= nil) == (fitted ~= nil), layout .. ": a margin of 7 mm: " .. tostring(told(7)))
    if fitted then H.check(told(7):find("layout=" .. layout, 1, true), told(7)) end
    -- So is a foot under 6 mm, but for a text block down to the paper's.
    local crown = layout == "title"
    local function foot(mm)
      return Frames.low(make(A4, crown and { mm, mm, 20, 20 } or { 20, 20, mm, 20 }, true, 1, layout))
    end
    H.check((foot(4) or ""):find(crown and "beside the title of 4.0 mm" or "foot margin of 4.0 mm", 1, true) ~= nil == (fitted ~= nil),
      layout .. ": a foot of 4 mm: " .. tostring(foot(4)))
    H.check(not told(8) and not foot(6), layout .. ": told of a margin at the limit: " .. tostring(told(8) or foot(6)))
    H.check(not foot(6.1) and (crown or not foot(1.4)), layout .. ": told of a foot of 6.1 mm, or of a text block down to the paper's")
  end
  H.check(not Frames.low(S.theme(true, 25.1)), "told of a presentation theme's slide")
end

-- Surround: each plant keeps to its own side. The first never enters the
-- right margin beside the text, the second never the left one.
do
  local spec = centred(5)
  spec.layout = "surround"
  local t, label = spec.text, nil
  local stray = {}
  spec.on_frame = function(f) label = f.label end
  spec.probe = function(x, y)
    local in_right = x > t.x1 + 12 and y > t.y0 + 12 and y < t.y1 - 12
    local in_left = x < t.x0 - 12 and y > t.y0 + 12 and y < t.y1 - 12
    if (label == "left" and in_right) or (label == "right" and in_left) then
      stray[label] = (stray[label] or 0) + 1
    end
  end
  Paint.reset_resources()
  Compose.page(spec)
  H.check(not stray.left, string.format("left plant strays into the right margin %d times", stray.left or 0))
  H.check(not stray.right, string.format("right plant strays into the left margin %d times", stray.right or 0))
end

-- A wreath frames a short page's text; it does not grow into the empty
-- part of the text block, as the left layout's excursion does.
do
  local spec = centred(3)
  local short = {}
  for _, l in ipairs(spec.lines) do if l.y0 > 560 then short[#short + 1] = l end end
  spec.lines, spec.layout = short, "surround"
  local t, inside = spec.text, 0
  spec.probe = function(x, y)
    if x > t.x0 + 12 and x < t.x1 - 12 and y > t.y0 + 12 and y < 540 then inside = inside + 1 end
  end
  Paint.reset_resources()
  Compose.page(spec)
  H.check(inside == 0, string.format("surround grows %d points into the empty text block", inside))
end

-- A clearing between paragraphs (a gap of more than Layout.CLEARING) is
-- grown into across the text's width; ordinary paragraph breaks are not.
do
  local spec = H.page(3)
  local keep = {}
  for _, l in ipairs(spec.lines) do if l.y1 > 520 or l.y0 < 370 then keep[#keep + 1] = l end end
  spec.lines = keep
  local deep, bad = 0, nil
  spec.probe = function(x, y, r)
    if x > spec.text.x0 + 120 and y > 380 and y < 510 then deep = deep + 1 end
    for _, l in ipairs(spec.lines) do
      if x + r > l.x0 + 1 and x - r < l.x1 - 1 and y + r > l.y0 + 1 and y - r < l.y1 - 1 then bad = bad or string.format("(%.1f, %.1f)", x, y) end
    end
  end
  Paint.reset_resources()
  Compose.page(spec)
  H.check(deep > 500, string.format("only %d points grow into the clearing", deep))
  H.check(not bad, "flora in the clearing lands on text at " .. tostring(bad))
end

-- The upper crown stops below gesture.top_inset; the inset lowers its
-- topmost painted point by the same amount.
do
  local top = H.page(6).height
  local function upper_top(inset)
    local spec = centred(6)
    spec.layout, spec.tune = "surround", { gesture = { top_inset = inset } }
    local label, highest = nil, 0
    spec.on_frame = function(f) label = f.label end
    spec.probe = function(_, y)
      if label == "right" then highest = math.max(highest, y) end
    end
    Paint.reset_resources()
    Compose.page(spec)
    return highest
  end
  local plain, lowered = upper_top(0), upper_top(48)
  H.check(plain > top - 40, string.format("upper crown starts too low without an inset: %.1f", plain))
  H.check(lowered < top - 47.5, string.format("upper crown ignores the inset: %.1f", lowered))
  H.check(math.abs((plain - lowered) - 48) < 2,
    string.format("inset moves the crown by %.1f pt, not 48", plain - lowered))
end

-- Surround in a side margin under 8 mm is drawn, and told of in the log;
-- in a wider one, in a layout not fitted to it or under a pattern it is not.
do
  local function told(x0, layout, pattern)
    return Frames.narrow({ width = 400, height = 300, text = { x0 = x0, y0 = 40, x1 = 360, y1 = 260 }, layout = layout, pattern = pattern })
  end
  H.check((told(22.5, "surround") or ""):find("side margin of 7.9 mm: under 8 mm", 1, true) ~= nil, "a 7.94 mm margin is not told: " .. tostring(told(22.5, "surround")))
  H.check(told(22.8, "surround") == nil and told(20, "right") == nil and told(20, "wreath") == nil and told(20, "surround", "kikko") == nil,
    "a margin wide enough, one the plant does not climb, another layout or a pattern is told of")
  H.check((told(20, nil) or ""):find("layout=left in a side margin of 7.0 mm", 1, true) ~= nil, "the default layout is not told: " .. tostring(told(20, nil)))
end

-- Surround's scales follow its margins without a jump: a foot under 6 mm or
-- a top under 4 mm lets go of the scale by degrees, down to half of that.
do
  local MM = 72 / 25.4
  local function scales(foot, top)
    local fs = Frames.of({ width = 595, height = 842, layout = "surround", seed = 1, lines = {}, reserve = {},
      text = { x0 = 25 * MM, x1 = 595 - 25 * MM, y0 = foot * MM, y1 = 842 - top * MM } })
    return math.abs(fs[1].map[1]), math.abs(fs[2].map[1])
  end
  local l0, r0 = scales(0.1, 0.1)
  for i = 2, 300 do
    local mm = i / 10
    local l, r = scales(mm, mm)
    H.check(math.abs(l - l0) < 0.035 and math.abs(r - r0) < 0.035, string.format("a scale jumps at %.1f mm: %.2f to %.2f, %.2f to %.2f", mm, l0, l, r0, r))
    l0, r0 = l, r
  end
  for _, c in ipairs({ { 3, 2, 1, 1 }, { 6, 4, 0.4, 0.4 }, { 20, 20, 20 * MM / 70, 20 * MM / 70 }, { 30, 30, 1, 1 } }) do
    local l, r = scales(c[1], c[2])
    H.check(math.abs(l - c[3]) < 1e-6 and math.abs(r - c[4]) < 1e-6, string.format("a foot of %d mm and a top of %d give %.2f and %.2f", c[1], c[2], l, r))
  end
end

-- Beside a title that takes the text block's whole width surround has no
-- top, and the log says so: once a document, whoever paints the page.
do
  local function told(right, layout, header, pattern)
    return Frames.topless({ width = 400, height = 300, text = { x0 = 60, y0 = 40, x1 = 360, y1 = 260 }, header = header or "body",
      header_right = right, layout = layout or "surround", pattern = pattern })
  end
  H.check(told(400) ~= nil and told(360) ~= nil, "a title across the page is not told of")
  H.check(told(340) == nil and told(nil) == nil and told(400, "left") == nil and told(400, "surround", nil, "kikko") == nil,
    "a title that leaves room, another layout or a pattern is told of")

  local Flora = require("flora.init")
  local log, tex_was, texio_was, paint = {}, _G.tex, _G.texio, Compose.page
  _G.tex = { sprint = function() end, error = function(m) error(m) end }
  _G.texio = { write_nl = function(_, s) log[#log + 1] = s end }
  Compose.page = function() return { defs = {}, out = {} } end
  Flora.setup("layout=surround, header=body")
  local painted = {}
  for page = 1, 3 do
    Flora.page({ width = "364pt", height = "273pt", text_x0 = "71pt", text_x1 = "336pt", text_y0 = "20pt", text_y1 = "273pt", seed = "3", page = page,
      prepare_spec = function(spec) spec.frametitle, spec.header_right = page > 1, page > 1 and 364 or nil end,
      render_page = function(spec) painted[page] = spec.header_right or 0; return true end })
  end
  -- A narrow side and a low foot are told of apart: a page with the one does
  -- not silence a later page's other, and a page with both tells of both.
  -- Each page's side and foot, pt, and the pages the log names for them.
  local missing_top = log
  for _, c in ipairs({ { { { 71, 10 }, { 20, 30 }, { 20, 10 } }, "foot 1, side 2" }, { { { 71, 30 }, { 20, 10 }, { 20, 10 } }, "side 2, foot 2" } }) do
    log, Flora._told = {}, {}
    for page, sizes in ipairs(c[1]) do
      Flora.page({ width = "364pt", height = "273pt", text_x0 = sizes[1] .. "pt", text_x1 = "293pt", text_y0 = sizes[2] .. "pt", text_y1 = "200pt", seed = "3", page = page,
        render_page = function() return true end })
    end
    local named = {}
    for _, l in ipairs(log) do
      local page, where = l:match("^flora: page (%d+) layout=surround in a (%a+) margin")
      if page then named[#named + 1] = where .. " " .. page end
    end
    H.check(table.concat(named, ", ") == c[2], "the log tells of " .. table.concat(named, ", ") .. ", not of " .. c[2])
  end
  log = missing_top
  _G.tex, _G.texio, Compose.page = tex_was, texio_was, paint
  local n = {}
  for _, l in ipairs(log) do if l:find("without its top", 1, true) then n[#n + 1] = l end end
  H.check(painted[1] == 0 and painted[3] == 364, "the log's pages have other titles than asked")
  H.check(#n == 1 and n[1]:find("flora: page 2 ", 1, true) == 1, "the missing top is not told of once, on its first page: " .. table.concat(n, "; "))
end

-- gesture.header_clip clips margin-mode plants at the running head, and
-- title furniture follows the clip.
do
  local spec = H.page(11)
  spec.backend, spec.header, spec.frametitle = "pdf", "margin", true
  spec.tune = { gesture = { header_clip = 1 } }
  Paint.reset_resources()
  local pt = Compose.page(spec)
  H.check(pt.header_clip == spec.header_y, "header_clip did not record the boundary")
  H.check(pt:body():match("^q 0%.00 0%.00 m") ~= nil,
    "the header clip is not the first paint operation")

  spec.layout = "title"
  spec.title = { x0 = 170, x1 = 425, y0 = 530, y1 = 600 }
  spec.tune.gesture.top_inset = 48
  spec.reserve = {{0,0,10,10},{5,5,15,15}}
  local Title = require("flora.orn_title")
  local paint = Title.paint
  local depth
  Title.paint = function(p, ...)
    depth = p.clips
    return paint(p, ...)
  end
  Paint.reset_resources()
  local st = Compose.page(spec)
  Title.paint = paint
  H.check(st.header_clip == spec.header_y and st.title ~= nil,
    "the title-furniture path did not run under the header clip")
  H.check(depth == 3 and st.clips == 0,
    "title furniture lost page/reserve protection or retained the margin header clip")

  spec.tune = { gesture = { header_clip = 0 } }
  Paint.reset_resources()
  H.check(Compose.page(spec).header_clip == nil,
    "header_clip clipped without the setting")
end

-- Split follows page parity: odd pages are mirrored, even ones are not.
do
  local s = H.page(1)
  s.layout = "split"
  s.page = 3
  H.check(Frames.of(s)[1].map ~= nil, "split on an odd page is not mirrored")
  s.page = 4
  H.check(Frames.of(s)[1].map == nil, "split on an even page is mirrored")
end

-- Frame maps invert exactly, and boxes keep their size through a frame.
do
  for _, m in ipairs({ { -1, 0, 0, 1, W, 0 }, { 0, -1, 1, 0, 0, 841.89 }, { -1, 0, 0, -1, W, 841.89 } }) do
    local inv = Frames.invert(m)
    local x, y = Frames.apply(inv, Frames.apply(m, 123.4, 567.8))
    H.check(math.abs(x - 123.4) < 1e-9 and math.abs(y - 567.8) < 1e-9, "frame map does not round-trip")
  end
  local s = centred(1)
  s.layout = "title"
  s.title = { x0 = 170, x1 = 425, y0 = 530, y1 = 600 }
  local f = Frames.of(s)[1]
  local tx = f.spec.text
  H.check(math.abs((tx.x1 - tx.x0) - 70) < 1e-6, "title block's height is not the frame's text width")
  H.check(f.spec.text.y1 <= f.spec.height, "title frame's text runs past the frame")
end

-- The title block: lines between two marks, or the top block by default.
do
  local lines = {
    { x0 = 200, x1 = 400, y0 = 600, y1 = 630 },
    { x0 = 250, x1 = 350, y0 = 570, y1 = 585 },
    { x0 = 120, x1 = 470, y0 = 400, y1 = 410 },
  }
  local B = Frames.between(lines, 640, 560)
  H.check(B and B.x0 == 200 and B.x1 == 400 and B.y0 == 570 and B.y1 == 630, "between misses the title lines")
  H.check(Frames.between(lines, 300, 200) == nil, "between found lines outside its range")
  local top = Frames.top_block({ text = { x0 = 120, y0 = 100, x1 = 470, y1 = 700 }, lines = lines })
  H.check(top.y0 == 570 and top.x0 == 200, "top block runs past the gap below the title")
end

-- Settings: keys are checked, nested values keep their braces' contents.
do
  local t = Settings.parse("layout=surround, seed = 12")
  H.check(t.layout == "surround" and t.seed == "12", "settings did not parse")
  local list = Settings.parse_list("a=1, mix={b=2, c=3}, d")
  H.check(#list == 3 and list[2][2] == "b=2, c=3" and list[3][2] == nil, "nested list split wrongly")
  for _, bad in ipairs({ "layout=diagonal", "colour=blue", "seed=", "layout", "mix={a=1" }) do
    H.check(not pcall(Settings.parse, bad), "accepted bad settings \"" .. bad .. "\"")
  end
  local m = Settings.merge({ layout = "left", mix = { a = 1, b = 2 } }, { mix = { b = 5 } })
  H.check(m.layout == "left" and m.mix.a == 1 and m.mix.b == 5, "merge lost or kept the wrong values")
end

-- A whole plant keeps a scaled one's distance to the paper where its room is
-- only just enough, and is let go of it by 1.4 times that room: at the side
-- and at the foot, whose full height is 15 mm for left and 25 for surround.
-- A foot too low to count takes no part.
do
  local S = dofile("tests/surround_page.lua")
  local Layout = require("flora.layout")
  local function first(layout, margins)
    local spec = layout == "surround" and S.spec(S.PAPERS[3], margins, false, 1) or S.text_page(S.PAPERS[3], margins, false, 1, layout)
    return Frames.of(spec)[1].spec
  end
  for _, c in ipairs({
    { "left", { 24.7, 25, 30, 25 }, 0 }, { "left", { 29.6, 25, 30, 25 }, 0.5 }, { "left", { 35, 25, 30, 25 }, 1 },
    { "left", { 50, 25, 15, 25 }, 0 }, { "left", { 50, 25, 18, 25 }, 0.5 }, { "left", { 50, 25, 21.1, 25 }, 1 },
    { "left", { 50, 25, 2.9, 25 }, 0 }, { "left", { 50, 25, 1.4, 25 }, 1 }, { "left", { 50, 25, 0, 25 }, 1 },
    { "surround", { 50, 50, 25, 25 }, 0 }, { "surround", { 50, 50, 29.6, 25 }, 0.5 }, { "surround", { 50, 50, 35, 25 }, 1 },
  }) do
    local s = first(c[1], c[2])
    local m = Layout.margins(s)
    local tag = string.format("%s in %g mm over a foot of %g", c[1], c[2][1], c[2][3])
    H.check(math.abs((s.stem_free or -1) - c[3]) < 0.02, string.format("%s: its stem is let go by %.2f, not %.1f", tag, s.stem_free or -1, c[3]))
    if s.stem_free == 1 then H.check(m.y0 == (s.edge or 16) + 4 and m.paper_pad == 3, tag .. ": a stem let go is not held by the paper alone") end
  end
  -- The top run beside a title lies as high whatever holds the stem.
  local at
  for _, right in ipairs({ 24, 24.8, 27, 30, 33, 40 }) do
    local spec = S.spec(S.PAPERS[1], { 25, right, 15, 16 }, true, 1)
    -- A running head just over the block, and no inset to cap the run.
    spec.header_y, spec.running_head = spec.text.y1 + 6, true
    spec.tune = { gesture = { header_clip = 1, header_gap = 4, top_inset = 0 } }
    local y = require("flora.tune")._with(spec.tune, function()
      local f = Frames.of(spec)[2]
      return select(2, Frames.apply(f.map, 0, Layout.margins(f.spec).y0 + 6))
    end)
    at = at or y
    H.check(math.abs(y - at) < 0.2, string.format("surround's top beside a title: %.1f pt up in a right margin of %g mm, %.1f in 24", y, right, at))
  end
end

H.done("layout")
