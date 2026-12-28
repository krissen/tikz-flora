-- Pages of layout=surround and what they measure, for
-- tests/surround_suite.lua and tools/frame_flora.lua.
--
--   M.spec(paper, margins, titled, seed)  a page of PAPERS with `margins`
--       (mm: one number, or left, right, foot, top)
--   M.theme(titled, right)  a slide of a presentation theme
--   M.page(spec)     paints it: the painter, and how the main stems lie
--   M.stems(make)    how the main stems lie alone, without painting it
--   M.ink(spec, pt)  where its paint lies: in the text, and along the top
--   M.text_page(paper, margins, titled, seed, layout)  a page set full of
--       lines, for the layouts that grow in a margin
--   M.title_page(paper, margins, full, seed, layout, place, bare)  a title
--       page's few lines, for the layouts made for one
--   M.title_line(paper, width, over, seed, shift)  a title of one line alone
--   M.ink_in(spec, pt, boxes)  how much of its paint lies in the boxes
--   M.off_paper(spec, pt)  how far its paint runs past the paper's edge
--   M.leafy(spec, pt, ov, mw)  how much paint the barest stretch of a ring has

package.path = "./lua/?.lua;" .. package.path
local Compose = require("flora.compose")
local Frames = require("flora.frames")
local Paint = require("flora.paint")
local Plant = require("flora.plant")
local G = require("flora.geom")
local Flora = dofile("tests/perimeter_flora.lua")

local M = {}
local MM = 72 / 25.4
M.PAPERS = Flora.PAPERS

function M.spec(paper, margins, titled, seed)
  local m = type(margins) == "table" and margins or { margins, margins, margins, margins }
  local spec = Flora.spec(12, paper, titled, "light", seed, false, m)
  spec.layout = "surround"
  -- The title's box is the page's first line, and its end the head's.
  if titled then spec.header_right = spec.lines[1].x1 end
  return spec
end

-- A 16:9 slide of a presentation theme, titled or not, as its class and
-- theme measure it: margins of 25 and `right` mm, the text block down to the
-- paper's foot, the title in a box of its own at its top.
function M.theme(titled, right)
  local spec = M.spec(M.PAPERS[1], { 25.1, right, 1.4, 5.63 }, titled, 11)
  local t = spec.text
  -- The inset in the tune alone, as settings give it.
  spec.header, spec.top_inset, spec.reserve = "margin", nil, {}
  spec.lines = { { x0 = t.x0, y0 = t.y1 - 137, x1 = t.x0 + 210, y1 = t.y1 - 128 }, { x0 = t.x0, y0 = t.y1 - 151, x1 = t.x0 + 170, y1 = t.y1 - 142 } }
  if titled then
    table.insert(spec.lines, 1, { x0 = t.x0, y0 = t.y1 - 41, x1 = t.x0 + 101, y1 = t.y1 - 28 })
    spec.frametitle_height, spec.header_right = 52, t.x0 + 101
  end
  spec.tune = { plant = { root = 0.78, root_width = 2.2, tip_width = 1.2, stem_brush = 0.5, end_taper = 0.06, fork_ratio = 0.8 },
    gesture = { edge = 0.10, top_inset = 20, header_clip = 1, header_gap = 12 }, compose = { hero_shift = 21 } }
  return spec
end

local function box_page(paper, m, seed, layout)
  local W, PH = paper[2] * MM, paper[3] * MM
  if type(m) ~= "table" then m = { m, m, m, m } end
  return { width = W, height = PH, seed = seed, page = 1, layout = layout, ornaments = {}, reserve = {}, lines = {},
    text = { x0 = m[1] * MM, y0 = m[3] * MM, x1 = W - m[2] * MM, y1 = PH - m[4] * MM } }
end

