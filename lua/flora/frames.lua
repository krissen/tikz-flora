-- Page layouts as frames. compose.lua always grows one plant in a left
-- margin; a layout places one or more such plants on the page by giving
-- each its own frame: a local page whose left margin is the band the plant
-- should fill, and a map from that local page back to the paper.
--
--   left      the outer left margin (the default; the page's own spec)
--   right     the left layout mirrored into the right margin
--   centered  two plants, one in each side margin, on separate seeds
--   split     right on odd pages, left on even ones (two-sided documents)
--   title     two plants crowning a title block, rooted beside it and
--             arching over it to meet at the top centre
--   surround  a wreath: one plant up the left margin and along the foot,
--             another, turned half a circle, down the right and along the top
--   flank     two plants up the sides of a title page, round its contents,
--             their roots meeting at the foot round a centre piece
--   wreath    an open oval garland round the title: two plants laid along
--             an oval (oval.lua), rooted at its foot, meeting at its top
--   bouquet   one upright bouquet behind the title, as two plants that hug
--             its centre line, each title line on a ribbon (orn_ribbon.lua)
--   scrollwork  a gilt scroll frame on an oval round the title
--             (orn_scrollwork.lua), with lighter plants twined over it
--
-- A map is an affine matrix {a, b, c, d, e, f}: page = (a x + c y + e,
-- b x + d y + f). The affine layouts turn by quarter circles or mirrors, so
-- boxes stay axis-aligned in every frame. A curved frame (the wreath's)
-- carries its map as functions instead: `fn` to the page, `inv` back.

local G = require("flora.geom")
local Tune = require("flora.tune")
local Title = require("flora.orn_title")
local Oval = require("flora.oval")
local Ribbon = require("flora.orn_ribbon")
local Scrollwork = require("flora.orn_scrollwork")
local Loop = require("flora.loop")

local Band = require("flora.band")

local M = {}

M.order = { "left", "right", "centered", "split", "title", "surround", Band.LAYOUT, "flank", "wreath", "bouquet", "scrollwork" }
M.layouts = {}
for _, k in ipairs(M.order) do M.layouts[k] = true end

-- What each layout does, for the guide (catalog.lua).
M.about = {
  left = "The left margin. The default.",
  right = "The right margin.",
  centered = "Both side margins, with a different plant on each side.",
  split = "The outer margin of a two-sided document: on the right of odd pages and the left of even ones.",
  title = "A crown over a title. Wrap the title in the floratitle environment; without it the first block of lines on the page is crowned.",
  surround = "A wreath round the text block, for title pages and contents.",
  [Band.LAYOUT] = "A band round the paper's edge, the same width on all four sides (" .. Band.WIDTH .. "), clear of the whole text block: of a pattern, or of flora as one vine round all four sides (" .. Band.FLORA .. ").",
  flank = "A title page: a plant up each side of its contents, their roots meeting at the foot round a crest.",
  wreath = "A title page: an open oval garland round the title, tied at its foot.",
  bouquet = "A title page: one upright bouquet tied with a bow, behind the title, each title line on a ribbon.",
  scrollwork = "A title page: an oval gilt scroll frame round the title, with a crest at its head and the flora twined over it.",
}

-- The layouts whose frames follow the page's measured lines: the title
-- block a crown, an oval or a bouquet is laid round (top_block), the
-- column flank's plants stand beside, and the lines a bouquet or an oval
-- stops short of. The other layouts' frames depend on the text block only,
-- save surround's where its lines tell of a running head (lines_tell).
M.follow_lines = { title = true, flank = true, wreath = true, bouquet = true, scrollwork = true }

-- Whether surround asks spec's lines for a running head (has_head): the
-- header clip is on, and the page does not say.
local function lines_tell(spec)
  return spec.running_head == nil and M.header_clip_y(spec) ~= nil and not (spec.header == "body" and spec.body_top)
end

-- Whether spec's frames follow its measured lines (M.follow_lines), under
-- the page's own tune.
function M.follows_lines(spec)
  if spec.layout == "surround" then return lines_tell(spec) end
  return M.follow_lines[spec.layout or "left"] == true
end

-- Apply matrix m to (x, y).
function M.apply(m, x, y)
  return m[1] * x + m[3] * y + m[5], m[2] * x + m[4] * y + m[6]
end

-- Matrix m as a function of x and y. Every point painted goes through it.
local function mapping(m)
  local a, b, c, d, e, f = m[1], m[2], m[3], m[4], m[5], m[6]
  return function(x, y) return a * x + c * y + e, b * x + d * y + f end
end

function M.invert(m)
  local det = m[1] * m[4] - m[2] * m[3]
  assert(math.abs(det) > 1e-9, "frame map is singular")
  local a, b, c, d = m[4] / det, -m[2] / det, -m[3] / det, m[1] / det
  return { a, b, c, d, -(a * m[5] + c * m[6]), -(b * m[5] + d * m[6]) }
end

-- Box {x0, y0, x1, y1} (as a table with those keys) under matrix m.
local function map_box(m, bx)
  local ax, ay = M.apply(m, bx.x0, bx.y0)
  local bx2, by2 = M.apply(m, bx.x1, bx.y1)
  return { x0 = math.min(ax, bx2), y0 = math.min(ay, by2), x1 = math.max(ax, bx2), y1 = math.max(ay, by2) }
end

local function clip(bx, w, h)
  local c = { x0 = math.max(0, bx.x0), y0 = math.max(0, bx.y0), x1 = math.min(w, bx.x1), y1 = math.min(h, bx.y1) }
  if c.x1 <= c.x0 or c.y1 <= c.y0 then return nil end
  return c
end

-- Page lines as an affine frame of size w x h carries them: under the
-- inverse map `inv`, cut to the frame, those outside it dropped.
function M.carry_lines(lines, inv, w, h)
  local out = {}
  for _, l in ipairs(lines) do
    local c = clip(map_box(inv, l), w, h)
    if c then out[#out + 1] = c end
  end
  return out
end

local function reservations(spec, transform)
  local out = {}
  for _, r in ipairs(spec.reserve or {}) do
    local b = transform({ x0 = r[1], y0 = r[2], x1 = r[3], y1 = r[4] })
    if b then out[#out + 1] = { b.x0, b.y0, b.x1, b.y1 } end
  end
  return out
end

-- A frame of size w x h whose map to the page is `m`. The page's text block
-- (or `block`, a page box standing in for it) and its measured lines are
-- carried into the frame; lines outside the frame are dropped. Nil when the
-- block misses the frame: a plant is laid out round its text block, so a
-- frame without one has no plant to grow (M.of drops it).
local function frame(spec, m, w, h, opts)
  opts = opts or {}
  local inv = M.invert(m)
  local text = clip(map_box(inv, opts.block or spec.text), w, h)
  if not text then return nil end
  local lines = spec.lines and M.carry_lines(spec.lines, inv, w, h)
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  s.width, s.height, s.text, s.lines = w, h, text, lines
  s.reserve = reservations(spec, function(b) return clip(map_box(inv, b), w, h) end)
  if opts.header or ((Tune.gesture.header_clip or 0) > 0 and m[4] == 1) then
    s.header_y = spec.header_y
  else
    s.header_y = nil
  end
  -- Vertical header limits survive a horizontal mirror; a frame that turns
  -- the y axis must use its own coordinates instead.
  if m[4] == 1 then
    s.header = spec.header
    s.header_y = s.header_y and s.header_y - m[6]
    s.body_top = spec.body_top and spec.body_top - m[6]
    local inset = spec.top_inset or Tune.gesture.top_inset or 0
    s.top_inset = math.max(0, h - (spec.height - inset - m[6]))
  else
    s.header, s.body_top, s.top_inset = spec.header and "margin", nil, 0
  end
  s.closed = opts.closed
  -- A wreath or a crown frames the text; it does not grow into it.
  s.frame_only = opts.frame_only
  s.layout = nil
  if opts.seed then s.seed = opts.seed end
  return { spec = s, map = m, fn = mapping(m), label = opts.label }
end

-- The frame box round page box `bx` under a curved frame's inverse map,
-- sampled every 4 pt along the box's edges; nil when it misses the frame.
local function inv_box(inv, bx, w, h)
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  local function add(px, py)
    local x, y = inv(px, py)
    x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
  end
  local nx = math.max(1, math.ceil((bx.x1 - bx.x0) / 4))
  local ny = math.max(1, math.ceil((bx.y1 - bx.y0) / 4))
  for i = 0, nx do
    local x = bx.x0 + (bx.x1 - bx.x0) * i / nx
    add(x, bx.y0)
    add(x, bx.y1)
  end
  for j = 1, ny - 1 do
    local y = bx.y0 + (bx.y1 - bx.y0) * j / ny
    add(bx.x0, y)
    add(bx.x1, y)
  end
  return clip({ x0 = x0, y0 = y0, x1 = x1, y1 = y1 }, w, h)
end

-- Page boxes ({ x0, y0, x1, y1 }) in a curved frame. The inverse wraps its
-- frame y at the oval's seam, so one box round a reservation there would
-- bridge the whole arc, as one round a long line along the curve would. Each is taken in small cells, and a cell on the seam is halved until
-- it is dropped; compose's page clip still excludes that sliver.
local function in_cells(boxes, inv, w, h)
  local out = {}
  local function cell(x0, y0, x1, y1)
    local lo, hi = math.huge, -math.huge
    for _, p in ipairs({ { x0, y0 }, { x1, y0 }, { x0, y1 }, { x1, y1 } }) do
      local _, y = inv(p[1], p[2])
      lo, hi = math.min(lo, y), math.max(hi, y)
    end
    if hi - lo > h / 2 then
      if x1 - x0 < 2 and y1 - y0 < 2 then return end
      local mx, my = (x0 + x1) / 2, (y0 + y1) / 2
      cell(x0, y0, mx, my); cell(mx, y0, x1, my)
      cell(x0, my, mx, y1); cell(mx, my, x1, y1)
      return
    end
    local b = inv_box(inv, { x0 = x0, y0 = y0, x1 = x1, y1 = y1 }, w, h)
    if b then out[#out + 1] = { b.x0, b.y0, b.x1, b.y1 } end
  end
  for _, r in ipairs(boxes) do
    local nx = math.max(1, math.ceil((r[3] - r[1]) / 12))
    local ny = math.max(1, math.ceil((r[4] - r[2]) / 12))
    local dx, dy = (r[3] - r[1]) / nx, (r[4] - r[2]) / ny
    for i = 0, nx - 1 do
      for j = 0, ny - 1 do
        cell(r[1] + i * dx, r[2] + j * dy, r[1] + (i + 1) * dx, r[2] + (j + 1) * dy)
      end
    end
  end
  return out
end

-- A curved frame of size w x h, mapped to the page by fn and back by inv,
-- whose text block is `text` (in frame coordinates). The page's measured
-- lines are carried in through inv, in cells with opts.cells. It only frames
-- the text. It has no
-- running head, so no mark either: while marks are placed (spec._placing)
-- the lines and reserves, slow to carry through inv, are left out.
local function curved(spec, fn, inv, w, h, text, opts)
  local lines
  if spec.lines and not spec._placing then
    lines = {}
    for _, l in ipairs(spec.lines) do
      if opts.cells then
        for _, c in ipairs(in_cells({ { l.x0, l.y0, l.x1, l.y1 } }, inv, w, h)) do
          lines[#lines + 1] = { x0 = c[1], y0 = c[2], x1 = c[3], y1 = c[4] }
        end
      else
        lines[#lines + 1] = inv_box(inv, l, w, h)
      end
    end
  end
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  s.width, s.height, s.text, s.lines = w, h, text, lines
  s.reserve = not spec._placing and in_cells(spec.reserve or {}, inv, w, h) or {}
  s.header_y, s.layout, s.frame_only, s.bare = nil, nil, true, true
  -- Page-space vertical limits are enforced by compose's outer clip. They
  -- cannot be interpreted as vertical coordinates in an oval frame.
  s.header, s.body_top, s.top_inset = spec.header and "margin", nil, 0
  if opts.seed then s.seed = opts.seed end
  if opts.density then
    s.mix = {}
    for k, v in pairs(spec.mix or {}) do s.mix[k] = v end
    s.mix.density = (s.mix.density or Tune.mix.density or 1) * opts.density
  end
  return { spec = s, fn = fn, inv = inv, label = opts.label }
end

local IDENTITY = { 1, 0, 0, 1, 0, 0 }

-- The frames among the arguments that exist (frame gives nil for one its
-- block misses), in order; `dropped` counts the missing ones.
local function present(...)
  local out = { dropped = 0 }
  for i = 1, select("#", ...) do
    local f = select(i, ...)
    if f then out[#out + 1] = f else out.dropped = out.dropped + 1 end
  end
  return out
end

-- A frame's seed, so the plants of one page differ but each reproduces.
local function seed_of(spec, k)
  return (tonumber(spec.seed) or 1) * 31 + k * 7907
end

-- The hero bloom's radius for a frame whose margin runs from `edge` to
-- text x0 (compose.lua's rule), used to keep two heroes from colliding.
local function hero_radius(spec, x0)
  local mw = x0 - (spec.gutter or 9) - (spec.edge or 16)
  return G.clamp(mw * Tune.compose.hero, Tune.compose.hero_min or 28, Tune.compose.hero_max or 80)
end

-- Whether a pattern fills the page instead of flora.
local function patterned(spec)
  return spec.pattern and require("flora.pattern").applies(spec)
end

local TITLE_GAP = 8  -- from the title's end to the upper plant's top run

-- One of surround's two plants. Each keeps to its own margin and its own
-- end band, so the two meet in a pinwheel: the first owns the left margin
-- up to the text's top and the whole foot; the second, turned 180 degrees,
-- owns the right margin down to the text's foot and the whole top band.
local function surround_plant(spec, i)
  local W, H = spec.width, spec.height
  local f
  if i == 1 then
    f = frame(spec, IDENTITY, W, H, { label = "left", frame_only = true })
  else
    -- The upper plant's foot runs along the top edge. Lower that edge by
    -- top_inset so the border underlines a running head instead of crossing it.
    local Htop = math.max(1, H - (spec.top_inset or Tune.gesture.top_inset or 0))
    f = frame(spec, { -1, 0, 0, -1, W, Htop }, W, Htop,
      { seed = seed_of(spec, 2), label = "right", frame_only = true })
    if f and (spec.header or Htop < H) then
      -- Start the upper plant's foot run right of the title and the left hero.
      local edge, gutter = spec.edge or 16, spec.gutter or 9
      local mw = (spec.text.x0 - gutter) - edge
      local hero_frac = spec.tune and spec.tune.compose and spec.tune.compose.hero or Tune.compose.hero
      local hw = math.max(1, spec.text.x0 - 2)
      local HR = math.min(
        G.clamp(mw * hero_frac, Tune.compose.hero_min or 28, Tune.compose.hero_max or 80),
        math.max(1, (hw - 4) * 0.5))
      local hx = math.max(math.min(edge + mw * 0.5, hw - HR - 2), HR + 2)
      local start = math.max(spec.header_right or 0, hx + HR) + TITLE_GAP
      local configured = (spec.tune and spec.tune.plant and spec.tune.plant.root) or Tune.plant.root
      local root = configured
      if W - W * configured < start then
        root = math.max(0.05, math.min(0.95, (W - start) / W))
      end
      local tune = {}
      for k, v in pairs(spec.tune or {}) do tune[k] = v end
      local plant = {}
      for k, v in pairs(tune.plant or {}) do plant[k] = v end
      plant.root = root
      tune.plant = plant
      f.spec.tune = tune
      f.spec.clip_x1 = W - start
      f.spec.clip_y1 = math.min(f.spec.height, f.spec.text.y0 + (spec.frametitle_height or 0) + 4)
    end
  end
  if f then
    f.spec.bend_fits = true
    local ft = f.spec.text
    f.spec.closed = {
      { ft.x1, ft.y0 - 6, W, H },  -- the other plant's margin
      { 0, ft.y1 + 4, W, H },      -- the other plant's end band
    }
  end
  return f
end

-- A plant is drawn for a margin of FIT pt: its foot run, its bends and its
-- smallest hero are lengths of their own, not shares of the margin. In a
-- narrower margin the whole plant is scaled down instead, to no less than
-- SCALE_LEAST: it grows in the page as it would measure in units of k pt
-- (shrunk), and its frame's map brings it back (enlarged).
local MM = 72 / 25.4
local FIT, SCALE_LEAST = 70, 0.4
-- A foot or a top lower than this holds no run of its own: a slide's text
-- block goes down to the paper's foot, and the foot run lies over it. It
-- then counts for less in the scale, and from half of this down not at all.
local FOOT_LEAST, TOP_LEAST = 6 * MM, 4 * MM
-- A text block that ends this near the paper's foot goes down to it.
local TO_PAPER = 1.5 * MM
-- A foot this high holds a whole plant's run clear of the text, so a page
-- with a wide side margin and an ordinary foot has its plant whole. Surround
-- goes by FIT there too, since its border should be as heavy all round.
local FOOT_FULL = 15 * MM
local UNDER_CLIP, HEAD_CLEAR = 18, 6
-- How far from the paper a scaled plant's stems keep, in its own units
-- (layout.margins' spec.stem_edge). A plant drawn whole keeps that distance
-- where its room is only just enough for it, and is let go of it by EASE
-- times that room (stem_free).
local STEM_EDGE, EASE = 12, 1.4
-- Side margins under this are too narrow for a border: it is drawn all the
-- same, and the log says so (M.narrow).
local NARROW = 8 * MM

-- The scale of a plant in a side margin `col` wide, over a foot `foot` high
-- that counts in full from `least` up and holds a whole plant's run from
-- `full` up (FIT when not given). The margin scales it to no less than
-- `smallest` (SCALE_LEAST when not given).
local function fit_scale(col, foot, least, full, smallest)
  local side = G.clamp(col / FIT, smallest or SCALE_LEAST, 1)
  local both = math.min(side, G.clamp(math.max(foot, least) / (full or FIT), SCALE_LEAST, 1))
  return side + (both - side) * G.clamp(2 * foot / least - 1, 0, 1)
end

-- How far a whole plant in that room is let go of a scaled one's distance to
-- the paper: 0 where it would soon be scaled, 1 with EASE times the room it
-- needs. A foot too low to count is no room it lacks; near the height where
-- it begins to count (fit_scale) the plant is about to be scaled again.
local function stem_free(col, foot, least, full)
  local low = foot / least
  local by_foot = low < 0.5 and 1 - G.smoothstep(0.25, 0.5, low) or G.smoothstep(1, EASE, foot / (full or FIT))
  return math.min(G.smoothstep(1, EASE, col / FIT), by_foot)
end

-- `spec` measured in units of k pt. Its edge and gutter are kept: they are
-- the plant's own distances, and follow its scale.
local function shrunk(spec, k)
  local s = {}
  for key, v in pairs(spec) do s[key] = v end
  for _, key in ipairs({ "width", "height", "header_y", "header_right", "frametitle_height", "body_top", "top_inset", "clip_y", "column" }) do
    s[key] = spec[key] and spec[key] / k
  end
  local function box(b) return { x0 = b.x0 / k, y0 = b.y0 / k, x1 = b.x1 / k, y1 = b.y1 / k } end
  s.text = box(spec.text)
  s.title = spec.title and box(spec.title)
  if spec.lines then
    s.lines = {}
    for i, l in ipairs(spec.lines) do s.lines[i] = box(l) end
  end
  s.reserve = reservations(spec, box)
  s.stem_edge = STEM_EDGE
  return s
end

-- Frame f of a plant drawn whole, its stems let go of STEM_EDGE by `free`
-- (stem_free).
local function whole(f, free)
  f.spec.stem_edge, f.spec.stem_free = STEM_EDGE, free
  return f
end

-- Frame f of a shrunk page, its map brought back to the page's own size.
-- `page` is the plant's frame at that size, when it may carry a running-head
-- mark: the mark is placed by it (compose.lua's at_size).
local function enlarged(f, k, page)
  local m = {}
  for i = 1, 6 do m[i] = (f.map or IDENTITY)[i] * k end
  f.map, f.fn = m, mapping(m)
  f.spec.scale = k
  if page then f.spec.at_size, f.at_map = page.spec, page.map end
  return f
end

-- The line of the margin-mode header clip (gesture.header_clip): the
-- layout's own (spec.clip_y), or under the running head; nil without one.
function M.header_clip_y(spec)
  if (Tune.gesture.header_clip or 0) > 0 and spec.frametitle and spec.header_y then
    return spec.clip_y or spec.header_y - (Tune.gesture.header_gap or 0)
  end
end

-- Whether a running head stands over the text block: as the page says
-- (spec.running_head), or else as its head's place and its lines show. The
-- place says nothing where the block has been cut at the top inset.
local function has_head(spec, inset)
  if spec.running_head ~= nil then return spec.running_head end
  local y1 = spec.text.y1
  if spec.header_y > y1 + 1 and y1 < spec.height - inset - 0.01 then return true end
  for _, l in ipairs(lines_tell(spec) and spec.lines or {}) do
    if l.y0 >= spec.header_y - 1 then return true end
  end
  return false
end

-- Surround's plants, each scaled to its own margin, and the header clip's
-- line for them (clip_y). The line stays under a running head; where none
-- stands it is raised to the top inset. Under a frame title the upper
-- plant's foot runs between that line and the text block. With less than
-- TOP_LEAST there it runs beside the title, UNDER_CLIP pt under the unraised
-- line, or, where that would be under a low title's foot, level with the
-- title's middle, or as near it as a running head leaves room for.
local function surround(spec)
  local W, H, t = spec.width, spec.height, spec.text
  local inset = spec.top_inset or Tune.gesture.top_inset or 0
  local clip_y = not (spec.header == "body" and spec.body_top) and M.header_clip_y(spec) or nil
  local held = clip_y and has_head(spec, inset)
  local ceil = held and math.min(H - inset, clip_y) or H - inset
  local head = ceil - t.y1
  local beside = clip_y and head < TOP_LEAST and clip_y - UNDER_CLIP
  local title = spec.frametitle_height or 0
  if beside and title > 0 and beside < t.y1 - title + 8 then
    beside = t.y1 - title / 2
    if held then beside = math.min(beside, clip_y - HEAD_CLEAR) else clip_y = H - inset end
  end
  if clip_y and not beside and not held then clip_y = math.max(clip_y, H - inset) end
  local plants = {}
  for i = 1, 2 do
    local col, foot, least = t.x0, t.y0, FOOT_LEAST
    if i == 2 then col, foot, least = W - t.x1, head, TOP_LEAST end
    local k, free = fit_scale(col, foot, least), stem_free(col, foot, least)
    local s = {}
    for key, v in pairs(spec) do s[key] = v end
    -- Told, not left to gesture.top_inset, which is not scaled with the page.
    s.top_inset, s.clip_y = inset, clip_y
    if i == 2 then s.top_inset = H - ceil end
    if i == 2 and beside then
      -- How far under its frame's edge the foot runs (plant.foot_run).
      local held = k < 1 and 1 or 1 - free
      local depth = held * (STEM_EDGE + Tune.plant.root_width / 2 + 4) + (1 - held) * ((spec.edge or 16) + 10)
      s.top_inset = math.max(inset, H - beside - depth * k)
    end
    local f = surround_plant(s, i)
    if f and k < 1 then
      f = enlarged(surround_plant(shrunk(s, k), i), k, i == 1 and f or nil)
    elseif f then
      whole(f, free)
    end
    plants[i] = f
  end
  local fs = present(plants[1], plants[2])
  fs.clip_y = clip_y
  return fs
end

-- The layout spec's page has: split's by the page's number.
local function layout_of(spec)
  local layout = spec.layout or "left"
  if layout == "split" then return (spec.page or 1) % 2 == 1 and "right" or "left" end
  return layout
end

-- The measured lines' extent across the page, made symmetric about its
-- centre: half the width of the column a title page's contents fill
-- (spec.column where it has been measured). Nil with no lines.
local function column(spec)
  if spec.column then return spec.column end
  local W, t = spec.width, spec.text
  local half
  for _, l in ipairs(spec.lines or {}) do
    if l.y1 > t.y0 - 2 and l.y0 < t.y1 + 2 and l.x1 > l.x0 then
      half = math.max(half or 0, W / 2 - l.x0, l.x1 - W / 2)
    end
  end
  return half
end

-- The room each plant of a page has, by its frame's label (1 for one alone):
-- the margin it climbs, the height of its foot and the least foot that holds
-- it whole. Flank's plants climb beside the contents' column and count no
-- foot, since the sides alone set their size; title's lie along the top, with
-- their feet beside the title, and shrink all the way down to NARROW
-- (`smallest`), as their blooms hang over the title's first line. Nil for a layout whose plants are not fitted
-- to a margin.
local function rooms(spec)
  local layout, t, W = layout_of(spec), spec.text, spec.width
  local left, right = { t.x0, t.y0, FOOT_FULL }, { W - t.x1, t.y0, FOOT_FULL }
  if layout == "left" then return { left }
  elseif layout == "right" then return { right }
  elseif layout == "centered" or layout == "surround" then return { left = left, right = right }
  elseif layout == "flank" then
    local side = { W / 2 - (column(spec) or (t.x1 - t.x0) / 2), math.huge }
    return { left = side, right = side }
  elseif layout == "title" then
    local B = spec.title or M.top_block(spec)
    local band = { spec.height - B.y1, math.min(B.x0, W - B.x1), smallest = NARROW / FIT }
    return { left = band, right = band }
  end
end

local function copy(spec)
  local s = {}
  for key, v in pairs(spec) do s[key] = v end
  return s
end

local function scaled_box(b, k) return { b[1] * k, b[2] * k, b[3] * k, b[4] * k } end

-- The frames of a layout but surround whose plants are scaled to their
-- margins: each plant drawn at its own scale, as surround's are, and its main
-- stem free to bend to its hero. lay(page) gives the frames of a page;
-- lay(page, k, fs) those of one shrunk by k, `fs` being the page's own.
local function fitted(spec, lay)
  local fs = lay(spec)
  if patterned(spec) then return fs end
  local room = rooms(spec)
  -- Told, since what the tune says of them is not scaled with the page.
  local s = copy(spec)
  s.top_inset, s.clip_y = spec.top_inset or Tune.gesture.top_inset or 0, M.header_clip_y(spec)
  -- Found on the page, whose points the rules for which lines belong to them
  -- are in: read again in the shrunk page, they could take other lines.
  if spec.layout == "title" then s.title = spec.title or M.top_block(spec) end
  if spec.layout == "flank" then s.column = column(spec) end
  for i, f in ipairs(fs) do
    local r = room[f.label or 1]
    local k = fit_scale(r[1], r[2], FOOT_LEAST, r[3], r.smallest)
    if k < 1 then
      local small = lay(shrunk(s, k), k, fs)
      for _, g in ipairs(small) do
        if g.label == f.label then fs[i] = enlarged(g, k, f) end
      end
      -- Title's furniture is laid out with its plants, which share a scale.
      if spec.layout == "title" then
        fs.title = small.title
        for _, p in ipairs(fs.title) do p.box = scaled_box(p.box, k) end
      end
    else
      whole(f, stem_free(r[1], r[2], FOOT_LEAST, r[3]))
    end
    fs[i].spec.bend_fits = true
    -- Flank's plants count no foot in their size (rooms), so their foot runs
    -- are lowered into it, and let go of it where a foot counts for nothing.
    if spec.layout == "flank" then fs[i].spec.foot_held = G.clamp(2 * spec.text.y0 / FOOT_LEAST - 1, 0, 1) end
  end
  return fs
end

-- A margin set to the limit itself may measure a hair under it, pt.
local ROUNDING = 0.01

local function too_small(spec, where, had, least)
  return string.format("layout=%s in a %s of %s mm: under %s mm the border may reach the text", spec.layout or "left",
    where, require("flora.pattern").pair(had / MM, least / MM, "under"))
end

-- What the log says of a page whose flora climbs a margin under NARROW
-- (init.lua); nil for any other page.
function M.narrow(spec)
  local side = math.huge
  for _, r in pairs(not patterned(spec) and rooms(spec) or {}) do side = math.min(side, r[1]) end
  if side >= NARROW - ROUNDING then return nil end
  return too_small(spec, spec.layout == "title" and "margin over the title" or "side margin", side, NARROW)
end

-- And of one whose foot runs in a margin under FOOT_LEAST (title's: beside
-- the title). A text block down to the paper's foot (a presentation
-- theme's) says nothing of where its lines end, and is not told of.
function M.low(spec)
  local room = not patterned(spec) and rooms(spec)
  if not room then return nil end
  local crown = spec.layout == "title"
  local foot = crown and room.left[2] or spec.text.y0
  if foot >= FOOT_LEAST - ROUNDING or not crown and foot <= TO_PAPER then return nil end
  return too_small(spec, crown and "margin beside the title" or "foot margin", foot, FOOT_LEAST)
end

-- What the log says of a page whose title reaches so far to the right that
-- surround's top, which starts beside it, has no room over the text block;
-- nil for any other page.
function M.topless(spec)
  if spec.layout ~= "surround" or patterned(spec) then return nil end
  if not spec.header or (spec.header_right or 0) + TITLE_GAP < spec.text.x1 then return nil end
  return "layout=surround without its top: the title takes the whole width of the text block"
end

-- How far before a title the limit that keeps a scaled plant's stem off it
-- eases in, in the plant's units (plant.main's m.text_ease): the stem comes
-- to it from beside the title.
local TITLE_EASE = 60

-- Title: two crowns over the title block.
local function crowns(spec)
  local W, H = spec.width, spec.height
  local B = spec.title or M.top_block(spec)
  -- The left plant's frame is the page turned a quarter: its left margin
  -- is the band above the title, its foot the strip beside the title, and
  -- its top the page's centre line. The right plant mirrors it.
  -- The two crowns stop short of the centre line, leaving the gap at the
  -- top centre that the crest (orn_title.lua) fills.
  local depth = math.min(H, H - B.y0 + 60)
  local R = hero_radius(spec, H - B.y1)
  local crest = Title.crest_size(spec, R)
  local half = W / 2 - R * 0.47 - crest * 0.45
  -- Each plant is laid out round the title, so where that ends short of a
  -- plant's end of the gap (a short title, or one beside the centre line) the
  -- block reaches in over it, or the plant would be left out (frame).
  local block = { x0 = math.min(B.x0, half - 1), y0 = B.y0, x1 = math.max(B.x1, W - half + 1), y1 = B.y1 }
  local fs = present(
    frame(spec, { 0, -1, 1, 0, 0, H }, depth, half, { block = block, label = "left", frame_only = true }),
    frame(spec, { 0, -1, -1, 0, W, H }, depth, half, { block = block, seed = seed_of(spec, 2), label = "right", frame_only = true }))
  -- The plants keep out of the furniture's boxes.
  local plan, keep = Title.plan(spec, B, crest)
  for _, f in ipairs(fs) do
    local closed = {}
    for _, k in ipairs(keep) do
      local c = clip(map_box(M.invert(f.map), { x0 = k[1] - 4, y0 = k[2] - 4, x1 = k[3] + 4, y1 = k[4] + 4 }), depth, half)
      if c then closed[#closed + 1] = { c.x0, c.y0, c.x1, c.y1 } end
    end
    f.spec.closed, f.spec.text_ease = closed, TITLE_EASE
  end
  fs.title = plan
  return fs
end

-- The layouts whose plants are fitted to their margins, and what lays each
-- out for a page (fitted).
local FITTED = {
  left = function(spec) return { { spec = copy(spec) } } end,
  right = function(spec)
    return present(frame(spec, { -1, 0, 0, 1, spec.width, 0 }, spec.width, spec.height, { header = true }))
  end,
  centered = function(spec)
    local half, H = spec.width / 2, spec.height
    return present(
      frame(spec, IDENTITY, half, H, { label = "left" }),
      frame(spec, { -1, 0, 0, 1, spec.width, 0 }, half, H, { seed = seed_of(spec, 2), label = "right" }))
  end,
  flank = function(...) return M.flank(...) end,
  title = crowns,
}

-- The frames for a page. With the default layout this is the page itself,
-- unmapped. `spec.layout` names the layout; `spec.page` (for split) the
-- page number; `spec.title` (for title) the title block {x0, y0, x1, y1},
-- defaulting to the measured ink of the top of the text block.
-- A frame whose text block falls outside it is left out of the list (the
-- list's `dropped` counts them, and a TeX run logs it): under centered, a
-- narrow text block may lie wholly in one half of the page.
local function layout_frames(spec)
  assert(M.layouts[spec.layout or "left"], "unknown layout " .. tostring(spec.layout))
  local layout = layout_of(spec)
  -- The perimeter band: a pattern's is pattern.lua's, and its frames are
  -- surround's; flora's is a vine round the band (M.vine).
  if layout == Band.LAYOUT then
    if M.flora_band(spec) then return M.flora(spec) end
    layout = "surround"
  end
  if FITTED[layout] then
    return fitted(spec, FITTED[layout])
  elseif layout == "surround" then
    -- A pattern keeps the frames' own size.
    if patterned(spec) then return present(surround_plant(spec, 1), surround_plant(spec, 2)) end
    return surround(spec)
  elseif layout == "wreath" then
    return M.wreath(spec)
  elseif layout == "bouquet" then
    return M.bouquet(spec)
  elseif layout == "scrollwork" then
    return M.scrollwork(spec)
  end
end

-- spec._placing asks for the frames only to place running-head marks in
-- them (compose.lua's C.mark_layout): the log line is left to the page
-- painted, and a curved frame, which has no mark, stays empty (curved).
---@return table
function M.of(spec)
  local fs = layout_frames(spec)
  if (fs.dropped or 0) > 0 and texio and not spec._placing then
    texio.write_nl("log", string.format("flora: page %s layout %s: %d of its frames left bare, the text block lies outside them",
      tostring(spec.page or "?"), tostring(spec.layout), fs.dropped))
  end
  return fs
end

-- Flank: a plant up each side of the contents, in the side margins the
-- contents' column leaves, rooted along the foot so the two roots meet
-- under the middle of the page. A crest sits in the column's lowest gap,
-- or in the foot band under it (orn_title.lua).
function M.flank(spec, k, page)
  local W, H, t = spec.width, spec.height, spec.text
  local edge, gutter = spec.edge or 16, spec.gutter or 9
  -- Each margin is kept between a narrow plant's width and a third of the
  -- page, whatever the column.
  local mw_max, mw_min = W * 0.34, 46
  local half = G.clamp((column(spec) or (t.x1 - t.x0) / 2) + 12,
    W / 2 - edge - gutter - mw_max, W / 2 - edge - gutter - mw_min)
  local block = { x0 = W / 2 - half, x1 = W / 2 + half, y0 = t.y0, y1 = t.y1 }
  local fs = present(
    frame(spec, IDENTITY, W / 2, H, { block = block, label = "left", frame_only = true }),
    frame(spec, { -1, 0, 0, 1, W, 0 }, W / 2, H, { block = block, seed = seed_of(spec, 2), label = "right", frame_only = true }))
  -- The piece keeps its place and size when the plants are scaled.
  local piece
  if k then
    piece = page.title and { box = scaled_box(page.title[1].box, 1 / k) }
  else
    piece = Title.foot(spec, block)
  end
  if piece then
    for _, f in ipairs(fs) do
      local k = piece.box
      local c = clip(map_box(M.invert(f.map), { x0 = k[1] - 6, y0 = k[2] - 6, x1 = k[3] + 6, y1 = k[4] + 6 }), W / 2, H)
      if c then f.spec.closed = { { c.x0, c.y0, c.x1, c.y1 } } end
    end
    fs.title = { piece }
  end
  return fs
end

-- The least scale of a ring's band, at a title that leaves it no room.
local RING_LEAST = 0.1
-- How near a line the ring's curve may come, as a share of its band's inner
-- half: what grows there reaches no further in.
local RING_CLEAR = 0.5

-- The squarest a ring gets (oval.lua's n): its corners all but right angles.
local RING_SQUARE = 16
-- What the ring leaves free, pt, between its reach and the paper's edge or a
-- line: with none, an oval that oversteps by a hair would have to go all the
-- way to the ring.
local SPARE = 4

-- The widest room for a ring's band beyond `at`, up (dir 1) or down (-1) to
-- the paper's edge `wall`: next to the title, or past lines, which the ring
-- then frames too. Gives where the room starts and ends, its scale when a
-- whole band needs `need` pt, and how far those lines reach from `cx`.
local function ring_room(lines, at, wall, dir, need, cx)
  local beyond = {}
  for _, l in ipairs(lines) do
    if (dir > 0 and l.y0 or -l.y1) > dir * at - 0.5 then beyond[#beyond + 1] = l end
  end
  table.sort(beyond, function(p, q) return dir * (p.y0 + p.y1) < dir * (q.y0 + q.y1) end)
  local best, from, to, wide = 0, at, wall, 0
  local half = 0
  for i = 1, #beyond + 1 do
    local l = beyond[i]
    local stop = (not l and wall or dir > 0 and l.y0 or l.y1) - dir * SPARE
    local k = math.min(1, dir * (stop - at) / need)
    if k > best then best, from, to, wide = k, at, stop, half end
    if l then
      at = dir > 0 and math.max(at, l.y1) or math.min(at, l.y0)
      half = math.max(half, cx - l.x0, l.x1 - cx)
    end
  end
  return from, to, math.max(RING_LEAST, best), wide
end

-- Whether `ring`'s band lies on a page H high, clear of `boxes`: d is its
-- width inside the curve at full scale, `out` its reach outside it.
local function ring_clears(ring, H, boxes, d, out)
  local head, foot = out(ring)
  if ring.cy + ring.b + head > H or ring.cy - ring.b - foot < 0 then return false end
  local within = {}
  for i, l in ipairs(boxes) do
    local u, v = math.abs((l.x0 + l.x1) / 2 - ring.cx) / ring.a, math.abs((l.y0 + l.y1) / 2 - ring.cy) / ring.b
    within[i] = u ^ (ring.n or 2) + v ^ (ring.n or 2) < 1
  end
  for i = 0, 179 do
    local x, y, _, ny, k = ring:point(math.pi * i / 90)
    for j, l in ipairs(boxes) do
      local dx, dy = math.max(l.x0 - x, x - l.x1, 0), math.max(l.y0 - y, y - l.y1, 0)
      local least = within[j] and RING_CLEAR * d * (k or 1) or ny < 0 and head or foot
      if dx * dx + dy * dy < least * least then return false end
    end
  end
  return true
end

-- The ring a wreath or scroll frame follows where oval `ov` crosses a line
-- or runs off the paper: one squared round title B, its band as full over
-- and under the title as the page has room for and narrow beside it. The
-- oval is taken only as far towards that ring as it needs to go, so the page
-- does not jump where the oval stops fitting. `out` tells a ring's reach.
local function fit_ring(spec, B, ov, mw, xc, out)
  local W, H = spec.width, spec.height
  local edge, gutter = spec.edge or 16, spec.gutter or 9
  local d = edge + mw + gutter - xc
  local boxes = { B }
  for _, l in ipairs(spec.lines or {}) do boxes[#boxes + 1] = l end
  if ring_clears(ov, H, boxes, d, out) then return ov end
  local head, foot = out({ a = W / 2, kt = 1, kf = 1, up = xc, down = xc })
  local y1, hi, kt, w1 = ring_room(spec.lines or {}, B.y1, H, 1, head + d, W / 2)
  local y0, lo, kf, w0 = ring_room(spec.lines or {}, B.y0, 0, -1, foot + d, W / 2)
  local half = math.max(W / 2 - B.x0, B.x1 - W / 2, w0, w1)
  local kx = G.clamp((W / 2 - half) / (edge + mw + gutter), RING_LEAST, 1)
  local a = W / 2 - xc * kx
  -- No taller than the oval, unless its band needs it.
  local top = math.max(y1 + d * kt, math.min(hi - head * kt, ov.cy + ov.b))
  local bot = math.min(y0 - d * kf, math.max(lo + foot * kf, ov.cy - ov.b))
  local cy, b = (top + bot) / 2, (top - bot) / 2
  -- The roundest curve that clears the page's lines, and has come in by no
  -- more than a fifth of its inner half at the height of the title's corners.
  local v = math.max(y1 - cy, cy - y0) / b
  local to = { cx = W / 2, cy = cy, a = a, b = b, kx = kx, kt = kt, kf = kf, up = xc * kt, down = xc * kf }
  local function clears(ring) return ring_clears(Oval.shaped(ring), H, boxes, d, out) end
  local round, square = 2, RING_SQUARE
  for _ = 1, 12 do
    to.n = (round + square) / 2
    if a * (1 - (1 - v ^ to.n) ^ (1 / to.n)) <= 0.2 * d * kx and clears(to) then square = to.n else round = to.n end
  end
  to.n = square
  local from = { cx = ov.cx, cy = ov.cy, a = ov.a, b = ov.b, n = 2, kx = 1, kt = 1, kf = 1, up = xc - edge, down = xc - edge }
  local function shape(t)
    local s = {}
    for k, v0 in pairs(from) do s[k] = v0 + (to[k] - v0) * t end
    return s
  end
  local t0, t1 = 0, 1
  for _ = 1, 12 do
    local t = (t0 + t1) / 2
    if clears(shape(t)) then t1 = t else t0 = t end
  end
  return Oval.ring(shape(t1))
end

-- The oval a wreath or scroll frame follows round title block B, and its
-- band: a margin `mw` wide whose curve runs `xc` in from the frame's outer
-- edge. The oval spans the page's width, is centred on the block and is
-- at least tall enough that the band's inner side clears the block's
-- corners. Beyond that it grows, up to 1.3 times as tall as wide, into the
-- room between the block and the nearest lines above and below it, less
-- `inset` at each end. A line it cannot clear joins the block, so the
-- oval frames it too rather than cross it. Where that oval crosses a line
-- or runs off the paper it is narrowed (fit_ring).
function M.oval(spec, B, inset)
  local W, H = spec.width, spec.height
  local edge, gutter = spec.edge or 16, spec.gutter or 9
  local mw = G.clamp(W * 0.15, 56, 100)
  local xc = edge + mw * 0.4
  local d = edge + mw + gutter - xc
  local a = W / 2 - xc - 4
  local ring = xc + 4 + (inset or 0)
  local title = B
  B = { x0 = B.x0, y0 = B.y0, x1 = B.x1, y1 = B.y1 }
  local b, cy
  for _ = 1, #(spec.lines or {}) + 1 do
    local hx = math.max(W / 2 - B.x0, B.x1 - W / 2) + 8
    local hy = (B.y1 - B.y0) / 2 + 8
    local u = math.min(0.95, hx / (a - d))
    cy = (B.y0 + B.y1) / 2
    local lo, hi = 0, H
    for _, l in ipairs(spec.lines or {}) do
      if l.y1 < B.y0 - 0.5 then lo = math.max(lo, l.y1 + 6) end
      if l.y0 > B.y1 + 0.5 then hi = math.min(hi, l.y0 - 6) end
    end
    b = math.max(d + hy / math.sqrt(1 - u * u), math.min(a * 1.3, cy - lo - ring, hi - cy - ring))
    local grown = false
    for _, l in ipairs(spec.lines or {}) do
      local outside = l.y1 < B.y0 - 0.5 or l.y0 > B.y1 + 0.5
      if outside and l.y1 > cy - b - ring and l.y0 < cy + b + ring then
        B.x0, B.x1 = math.min(B.x0, l.x0), math.max(B.x1, l.x1)
        B.y0, B.y1 = math.min(B.y0, l.y0), math.max(B.y1, l.y1)
        grown = true
      end
    end
    if not grown then break end
  end
  -- What grows on the oval's band keeps `edge` inside the frame's outer edge,
  -- and on a ring's, whose sides are full of leaves, inside it; the scroll
  -- frame's pieces may reach past it.
  local function out(ov)
    local head, foot = 0, 0
    if inset then head, foot = Scrollwork.reach(ov) end
    return math.max(head, ov.up or xc - edge), math.max(foot, ov.down or xc - edge)
  end
  return fit_ring(spec, title, Oval.new(W / 2, cy, a, b), mw, xc, out), mw, xc
end

-- Two plants laid along oval `ov` with its band (M.oval), each up one
-- side from arclength s0 past the foot to s1 short of the top, at
-- `density` times the margin's.
local function along(spec, ov, mw, xc, s0, s1, density)
  local edge, gutter = spec.edge or 16, spec.gutter or 9
  local xi = edge + mw + gutter
  local w, h = xi + 40, s1 - s0
  local text = { x0 = xi, y0 = 0, x1 = w, y1 = h }
  local fs = {}
  for i, side in ipairs({ "left", "right" }) do
    local fn, inv = ov:maps(s0, xc, side == "right")
    fs[i] = curved(spec, fn, inv, w, h, text, { label = side, seed = i == 2 and seed_of(spec, 2) or nil, density = density,
      cells = ov.n ~= nil })
  end
  fs.oval = ov
  return fs
end

-- Whether spec's page lays flora in a perimeter band: layout=perimeter on a
-- page no pattern fills.
function M.flora_band(spec)
  return spec.layout == Band.LAYOUT and not patterned(spec)
end

-- The band's plants are grown in frames in which the band is VINE_BAND pt
-- wide, as a margin is, scaled down to the band by k, held between
-- VINE_SCALE[1] and [2]: in a narrow band the plant is drawn finer, in a
-- wide one larger, but neither as far as the band alone would take it.
-- The line it follows turns each corner on a radius of VINE_CORNER times
-- the band's width, and the stems narrow to a point over VINE_TAPER of
-- their length at each end.
M.VINE_BAND, M.VINE_SCALE, M.VINE_CORNER, M.VINE_TAPER = 70, { 0.4, 0.6 }, 0.5, 0.03

-- Flora in the perimeter band (band.lua's perimeterflora): the band and
-- what every form shares, then the form's own frames (M.vine, M.pinwheel,
-- M.corners). The band is pattern.lua's (M.band_width): as wide on every
-- side, narrowed alike where a margin is narrower. The list's `band` holds
-- that width, the width asked, the side that narrowed it, the inner
-- rectangle, the form, the density asked and laid and, under
-- Band.FLORA_NARROWEST mm, none = true and no frames.
--
-- Every form grows its plants in frames in which the band is VINE_BAND pt
-- wide, scaled down to the band by k: the scale held between VINE_SCALE[1]
-- and [2], times the density's factor (Band.FLORA_DENSITY), so that a
-- sparser density draws fewer, larger leaves and blooms alike at every
-- width. A band narrower than a density's Band.DENSITY_NARROWEST takes the
-- next denser value it holds. The main stem keeps the width on the paper it
-- has at the default density, and every stem narrows to a point at each
-- end, so no plant starts or stops on a blunt stub.
function M.flora(spec)
  local w, asked, side, I = require("flora.pattern").band_width(spec)
  local form = spec.perimeter_flora or Band.FLORAS[1]
  local fs = { dropped = 0, band = { w = w, asked = asked, side = side, I = I, form = form, form_asked = form,
    density_asked = spec.perimeter_density or Band.DENSITIES[1] } }
  if w < Band.FLORA_NARROWEST * 72 / 25.4 - 1e-6 then
    fs.band.none = true
    return fs
  end
  local density = fs.band.density_asked
  local mm = w * 25.4 / 72
  for i = #Band.DENSITIES, 2, -1 do
    local d = Band.DENSITIES[i]
    if d == density and mm < Band.DENSITY_NARROWEST[d] - 1e-6 then density = Band.DENSITIES[i - 1] end
  end
  fs.band.density = density
  local fk = (Band.DENSITY_SCALE[density] or 1) * (Band.FORM_SCALE[form] or 1)
  local k = G.clamp(w / M.VINE_BAND, M.VINE_SCALE[1], M.VINE_SCALE[2]) * fk
  local vb = w / k
  local tune = {
    compose = { hero_min = math.min(28, 0.4 * vb), hero_max = math.min(80, 0.45 * vb) },
    plant = { end_taper = M.VINE_TAPER },
  }
  if fk ~= 1 then
    local P = Tune.plant
    tune.plant.root_width, tune.plant.tip_width = P.root_width / fk, P.tip_width / fk
  end
  local band = { W = spec.width, H = spec.height, w = w, I = I, k = k, vb = vb, u = vb / M.VINE_BAND, tune = tune }
  -- corners needs room for its arms: where the band leaves none, the vine.
  local form_asked = form
  if form == "corners" and w > M.corners_widest(spec.width, spec.height) + 1e-6 then form = "vine" end
  fs.band.form, fs.band.form_asked = form, form_asked
  local build = M[form] or M.vine
  for _, f in ipairs(build(spec, band)) do fs[#fs + 1] = f end
  return fs
end

-- The page's ornaments for a plant whose pendant would hang where no foot
-- corner is (a bare frame's root, bent round the band): every pendant at 0.
local function no_pendant(spec)
  local Orn = require("flora.ornaments")
  local ornaments = {}
  for kname, wt in pairs(spec.ornaments or {}) do ornaments[kname] = wt end
  for _, kind in ipairs(Orn.of("pendant")) do ornaments[kind.name] = 0 end
  return ornaments
end

-- A copy of tune `t` with section `sec`'s keys from `add` laid over it.
local function tune_with(t, sec, add)
  local out = {}
  for k, v in pairs(t) do out[k] = v end
  local s = {}
  for k, v in pairs(t[sec] or {}) do s[k] = v end
  for k, v in pairs(add) do s[k] = v end
  out[sec] = s
  return out
end

-- Vine: one vine round all four sides on the band's centre line
-- (loop.lua), its corners rounded. It is two plants rooted in the
-- foot-left corner, their roots crossing there, each round one half of the
-- page to meet in the top-right corner, so the foot and the top run
-- unbroken. `b` is what M.flora worked out for the band.
function M.vine(spec, b)
  local w, k, vb, u = b.w, b.k, b.vb, b.u
  local lp = Loop.new(w / 2, w / 2, b.W - w / 2, b.H - w / 2, w * M.VINE_CORNER)
  local edge, gutter = 6 * u, 4 * u
  -- Each plant starts this far behind the corner, so the roots cross.
  local cross = (edge + 10 * u) * k
  local s0 = lp:corner(1)
  local h = (lp.len / 2 - 8 * k + cross) / k
  local fw = vb + 40 * u
  -- No pendant: it would hang at the root, bent round the band's corner.
  local ornaments = no_pendant(spec)
  local fs = {}
  for i, dir in ipairs({ 1, -1 }) do
    local fn, inv = lp:maps(s0 - dir * cross, vb / 2, k, dir)
    local f = curved(spec, fn, inv, fw, h, { x0 = vb, y0 = 0, x1 = fw, y1 = h },
      { label = i == 1 and "left" or "right", seed = i == 2 and seed_of(spec, 2) or nil })
    f.spec.edge, f.spec.gutter, f.spec.header, f.spec.tune = edge, gutter, "margin", b.tune
    f.spec.ornaments = ornaments
    fs[#fs + 1] = f
  end
  return fs
end

-- Pinwheel: surround's two plants laid in the band, each grown in a frame
-- the band's scale whose margin is the band: the first up the left side
-- and along the foot, the second, turned half a circle, down the right
-- side and along the top. Their stems run in the band's middle.
function M.pinwheel(spec, b)
  local k, W, H = b.k, b.W, b.H
  local fw, fh = W / k, H / k
  local I = b.I
  local block = { x0 = I[1], y0 = I[2], x1 = I[3], y1 = I[4] }
  local tune = tune_with(b.tune, "gesture", { edge = 0.42 })
  local fs = {}
  for i, m in ipairs({ { k, 0, 0, k, 0, 0 }, { -k, 0, 0, -k, W, H } }) do
    local f = frame(spec, m, fw, fh, { block = block, label = i == 1 and "left" or "right", frame_only = true,
      seed = i == 2 and seed_of(spec, 2) or nil })
    if f then
      local ft = f.spec.text
      f.spec.closed = { { ft.x1, ft.y0 - 6, fw, fh }, { 0, ft.y1 + 4, fw, fh } }
      f.spec.edge, f.spec.gutter, f.spec.header, f.spec.tune = 6 * b.u, 4 * b.u, "margin", tune
      fs[#fs + 1] = f
    end
  end
  return fs
end

-- The share of each side a corner's arms run along (M.corners), and the
-- least an arm is, in bands: a corner plant needs room beyond the band's
-- corner square, so in a wide band the arms grow with it. Arms that meet
-- (two of a side's, reaching half of it each) leave no room for the side's
-- vine, so a band wider than M.corners_widest takes no corners: M.flora
-- lays the vine there and says so.
M.CORNER_ARM, M.CORNER_ROOM = 0.3, 1.25

-- The length of a corner's arm along a side of length `side`, in a band `w`
-- wide.
function M.corner_arm(side, w) return math.max(side * M.CORNER_ARM, w * M.CORNER_ROOM) end

-- The widest band (pt) in which both of a paper's sides hold two arms.
function M.corners_widest(W, H) return math.min(W, H) / (2 * M.CORNER_ROOM) end

-- Corners: a full plant in each corner, its two arms along the two sides,
-- turned a quarter at each corner so the four go round as a pinwheel; and
-- along each side's middle a sparser vine with a small bloom, reaching a
-- band's width into the arms either side, so no gap is left between them.
-- The corner plants grow no runners, whose curls would reach in past the
-- band's inner edge.
function M.corners(spec, b)
  local k, W, H, w, vb, u = b.k, b.W, b.H, b.w, b.vb, b.u
  local I = b.I
  local block = { x0 = I[1], y0 = I[2], x1 = I[3], y1 = I[4] }
  -- Corner frames: origin at the corner, x inward from the side its column
  -- runs along, y along that side clockwise from the corner.
  local maps = {
    { k, 0, 0, k, 0, 0 }, { 0, -k, k, 0, 0, H }, { -k, 0, 0, -k, W, H }, { 0, k, -k, 0, W, 0 },
  }
  local cols = { H, W, H, W }
  local corner_tune = tune_with(b.tune, "compose", { runners = 0 })
  local fs = {}
  for i, m in ipairs(maps) do
    local col, foot = cols[i], cols[i] == H and W or H
    local f = frame(spec, m, M.corner_arm(foot, w) / k, M.corner_arm(col, w) / k, { block = block, label = "corner " .. i, frame_only = true,
      seed = seed_of(spec, i) })
    if f then
      f.spec.edge, f.spec.gutter, f.spec.header, f.spec.tune = 6 * u, 4 * u, "margin", corner_tune
      fs[#fs + 1] = f
    end
  end
  -- The vine along each side's middle: a bare frame laid along the side.
  local rail_tune = tune_with(b.tune, "compose", { hero_min = 0.13 * vb, hero_max = 0.17 * vb })
  local ornaments = no_pendant(spec)
  for i, m in ipairs(maps) do
    local side = cols[i]
    local arm = M.corner_arm(side, w)
    local from, to = arm - w, side - arm + w
    local y0 = from / k
    local mm = { m[1], m[2], m[3], m[4], m[3] * y0 + m[5], m[4] * y0 + m[6] }
    local inv = M.invert(mm)
    local fw = vb + 40 * u
    local f = curved(spec, mapping(mm), mapping(inv),
      fw, (to - from) / k, { x0 = vb, y0 = 0, x1 = fw, y1 = (to - from) / k },
      { label = "side " .. i, seed = seed_of(spec, 10 + i), density = 0.5 })
    f.spec.edge, f.spec.gutter, f.spec.header, f.spec.tune = 6 * u, 4 * u, "margin", rail_tune
    f.spec.ornaments = ornaments
    fs[#fs + 1] = f
  end
  return fs
end

-- Wreath: two plants laid along an oval round the title, each up one
-- side from the oval's foot to its top, where their heroes meet. Each
-- frame starts a little past the foot, so the two roots cross there as a
-- tied wreath's do; the garland grows at 0.75 of the margin's density.
function M.wreath(spec)
  local B = spec.title or M.top_block(spec)
  local ov, mw, xc = M.oval(spec, B)
  local edge, gutter = spec.edge or 16, spec.gutter or 9
  local R = hero_radius(spec, edge + mw + gutter)
  return along(spec, ov, mw, xc, -(edge + 10), ov.ylen / 2 - R * 0.35, 0.75)
end

-- Scrollwork: a gilt scroll frame on an oval round the title
-- (orn_scrollwork.lua), with lighter plants twined over its band up each
-- side, between the pieces at its foot and its head.
function M.scrollwork(spec)
  local B = spec.title or M.top_block(spec)
  local ov, mw, xc = M.oval(spec, B, 40)
  local plan = Scrollwork.plan(spec, ov)
  local foot, head = plan.foot, plan.head
  -- The plants start beside the foot piece and stop short of the head's.
  local fs = along(spec, ov, mw, xc, (foot[3] - foot[1]) * 0.45 / ov.kf,
    ov.ylen / 2 - (head[3] - head[1]) * 0.7 / ov.kt, 0.55)
  fs.before = function(pt) Scrollwork.under(pt, spec, ov, plan) end
  fs.after = function(pt) Scrollwork.over(pt, spec, ov, plan) end
  fs.scrollwork = plan
  return fs
end

-- The block of measured lines at the top of the text, down to the first
-- gap of more than two line heights: a title, by default.
function M.top_block(spec)
  local t = spec.text
  local ls = {}
  for _, l in ipairs(spec.lines or {}) do
    if l.y1 > t.y0 and l.y0 < t.y1 + 2 then ls[#ls + 1] = l end
  end
  table.sort(ls, function(p, q) return p.y1 > q.y1 end)
  if #ls == 0 then return { x0 = t.x0, y0 = t.y1 - 80, x1 = t.x1, y1 = t.y1 } end
  local B = { x0 = ls[1].x0, y0 = ls[1].y0, x1 = ls[1].x1, y1 = ls[1].y1 }
  for i = 2, #ls do
    local l = ls[i]
    local h = ls[i - 1].y1 - ls[i - 1].y0
    if B.y0 - l.y1 > 2 * h then break end
    B.x0, B.x1, B.y0 = math.min(B.x0, l.x0), math.max(B.x1, l.x1), math.min(B.y0, l.y0)
  end
  return B
end

-- The box around `lines` whose middles lie between heights y_hi and y_lo,
-- or nil when none do.
function M.between(lines, y_hi, y_lo)
  local B
  for _, l in ipairs(lines) do
    local mid = (l.y0 + l.y1) / 2
    if mid <= y_hi and mid >= y_lo then
      if B then
        B.x0, B.x1 = math.min(B.x0, l.x0), math.max(B.x1, l.x1)
        B.y0, B.y1 = math.min(B.y0, l.y0), math.max(B.y1, l.y1)
      else
        B = { x0 = l.x0, x1 = l.x1, y0 = l.y0, y1 = l.y1 }
      end
    end
  end
  return B
end

-- The measured lines whose middles lie inside block B, top first.
function M.lines_in(spec, B)
  local out = {}
  for _, l in ipairs(spec.lines or {}) do
    local my = (l.y0 + l.y1) / 2
    if my >= B.y0 - 0.5 and my <= B.y1 + 0.5 and l.x1 > B.x0 and l.x0 < B.x1 then out[#out + 1] = l end
  end
  table.sort(out, function(p, q) return p.y1 > q.y1 end)
  return out
end

-- Bouquet: one upright bouquet centred on the title, from 230 pt below it
-- to 170 pt above, short of the nearest lines below and above it (its
-- stems would cross them). Its two halves are plants whose outer edge is the
-- bouquet's centre line: their main stems rise from it, gathered, and
-- leave it over the lowest third, so the bouquet fans out from a tied
-- foot; the right half stands lower, so the two heroes stagger.
-- The title's lines are carried into both frames, so blooms and leaves
-- grow between them while stems pass behind, and each line is painted
-- on a ribbon over the finished bouquet.
function M.bouquet(spec)
  local W, H = spec.width, spec.height
  local B = spec.title or M.top_block(spec)
  local gutter = spec.gutter or 9
  local cx = W / 2
  local mw = G.clamp((B.x1 - B.x0) * 0.6, 80, W * 0.32)
  local hw = 4 + mw + gutter
  local lo, hi = 40, H - 16
  for _, l in ipairs(spec.lines or {}) do
    if l.y1 < B.y0 - 0.5 then lo = math.max(lo, l.y1 + 10) end
    if l.y0 > B.y1 + 0.5 then hi = math.min(hi, l.y0 - 10) end
  end
  local base = math.max(lo, B.y0 - 230)
  local top = math.min(hi, B.y1 + 170)
  local fs = { dropped = 0 }
  for i, side in ipairs({ "left", "right" }) do
    local s = side == "left" and -1 or 1
    local h = (top - base) * (i == 1 and 1 or 0.84)
    local wf = side == "left" and cx or W - cx
    local block = side == "left" and { x0 = 0, x1 = cx - hw, y0 = base, y1 = base + h }
      or { x0 = cx + hw, x1 = W, y0 = base, y1 = base + h }
    local f = frame(spec, { s, 0, 0, 1, cx, base }, wf, h, { block = block, label = side, frame_only = true,
      seed = i == 2 and seed_of(spec, 2) or nil })
    if f then
      f.spec.bare, f.spec.edge, f.spec.gather = true, 4, h * 0.3
      -- The bouquet's outline: a quarter of its width at the tie, full from
      -- just past halfway, rounding over at the top.
      local closed = {}
      for y = 0, h, 6 do
        local u = y / h
        local k = 0.25 + 0.75 * G.smoothstep(0, 0.55, u) - 0.25 * G.smoothstep(0.82, 1, u)
        closed[#closed + 1] = { 4 + mw * k + 2, y, wf, y + 6 }
      end
      f.spec.closed = closed
      fs[#fs + 1] = f
    else
      fs.dropped = fs.dropped + 1
    end
  end
  local lines = M.lines_in(spec, B)
  -- The bow's tails hang about its own size below the knot, and stay
  -- above the bouquet's foot.
  local bow = G.clamp(mw * 0.6, 34, 56)
  local tie = { cx, math.max(base + (top - base) * 0.11, base + bow) }
  fs.after = function(pt)
    Ribbon.bow(pt, tie[1], tie[2], bow)
    Ribbon.paint(pt, lines)
  end
  fs.tie = tie
  return fs
end

return M