-- Lines across the block from `y` down, so no room is left inside it.
local function fill(spec, y)
  local t = spec.text
  while y - 8 >= t.y0 do
    spec.lines[#spec.lines + 1] = { x0 = t.x0, y0 = y - 8, x1 = t.x1, y1 = y }
    y = y - 14
  end
end

function M.text_page(paper, margins, titled, seed, layout)
  local spec = box_page(paper, margins, seed, layout)
  local t = spec.text
  if titled then
    -- A slide's frame title, 140 pt long, under the theme's inset and clip.
    spec.lines[1] = { x0 = t.x0, y0 = t.y1 - 16, x1 = t.x0 + 140, y1 = t.y1 }
    spec.header, spec.frametitle, spec.frametitle_height = "margin", true, 24
    spec.header_y, spec.header_right, spec.body_top, spec.top_inset = t.y1, t.x0 + 140, t.y1 - 24, 20
    spec.tune = { gesture = { header_clip = 1, header_gap = 12 } }
  else
    spec.header_y = t.y1 + 8
  end
  fill(spec, titled and t.y1 - 24 or t.y1)
  return spec
end

-- `full` sets the lines as wide as the block, or that share of it; else they
-- are centred, 0.45 of the page wide. A title over the text for layout=title,
-- a column down the page for flank, and a title in the page's middle over one
-- line at its foot for the others: there `place`, "high" or "low", moves the
-- title to the block's end, and `bare` leaves out the line.
function M.title_page(paper, margins, full, seed, layout, place, bare)
  local spec = box_page(paper, margins, seed, layout)
  local t, c = spec.text, spec.width / 2
  local half = full and (t.x1 - t.x0) / 2 * (tonumber(full) or 1) or 0.225 * spec.width
  local function line(y, h, w) spec.lines[#spec.lines + 1] = { x0 = c - w, y0 = y - h, x1 = c + w, y1 = y } end
  if layout == "title" then
    line(t.y1, 18, half); line(t.y1 - 24, 12, half * 0.7)
    spec.title = { x0 = c - half, y0 = t.y1 - 36, x1 = c + half, y1 = t.y1 }
    fill(spec, t.y1 - 66)
  elseif layout == "flank" then
    local y, i = t.y1, 0
    while y - 10 >= t.y0 do
      i = i + 1
      line(y, 10, half * (i % 3 == 0 and 0.7 or 1))
      y = y - 24
    end
    -- The last one rests on the block's foot, right over the plants' own.
    local last = spec.lines[i]
    last.x0, last.x1, last.y0, last.y1 = c - half, c + half, t.y0, t.y0 + 10
  else
    local m = place == "high" and t.y1 or place == "low" and t.y0 + 54 + (bare and 0 or 23) or (t.y0 + t.y1) / 2 + 24
    line(m, 18, half); line(m - 26, 12, half * 0.7); line(m - 44, 10, half * 0.5)
    spec.title = { x0 = c - half, y0 = m - 54, x1 = c + half, y1 = m }
    if not bare then line(t.y0 + 9, 9, 40) end
  end
  return spec
end

-- layout=title over a title of one line, `width` pt wide, on a page with
-- margins of 25 mm: `over` mm under the paper's top, or in the page's middle
-- ("mid"), and `shift` pt right of its centre line.
function M.title_line(paper, width, over, seed, shift)
  local spec = box_page(paper, 25, seed, "title")
  local c, y = spec.width / 2 + (shift or 0), over == "mid" and spec.height / 2 + 9 or spec.height - over * MM
  local line = { x0 = c - width / 2, y0 = y - 18, x1 = c + width / 2, y1 = y }
  spec.lines, spec.title, spec.text.y1 = { line }, line, math.max(spec.text.y1, y)
  return spec
end

-- The page's top inset, pt, from the spec or its tune.
function M.inset(spec)
  return spec.top_inset or spec.tune and spec.tune.gesture and spec.tune.gesture.top_inset or 0
end

-- Paints `spec` and returns the painter and how close the page's main stems
-- come to the paper on the sides and along the foot or top, and how far
-- into the text block they reach (0: not at all): { side, foot, text }, in
-- pt on the paper; and `missed`, how many main stems were steered past
-- their hero (plant.lua's steer), by how many pt at most; and `turn`, the
-- sharpest corner between two steps of a stem, degrees, but for the last
-- UNSEEN pt, whose tiny steps turn under the bloom. With `only`, plant
-- `only` alone is laid and nothing painted: the painter is nil, and `plants`
-- how many the page has.
local LAID, UNSEEN = {}, 3
local function page(spec, only)
  local main, on_frame = Plant.main, spec.on_frame
  local W, H = spec.width, spec.height
  local t = { x0 = spec.text.x0, y0 = spec.text.y0, x1 = spec.text.x1, y1 = spec.text.y1 }
  local frame
  local r = { side = math.huge, foot = math.huge, text = 0, missed = 0, past = 0, turn = 0 }
  local pursue, tip, high = G.pursue, nil, nil
  spec.on_frame = function(f) frame = f end
  rawset(Plant, "main", function(...)
    G.pursue = function(...)
      local pts, a = pursue(...)
      -- Read now, and copied: plant.main goes on to join the stem to its
      -- cap, and its limits move the points themselves.
      tip, high = { pts[#pts][1], pts[#pts][2] }, 0
      for _, q in ipairs(pts) do high = math.max(high, q[2]) end
      return pts, a
    end
    local ok, st, corner, cap = pcall(main, ...)
    G.pursue = pursue
    if not ok then error(st, 0) end
    if G.dist(tip, cap) >= 14 then
      r.missed, r.past = r.missed + 1, math.max(r.past, high - cap[2])
    end
    -- The page itself (layout=left) has no map; an oval's is a function.
    local m = frame and frame.map
    local fn = frame and frame.fn or function(x, y) return x, y end
    for i = 3, #st.pts do
      local a, b, c = st.pts[i - 2], st.pts[i - 1], st.pts[i]
      local d = math.deg(math.atan(c[2] - b[2], c[1] - b[1]) - math.atan(b[2] - a[2], b[1] - a[1]))
      d = math.abs((d + 180) % 360 - 180)
      if st.len - st.cum[i - 1] > UNSEEN then r.turn = math.max(r.turn, d) end
    end
    for i, q in ipairs(st.pts) do
      local x, y = fn(q[1], q[2])
      local w = Plant.width_at(st, st.cum[i]) / 2 * (m and math.abs(m[1] + m[2]) or 1)
      local dx, dy = math.min(x, W - x) - w, math.min(y, H - y) - w
      if dx < dy then r.side = math.min(r.side, dx) else r.foot = math.min(r.foot, dy) end
      r.text = math.max(r.text, math.min(x - t.x0, t.x1 - x, y - t.y0, t.y1 - y) + w)
    end
    if only then error(LAID, 0) end
    return st, corner, cap
  end)
  local of = Frames.of
  if only then
    rawset(Frames, "of", function(...)
      local fs = of(...)
      r.plants = #fs
      return { fs[only], dropped = fs.dropped, clip_y = fs.clip_y }
    end)
  end
  Paint.reset_resources()
  local ok, pt = pcall(Compose.page, spec)
  rawset(Plant, "main", main)
  rawset(Frames, "of", of)
  spec.on_frame = on_frame
  if not ok and pt == LAID then return nil, r end
  if not ok then error(pt, 0) end
  return pt, r
end

function M.page(spec)
  local pt, r = page(spec)
  return assert(pt), r
end

-- What M.page tells of the main stems of the page make() gives, a new one
-- for each of its plants.
function M.stems(make)
  local r, i = nil, 0
  repeat
    i = i + 1
    local _, one = page(make(), i)
    if not r then r = one else
      r.side, r.foot, r.text = math.min(r.side, one.side), math.min(r.foot, one.foot), math.max(r.text, one.text)
      r.missed, r.past, r.turn = r.missed + one.missed, math.max(r.past, one.past), math.max(r.turn, one.turn)
    end
  until i >= r.plants
  return r
end

-- How far a main stem may move, pt, where a plant stops being scaled: its
-- side and its foot or top as the margins pass 25 mm, and its foot as the
-- foot's margin alone passes a height the scale turns on. Measured over
-- three seeds: 3.8 and 4.5 at most, and 3.0 (12 to 20 before the limits were
-- eased). A stem's side may move by more at any margin, where it takes
-- another bend to its bloom (plant.lua's steer), so only these are held.
local MOVE, MOVE_FOOT = 5, 4
local AT = { 24.6, 24.8 }
local FEET = { { 2.9, 3.1 }, { 14.8, 15 }, { 21, 21.2 } }
-- Margins in which a plant is drawn whole.
local WHOLE = { 25, 26, 27, 28, 29, 30, 31, 32, 34, 37, 40 }

-- The sharpest corner a main stem may have, degrees (56 in a sweep of sides
-- by feet, tools/frame_flora.lua's edge-corners).
M.TURN = 60
-- Margins (left, right, foot, top, mm) in which the text's limit once threw a
-- stem's foot run aside, or a stem that came up under the text: it folded by
-- 90 to 180 degrees.
local FOLDED = { { 28, 28, 9, 25 }, { 28, 28, 10, 25 }, { 28, 28, 11, 25 }, { 28, 28, 12, 25 }, { 20, 20, 5, 25 }, { 20, 20, 7.6, 25 },
  { 12, 12, 4, 25 }, { 8, 8, 32, 25 }, { 8, 8, 34, 25 }, { 30, 30, 25, 3.8 }, { 30, 30, 25, 4.2 } }

-- Checks with H, on the pages make(margins, seed) gives, that no main stem
-- folds in those margins.
function M.unfolded(H, tag, make)
  for _, m in ipairs(FOLDED) do
    for seed = 1, 3 do
      local turn = M.stems(function() return make(m, seed) end).turn
      H.check(turn <= M.TURN, string.format("%s, %g mm over a foot of %g, top %g, seed %d: a main stem turns %.0f degrees at once", tag, m[1], m[3], m[4], seed, turn))
    end
  end
end

-- Checks with H, on the pages make(margins, seed) gives, that the main stems
-- do not jump where a plant stops being scaled, keep on the paper in wider
-- margins and reach their blooms. `feet`: also as the foot alone grows.
function M.eased(H, tag, make, feet)
  for seed = 1, 3 do
    local function at(m) return M.stems(function() return make(m, seed) end) end
    local function moved(a, b, k) return math.abs(a[k] - b[k]) end
    local a, b = at(AT[1]), at(AT[2])
    for _, k in ipairs({ "side", "foot" }) do
      -- A stem that nears no side (or no foot) at all has nothing to move.
      local by = a[k] < math.huge and b[k] < math.huge and moved(a, b, k) or 0
      H.check(by <= MOVE, string.format("%s, seed %d: from %g to %g mm a main stem's %s moves %.1f pt", tag, seed, AT[1], AT[2], k, by))
    end
    for _, f in ipairs(feet and FEET or {}) do
      local by = moved(at({ 50, 50, f[1], 25 }), at({ 50, 50, f[2], 25 }), "foot")
      H.check(by <= MOVE_FOOT, string.format("%s, seed %d: over a foot from %g to %g mm a main stem moves %.1f pt", tag, seed, f[1], f[2], by))
    end
    for _, mm in ipairs(WHOLE) do
      local r = at(mm)
      H.check(math.min(r.side, r.foot) >= 0, string.format("%s, %d mm, seed %d: a main stem runs %.1f pt off the paper", tag, mm, seed, -math.min(r.side, r.foot)))
      H.check(r.missed == 0, string.format("%s, %d mm, seed %d: %d main stems miss their bloom", tag, mm, seed, r.missed))
    end
  end
end

-- Calls fn(x, y, from) with each path end of `pt`, a page of `spec` as M.page
-- left it, that shows, the page's own clips applied; `from` is where the
-- upper plant's foot may start. `past` tells of what lies off the paper too.
local function shown(spec, pt, fn, past)
  local W, H = spec.width, spec.height
  local ceil = math.min(H - M.inset(spec), pt.header_clip or H)
  local cut = {}
  for _, r in ipairs(spec.reserve or {}) do cut[#cut + 1] = r end
  local from = 0
  for _, f in ipairs(pt.frames or {}) do
    local s = f.spec
    if s.clip_x1 then
      local ax, ay = Frames.apply(f.map, s.clip_x1, 0)
      local bx, by = Frames.apply(f.map, s.width, s.clip_y1)
      cut[#cut + 1] = { math.min(ax, bx), math.min(ay, by), math.max(ax, bx), math.max(ay, by) }
      from = math.max(ax, bx)
    end
  end
  local function point(x, y)
    if not past and (x < 0 or x > W or y < 0 or y > ceil) then return end
    for _, r in ipairs(cut) do if x > r[1] and x < r[3] and y > r[2] and y < r[4] then return end end
    fn(x, y, from)
  end
  -- What is painted inside a shape's own clip (a shading's box) shows no
  -- further out than the clip's path, which counts in its place. A clip as
  -- wide as half the page is the page's or a plant's.
  local open, shapes = {}, 0
  for _, chunk in ipairs(pt.out) do
    if chunk:find("W n", 1, true) then
      local x0, x1 = math.huge, -math.huge
      Flora.each_point(chunk, function(x) x0, x1 = math.min(x0, x), math.max(x1, x) end)
      local shape = x1 - x0 < W / 2
      if shape and shapes == 0 then Flora.each_point(chunk, point) end
      open[#open + 1], shapes = shape, shapes + (shape and 1 or 0)
    elseif chunk:find("^q /%S+ gs$") then  -- a transparency group
      open[#open + 1] = false
    elseif chunk == "Q" then
      if table.remove(open) then shapes = shapes - 1 end
    elseif shapes == 0 then
      Flora.each_point(chunk, point)
    end
  end
  assert(#open == 0, "a clip is left open")
  return from
end

-- Counts the squares of 1 mm in `boxes` ({x0, y0, x1, y1} by name) that the
-- points given lie in: a function of a point, and one that tells the count.
local function counter(boxes)
  local cells, n = {}, 0
  return function(x, y)
    for _, b in ipairs(boxes) do
      if x > b.x0 and x < b.x1 and y > b.y0 and y < b.y1 then
        local key = math.floor(x / MM) * 1000 + math.floor(y / MM)
        if not cells[key] then cells[key], n = true, n + 1 end
        return
      end
    end
  end, function() return n end
end

function M.ink_in(spec, pt, boxes)
  local count, counted = counter(boxes)
  shown(spec, pt, count)
  return counted()
end

-- How far, in pt, the paint of `pt`, a page of `spec` as M.page left it,
-- runs past the paper's edge; under 0 where it all keeps inside.
function M.off_paper(spec, pt)
  local far = -math.huge
  shown(spec, pt, function(x, y) far = math.max(far, -x, x - spec.width, -y, y - spec.height) end, true)
  return far
end

-- The least paint, in every eighth path end, a twenty-fourth of oval or ring
-- `ov` has on its band, `mw` wide at full scale; its head and foot, open or under a
-- piece, are left out.
function M.leafy(spec, pt, ov, mw)
  local at, n, seen = {}, {}, 0
  for i = 0, 119 do
    local s = (i + 0.5) / 120 * ov.len
    local x, y, _, _, k = ov:point(ov:theta(s))
    at[#at + 1] = { x, y, (0.6 * mw * (k or 1)) ^ 2, math.floor(i / 5) }
  end
  for i = 0, 23 do n[i] = 0 end
  shown(spec, pt, function(x, y)
    seen = seen + 1
    if seen % 8 > 0 then return end
    local best, part = math.huge, 0
    for _, a in ipairs(at) do
      local d = ((x - a[1]) ^ 2 + (y - a[2]) ^ 2) / a[3]
      if d < best then best, part = d, a[4] end
    end
    if best < 1 then n[part] = n[part] + 1 end
  end)
  local least = math.huge
  for i = 0, 23 do
    if i % 12 > 1 and i % 12 < 10 then least = math.min(least, n[i]) end
  end
  return least
end

-- Where the paint of `pt`, a page of `spec` as M.page left it, shows, read
-- from the ends of its paths, the page's own clips applied: `text`, how many
-- squares of 1 mm in the text block hold any; and `top`, the share of the
-- band over the block that does, in stretches of 5 mm from where the upper
-- plant's foot may start (nil where a title leaves none). `block`, when
-- given, stands in for the text block.
function M.ink(spec, pt, block)
  local t = block or spec.text
  local stretch, top = {}, 0
  local count, counted = counter({ t })
  local from = shown(spec, pt, function(x, y, from)
    count(x, y)
    if y >= t.y1 and x > from and x < t.x1 then
      local i = math.floor((x - from) / (5 * MM))
      if not stretch[i] then stretch[i], top = true, top + 1 end
    end
  end)
  local n = math.ceil((t.x1 - from) / (5 * MM))
  return { text = counted(), top = n > 0 and top / n or nil }
end

return M
