-- Flora round the paper's edge: pages for measuring where the perimeter
-- band's flora (frames.lua's M.vine) and surround put their ink, sheets of
-- the vine as the engine draws it, and prototypes of other forms of flora
-- in a band (ALTS below: a wreath, corners with a vine between them, and a
-- dense band cut along its inner edge), for the sheets tools/frame_flora.py
-- makes. The prototypes live here only: nothing in lua/flora/ calls them,
-- and they swap Frames.of only while one of their pages is painted.
--
--   texlua tools/frame_flora.lua OUTDIR SET [SEEDS [OPTS]]
--
-- SET is one of the sets in SETS: measure (layout=perimeter with flora and
-- surround, over papers, widths and titles), vine-16:9, vine-4:3 and
-- vine-A4 (the vine at every width, title, edge and backdrop, beside the
-- kikko band), vineroot (its root and meeting corners enlarged),
-- vinewidth (the narrowest bands), alts, widths, papers, band, margins,
-- cfix and choice (the vine beside the prototypes), surround-margins,
-- surround-top, surround-theme and surround-choice (surround beside
-- prototypes of how it could follow a narrow margin and a frame title) and
-- surround-class (the other margin layouts). SEEDS (default 11) is
-- a comma-separated list of seeds. Writes OUTDIR/<page>.pdf for each page
-- and OUTDIR/pages.tsv, one line a page: its sheet row and column labels,
-- the paper (pt), the text block, the frame title's and the reservation's
-- boxes, the band asked (mm) and laid (pt), the seed, the md5 of the body,
-- the seconds it took, the part shown enlarged, the backdrop, how near the
-- main stems come to the paper's sides and its foot or top and how far they
-- reach into the text block (pt), and the measured text lines. OPTS is a
-- comma-separated list of formscale=FORM:FACTOR, which lays Band.FORM_SCALE's
-- factor for FORM over the engine's, to try a scale before it is set there.
--
-- The pages are tests/pattern_perimeter.lua's (M.spec): the text block the
-- band + 4 mm in from every edge, or given margins; with a title, a frame
-- title in the block's top 16 pt, the theme's 20 pt top inset and header
-- clip, and a reservation in the top band's right half.

package.path = "./lua/?.lua;" .. package.path
require("flora.tune").gilt_dpi = 100

local B = dofile("tests/pattern_perimeter.lua")
local Band = require("flora.band")
local Compose = require("flora.compose")
local Frames = require("flora.frames")
local G = require("flora.geom")
local Paint = require("flora.paint")
local Pdf = require("flora.pdfout")

local MM = 72 / 25.4
-- LuaTeX's md5 library, a global there (.luals/luatex.lua declares it).
local md5 = rawget(_G, "md5")

-- ------------------------------------------------------------------
-- Pages

-- The page for paper `paper` (B.PAPERS's form), a band `wmm` mm wide, with
-- or without a title, `margins` in mm (left, right, foot, top) or nil, the
-- edge key's value (or nil) and the backdrop (default light).
local function page(paper, wmm, titled, margins, edge, backdrop)
  local spec = B.spec(nil, wmm, paper, edge or false, backdrop or "light", margins)
  spec.pattern = nil
  if not titled then
    spec.lines, spec.header_y, spec.header, spec.frametitle, spec.frametitle_height = nil, nil, nil, nil, nil
    spec.top_inset, spec.tune, spec.reserve = 0, nil, {}
  end
  return spec
end

local function paper_of(name)
  for _, p in ipairs(B.PAPERS) do if p[1] == name then return p end end
  error("no paper " .. name)
end

-- ------------------------------------------------------------------
-- Frames for the prototypes. Each plant grows in a virtual frame in which
-- the band is V pt wide, as a slide's margin is, and the frame is scaled
-- down to the band: the plant keeps its proportions at every width.

local V = 70
local EDGE, GUTTER = 6, 4

local function invert(m) return Frames.invert(m) end

local function map_box(m, bx)
  local ax, ay = Frames.apply(m, bx.x0, bx.y0)
  local cx, cy = Frames.apply(m, bx.x1, bx.y1)
  return { x0 = math.min(ax, cx), y0 = math.min(ay, cy), x1 = math.max(ax, cx), y1 = math.max(ay, cy) }
end

local function clip(bx, w, h)
  local c = { x0 = math.max(0, bx.x0), y0 = math.max(0, bx.y0), x1 = math.min(w, bx.x1), y1 = math.min(h, bx.y1) }
  if c.x1 <= c.x0 or c.y1 <= c.y0 then return nil end
  return c
end

local function copy(t)
  local s = {}
  for k, v in pairs(t) do s[k] = v end
  return s
end

-- The parts of a frame spec every prototype sets: its size, text block and
-- reservations, no header, no lines, framing only.
local function base(spec, w, h, text, reserve, opts)
  local s = copy(spec)
  s.width, s.height, s.text, s.lines, s.reserve = w, h, text, nil, reserve
  s.header, s.header_y, s.body_top, s.top_inset, s.frametitle = "margin", nil, nil, 0, nil
  s.layout, s.frame_only = nil, true
  s.edge, s.gutter = opts.edge or EDGE, opts.gutter or GUTTER
  s.seed = opts.seed or spec.seed
  if opts.density then
    s.mix = copy(spec.mix or {})
    s.mix.density = (s.mix.density or 1) * opts.density
  end
  if opts.tune then s.tune = opts.tune end
  return s
end

-- An affine frame (matrix m, frame to page) of size w x h whose text block
-- is the page box `block` carried in.
local function affine(spec, m, w, h, block, opts)
  local inv = invert(m)
  local text = clip(map_box(inv, block), w, h)
  if not text then return nil end
  local res = {}
  for _, r in ipairs(spec.reserve or {}) do
    local b = clip(map_box(inv, { x0 = r[1], y0 = r[2], x1 = r[3], y1 = r[4] }), w, h)
    if b then res[#res + 1] = { b.x0, b.y0, b.x1, b.y1 } end
  end
  local s = base(spec, w, h, text, res, opts)
  s.closed = opts.closed
  return { spec = s, map = m, fn = function(x, y) return Frames.apply(m, x, y) end, label = opts.label }
end

-- A bare frame (no foot, no corner: frames.lua's curved frames) along a
-- path, mapped by fn and back by inv, w x h, its text block from x = xi in.
local function bare(spec, fn, inv, w, h, xi, opts)
  local res = {}
  for _, r in ipairs(spec.reserve or {}) do
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for i = 0, 8 do
      for j = 0, 8 do
        local x, y = inv(r[1] + (r[3] - r[1]) * i / 8, r[2] + (r[4] - r[2]) * j / 8)
        x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
      end
    end
    local b = clip({ x0 = x0, y0 = y0, x1 = x1, y1 = y1 }, w, h)
    if b and y1 - y0 < h / 2 then res[#res + 1] = { b.x0, b.y0, b.x1, b.y1 } end
  end
  local s = base(spec, w, h, { x0 = xi, y0 = 0, x1 = w, y1 = h }, res, opts)
  s.bare = true
  return { spec = s, fn = fn, inv = inv, label = opts.label }
end

-- The painter's paint cut to the band: the paper less the band's inner
-- rectangle I, with a gold rule along I when `rule`.
local function cut_to_band(pt, W, H, I, rule)
  local q = Paint.new({ backend = "pdf" })
  q:clip_begin({
    { "m", 0, 0 }, { "l", W, 0 }, { "l", W, H }, { "l", 0, H }, { "z" },
    { "m", I.x0, I.y0 }, { "l", I.x0, I.y1 }, { "l", I.x1, I.y1 }, { "l", I.x1, I.y0 }, { "z" },
  })
  table.insert(pt.out, 1, q.out[1])
  pt.out[#pt.out + 1] = "Q"
  if rule then
    pt:stroke({ { "m", I.x0, I.y0 }, { "l", I.x1, I.y0 }, { "l", I.x1, I.y1 }, { "l", I.x0, I.y1 }, { "z" } },
      Paint.palette.gold, 0.8, 1)
  end
end

-- ------------------------------------------------------------------
-- The prototypes. Each takes the page spec, the band's inner rectangle I
-- (x0, y0, x1, y1 as a box) and its laid width w (pt), and returns frames
-- for compose.lua, and optionally a function that finishes the painter.

local ALTS = {}
local ALT_ORDER = { "wreath", "vine", "corners", "cut" }
-- A prototype's kind for a page: vine is the engine's (frames.lua's
-- M.vine, through layout=perimeter), the others are drawn here.
local function kind_of(a) return a == "vine" and "vine" or "alt:" .. a end
ALTS.label = {
  wreath = "A  wreath in the band",
  vine = "B  running vine",
  corners = "C  corners and vine",
  cut = "D  dense band, cut",
}

local function seed_of(spec, k) return (tonumber(spec.seed) or 1) * 31 + k * 7907 end

-- The pinwheel of surround (frames.lua), each plant in a frame scaled so
-- that the band is its margin: the first up the left and along the foot,
-- the second, turned half a circle, down the right and along the top. With
-- `over` the plants' margin reaches over x the band, and `opts` passes on.
local function pinwheel(spec, _, w, over, opts)
  local W, H = spec.width, spec.height
  local k = w / V
  local fw, fh = W / k, H / k
  -- The plants' text block: the band's inner rectangle, or one `over`
  -- times as far in.
  local d = w * (over or 1)
  local block = { x0 = d, y0 = d, x1 = W - d, y1 = H - d }
  local fs = {}
  for i, m in ipairs({ { k, 0, 0, k, 0, 0 }, { -k, 0, 0, -k, W, H } }) do
    local o = copy(opts or {})
    o.label, o.seed = i == 1 and "left" or "right", i == 2 and seed_of(spec, 2) or nil
    local f = affine(spec, m, fw, fh, block, o)
    if f then
      local ft = f.spec.text
      f.spec.closed = { { ft.x1, ft.y0 - 6, fw, fh }, { 0, ft.y1 + 4, fw, fh } }
      fs[#fs + 1] = f
    end
  end
  return fs
end

-- A: today's wreath, with the plant scaled to the band and its stems in
-- the band's middle.
function ALTS.wreath(spec, I, w)
  return pinwheel(spec, I, w, 1, { tune = { gesture = { edge = 0.42 } } })
end

-- C: a full plant in each corner, its two arms along the two sides, and a
-- sparse vine with a small bloom between them; turned a quarter at each
-- corner, so the four go round as a pinwheel. With opts.fix=1 the corner
-- plants grow no runners (whose curls reached into the text block), and
-- each side's vine reaches a band's width into the corners' arms, so no
-- gap is left between them.
function ALTS.corners(spec, I, w, opts)
  local fix = (opts or {}).fix == "1"
  local W, H = spec.width, spec.height
  local k = w / V
  local arm = 0.3
  local fs = {}
  -- Corner k's frame: origin at the corner, x inward from the side its
  -- column runs along, y along that side clockwise from the corner.
  local corners = {
    { m = { k, 0, 0, k, 0, 0 }, col = H, foot = W },        -- foot-left: up the left
    { m = { 0, -k, k, 0, 0, H }, col = W, foot = H },       -- top-left: right along the top
    { m = { -k, 0, 0, -k, W, H }, col = H, foot = W },      -- top-right: down the right
    { m = { 0, k, -k, 0, W, 0 }, col = W, foot = H },       -- foot-right: left along the foot
  }
  local block = { x0 = I.x0, y0 = I.y0, x1 = I.x1, y1 = I.y1 }
  for i, c in ipairs(corners) do
    local fw, fh = c.foot * arm / k, c.col * arm / k
    local f = affine(spec, c.m, fw, fh, block, { label = "corner " .. i, seed = seed_of(spec, i),
      tune = fix and { compose = { runners = 0 } } or nil })
    if f then fs[#fs + 1] = f end
  end
  -- The vine along each side's middle, between the corners' arms.
  local rails = {
    { m = { k, 0, 0, k, 0, 0 }, from = H * arm, to = H * (1 - arm) },
    { m = { 0, -k, k, 0, 0, H }, from = W * arm, to = W * (1 - arm) },
    { m = { -k, 0, 0, -k, W, H }, from = H * arm, to = H * (1 - arm) },
    { m = { 0, k, -k, 0, W, 0 }, from = W * arm, to = W * (1 - arm) },
  }
  local small = { compose = { hero_min = 9, hero_max = 12 } }
  for i, r in ipairs(rails) do
    if fix then r.from, r.to = r.from - w, r.to + w end
    if fix or r.to - r.from > 2 * w then
      local m = r.m
      local y0 = r.from / k
      local h = (r.to - r.from) / k
      local mm = { m[1], m[2], m[3], m[4], m[3] * y0 + m[5], m[4] * y0 + m[6] }
      local inv = invert(mm)
      fs[#fs + 1] = bare(spec, function(x, y) return Frames.apply(mm, x, y) end,
        function(x, y) return Frames.apply(inv, x, y) end, V + 40, h, V,
        { label = "rail " .. i, seed = seed_of(spec, 10 + i), density = fix and 0.5 or 0.35, tune = small })
    end
  end
  return fs
end

-- D: the band filled densely by the pinwheel's plants grown half as far
-- again into the margin and off the paper's edge, then cut along the
-- band's inner edge, with a rule there, as a pattern band's edge=border.
function ALTS.cut(spec, I, w)
  local fs = pinwheel(spec, I, w, 1.5, { edge = 0.5, density = 1.6, tune = { gesture = { edge = 0.3 } } })
  return fs, function(pt) cut_to_band(pt, spec.width, spec.height, I, true) end
end

-- Sets t[k] to v and returns what it was: the prototypes stand in for a
-- module's function while a page is painted.
local function swap(t, k, v)
  local was = t[k]
  t[k] = v
  return was
end

-- The options of a kind's alternative, "name:key=value,key=value".
local function parse_alt(s)
  local name, rest = s:match("^([^:]+):?(.*)$")
  local opts = {}
  for k, v in rest:gmatch("([%w_]+)=([^,]+)") do opts[k] = v end
  return name, opts
end

-- Paints `spec` with prototype `kind` ("name:options", parse_alt):
-- Frames.of gives the prototype's frames while the page is painted. Every
-- prototype takes clip=1, which cuts its paint to the band.
local function paint_alt(spec, kind)
  local name, opts = parse_alt(kind)
  local _, w = B.inner(spec, (spec.perimeter_width or 12) * MM)
  local W, H = spec.width, spec.height
  local I = { x0 = w, y0 = w, x1 = W - w, y1 = H - w }
  local fs, finish = ALTS[name](spec, I, w, opts)
  -- As a perimeter band (compose.lua): the band runs to the paper's top,
  -- past the top inset and the header clip; the frame title lies in the
  -- text block, which the band keeps clear of.
  spec.layout, spec.top_inset, spec.header_y, spec.frametitle = "surround", 0, nil, nil
  local of = swap(Frames, "of", function() return fs end)
  local ok, pt = pcall(Compose.page, spec)
  swap(Frames, "of", of)
  if not ok then error(pt, 0) end
  if finish then finish(pt) end
  if opts.clip == "1" then cut_to_band(pt, W, H, I, false) end
  return pt, w
end

-- ------------------------------------------------------------------
-- Surround fitted to its margins (issue 51): prototypes of how its plants
-- could follow a margin narrower than FIT, the widest at which the engine's
-- fixed measures (edge 16, gutter 9, the foot run 26 pt up, plant.bend_radius,
-- compose.hero_min) still hold, and of where its top could lie under a frame
-- title. Kinds "surround:KEY=VALUE,...":
--   margin=scale  each plant grown in a page 1/k as large and scaled by k =
--                 its narrower margin / FIT, stems, leaves and blooms alike
--   margin=adapt  the measures alone times k; leaves and sprays full size
--   top=beside    the upper plant's foot lowered under the header clip, so
--                 it runs beside the title
--   top=above     its foot in the room between the top inset and the title,
--                 and the clip raised to the inset; beside where that room
--                 is under TOP_LEAST
--   even=1        the foot run and the side stem kept equally far from the
--                 paper, and the side stem out of the text block, on the
--                 plants margin= changes; even=all on all
-- k is at least K_LEAST. A foot under FOOT_LEAST or a top under TOP_LEAST
-- holds no stem and does not set k: a slide's text block runs down to the
-- paper's foot, and the foot is laid over it as today, and top=above then
-- lays the top beside the title. A plant whose margins are at least FIT is the engine's own.

local FIT, K_LEAST, FOOT_LEAST, TOP_LEAST = 70, 0.4, 6 * MM, 4 * MM
-- How far even= keeps the stems' edge from the paper, pt at k = 1.
local EVEN = 12

-- `spec` measured in units of k pt: the page a plant scaled by k grows in.
local function shrink(spec, k)
  local s = copy(spec)
  local function boxes(list)
    local out = {}
    for i, b in ipairs(list or {}) do
      out[i] = b.x0 and { x0 = b.x0 / k, y0 = b.y0 / k, x1 = b.x1 / k, y1 = b.y1 / k } or { b[1] / k, b[2] / k, b[3] / k, b[4] / k }
    end
    return out
  end
  for _, key in ipairs({ "width", "height", "header_y", "header_right", "frametitle_height", "body_top", "top_inset" }) do
    s[key] = spec[key] and spec[key] / k
  end
  s.text = boxes({ spec.text })[1]
  s.lines, s.reserve = spec.lines and boxes(spec.lines), boxes(spec.reserve)
  return s
end

-- Tune `t` with `add` ({ section = { key = value } }) laid over it.
local function tuned(t, add)
  local out = copy(t or {})
  for sec, keys in pairs(add) do
    out[sec] = copy(out[sec] or {})
    for key, v in pairs(keys) do out[sec][key] = v end
  end
  return out
end

-- The two frames of `spec` (as compose.lua hands it to Frames.of) under
-- `opts`; `of` is the engine's Frames.of.
local function fit_frames(spec, opts, of)
  local T = require("flora.tune")
  local H, t = spec.height, spec.text
  local inset = spec.top_inset or 0
  local clip_y = spec.frametitle and spec.header_y and spec.header_y - T.gesture.header_gap
  local out = {}
  for i = 1, 2 do
    local col = i == 1 and t.x0 or spec.width - t.x1
    local foot = i == 1 and t.y0 or H - inset - t.y1
    local k = 1
    if opts.margin then
      k = math.min(k, col / FIT)
      if foot >= (i == 1 and FOOT_LEAST or TOP_LEAST) then k = math.min(k, foot / FIT) end
      k = math.max(k, K_LEAST)
    end
    local s, zoom = copy(spec), opts.margin == "scale" and k or 1
    local even = opts.even and (k < 1 or opts.even == "all") and EVEN * (zoom == 1 and k or 1)
    -- The clip cuts the upper plant's foot unless it runs under it: 18 pt,
    -- as on the presentation theme's own pages. `depth` is how far under
    -- its frame's edge the foot runs (plant.foot_run).
    if i == 2 and clip_y and (opts.top == "beside" or opts.top == "above" and foot < TOP_LEAST) then
      local depth = even and even + T.plant.root_width / 2 + 4 or 16 * (zoom == 1 and k or 1) + 10
      s.top_inset = math.max(inset, H - clip_y + 18 - depth * zoom)
    end
    if zoom < 1 then s = shrink(s, zoom) end
    if k < 1 and zoom == 1 then
      s.edge, s.gutter = 16 * k, 9 * k
      s.tune = tuned(s.tune, { compose = { hero_min = 28 * k, hero_max = 80 * k },
        plant = { bend_radius = T.plant.bend_radius * k, lookahead = T.plant.lookahead * k, bend_ease = T.plant.bend_ease * k } })
    end
    if zoom < 1 then s.tune = tuned(s.tune, { gesture = { header_gap = T.gesture.header_gap / zoom } }) end
    local f = of(s)[i]
    if f then
      if not f.spec.tune then f.spec.tune = s.tune end
      f.spec.even = even or nil
      local m = f.map
      f.map = { m[1] * zoom, m[2] * zoom, m[3] * zoom, m[4] * zoom, m[5] * zoom, m[6] * zoom }
      f.fn = function(x, y) return Frames.apply(f.map, x, y) end
      out[#out + 1] = f
    end
  end
  return out
end

-- Paints `spec` as surround under the options in `kind` (after "surround:").
local function paint_fit(spec, kind)
  local _, opts = parse_alt("fit:" .. kind)
  spec.layout = "surround"
  if opts.top == "above" and spec.header_y and spec.height - spec.top_inset - spec.text.y1 >= TOP_LEAST then
    spec.tune = tuned(spec.tune, { gesture = { header_gap = spec.header_y - (spec.height - spec.top_inset) } })
  end
  local Layout, Plant, T = require("flora.layout"), require("flora.plant"), require("flora.tune")
  local of, margins, main, runners = Frames.of, Layout.margins, Plant.main, Layout.runners
  swap(Frames, "of", function(s) return fit_frames(s, opts, of) end)
  -- The foot run's lower edge lies 1 pt over m.y0 less half the stem's
  -- width; plant.main's soft limit holds the side stem's centre 3 pt or
  -- more over paper_pad.
  swap(Layout, "margins", function(s)
    local m = margins(s)
    if s.even then
      local half = T.plant.root_width / 2
      m.y0, m.paper_pad, m.text_pad = s.even + half - 2, s.even + half - 3, s.text.x0 - half - 1
    end
    return m
  end)
  -- The same soft limit on the text's side, above the foot; where the text
  -- block leaves no foot it eases in over the corner, which lies over the
  -- block.
  swap(Plant, "main", function(rng, m, ...)
    local st, corner, cap = main(rng, m, ...)
    if m.text_pad then
      for _, q in ipairs(st.pts) do
        local d = m.text_pad - q[1]
        local on = m.foot > m.y0 and (q[2] > m.foot and 1 or 0) or G.smoothstep(m.y0 + 14, m.y0 + 100, q[2])
        q[1] = q[1] + (m.text_pad - 0.5 * (d + math.sqrt(d * d + 36)) - q[1]) * on
      end
      local again = Plant.stem(st.pts, st.w0, st.w1)
      st.cum, st.len = again.cum, again.len
    end
    return st, corner, cap
  end)
  swap(Layout, "runners", function(rng, m, ...)
    local list = runners(rng, m, ...)
    if m.text_pad then
      for _, st in ipairs(list) do for _, q in ipairs(st.pts) do q[2] = math.max(q[2], m.y0) end end
    end
    return list
  end)
  local ok, pt = pcall(Compose.page, spec)
  Frames.of, Layout.margins, Plant.main, Layout.runners = of, margins, main, runners
  if not ok then error(pt, 0) end
  return pt
end

-- ------------------------------------------------------------------
-- Sets

-- A page to render: { row, col, paper, wmm, titled, kind, margins, crop,
-- edge, backdrop } where kind is a layout (perimeter, surround), "vine"
-- (layout=perimeter with flora, perimeterflora=vine), "band:<pattern>" or
-- "alt:<prototype>"; crop names the part shown enlarged (crop_box).
local function item(row, col, paper, wmm, titled, kind, margins, crop, edge, backdrop)
  return { row = row, col = col, paper = paper_of(paper), wmm = wmm, titled = titled, kind = kind, margins = margins, crop = crop,
    edge = edge, backdrop = backdrop }
end

-- A part of the page to show enlarged: the top's or the foot's centre, or
-- the top-left, top-right or foot-left corner, or the frame title's left
-- end, as a box in pt.
local function crop_box(name, W, H)
  local a = 0.17 * W
  if name == "top" then return { W / 2 - a, H - a * 0.55, W / 2 + a, H }
  elseif name == "foot" then return { W / 2 - a, 0, W / 2 + a, a * 0.55 }
  elseif name == "corner" then return { 0, H - a * 0.55, a, H }
  elseif name == "topright" then return { W - a, H - a * 0.55, W, H }
  elseif name == "footleft" then return { 0, 0, a, a * 0.55 }
  elseif name == "titleleft" then return { 0, H - a * 0.8, a * 1.45, H }
  elseif name == "footright" then return { W - a, 0, W, a * 0.55 }
  elseif name == "footthird" then return { W * 0.3 - a / 2, 0, W * 0.3 + a / 2, a * 0.55 }
  elseif name == "leftthird" then return { 0, H * 0.3 - a * 0.275, a, H * 0.3 + a * 0.275 } end
  return nil
end

local SETS = {}

-- Today's layout=perimeter and surround with flora: three papers, three
-- widths, with and without a title; and the band asked under fixed margins.
function SETS.measure()
  local out = {}
  for _, kind in ipairs({ "perimeter", "surround" }) do
    for _, p in ipairs(B.PAPERS) do
      for _, wmm in ipairs(B.WIDTHS) do
        for _, titled in ipairs({ true, false }) do
          out[#out + 1] = item(string.format("%s %s", kind, p[1]), string.format("%d mm%s", wmm, titled and " title" or ""), p[1], wmm, titled, kind)
        end
      end
    end
  end
  -- The control: margins held at 20 mm while the band asked changes. A
  -- layout that follows the band paints these three differently.
  for _, wmm in ipairs(B.WIDTHS) do
    out[#out + 1] = item("perimeter 16:9, margins 20 mm", wmm .. " mm", "16:9", wmm, false, "perimeter", { 20, 20, 20, 20 })
  end
  return out
end

-- (1) The prototypes side by side, 16:9 with a title, 12 mm, beside today's.
function SETS.alts()
  local out = { item("16:9, 12 mm, title", "today (perimeter)", "16:9", 12, true, "perimeter") }
  for _, a in ipairs(ALT_ORDER) do out[#out + 1] = item("16:9, 12 mm, title", ALTS.label[a], "16:9", 12, true, kind_of(a)) end
  return out
end

-- (2) Each prototype at 8, 12 and 18 mm.
function SETS.widths()
  local out = {}
  for _, a in ipairs(ALT_ORDER) do
    for _, wmm in ipairs(B.WIDTHS) do out[#out + 1] = item(ALTS.label[a], wmm .. " mm", "16:9", wmm, true, kind_of(a)) end
  end
  return out
end

-- (3) Each prototype on 4:3 and A4.
function SETS.papers()
  local out = {}
  for _, a in ipairs(ALT_ORDER) do
    for _, p in ipairs({ "4:3", "A4" }) do out[#out + 1] = item(ALTS.label[a], p .. ", 12 mm", p, 12, true, kind_of(a)) end
  end
  return out
end

-- (4) Each prototype beside the pattern band (kikko) at the same width.
function SETS.band()
  local out = {}
  for _, a in ipairs(ALT_ORDER) do
    out[#out + 1] = item(ALTS.label[a], "flora", "16:9", 12, true, kind_of(a))
    out[#out + 1] = item(ALTS.label[a], "kikko", "16:9", 12, true, "band:kikko")
  end
  return out
end

-- (5) Margins of 25/10/8/12 mm round a 12 mm band, which narrows to the
-- foot's margin less the gap: the same all round.
function SETS.margins()
  local m = { 25, 10, 8, 12 }
  local out = {
    item("margins 25/10/8/12, 12 mm asked", "today (perimeter)", "16:9", 12, true, "perimeter", m),
    item("margins 25/10/8/12, 12 mm asked", "kikko", "16:9", 12, true, "band:kikko", m),
  }
  for _, a in ipairs(ALT_ORDER) do out[#out + 1] = item("margins 25/10/8/12, 12 mm asked", ALTS.label[a], "16:9", 12, true, kind_of(a), m) end
  return out
end

-- C before and after its fix, at 12 and 18 mm.
function SETS.cfix()
  local out = {}
  for _, wmm in ipairs({ 12, 18 }) do
    out[#out + 1] = item(wmm .. " mm", "C as first drawn", "16:9", wmm, true, "alt:corners")
    out[#out + 1] = item(wmm .. " mm", "C fixed", "16:9", wmm, true, "alt:corners:fix=1")
  end
  return out
end

-- The vine (the engine's) and the three prototypes at their best, 12 mm.
function SETS.choice()
  return {
    item("16:9, 12 mm, frame title", "B vine (default)", "16:9", 12, true, "vine"),
    item("16:9, 12 mm, frame title", "A wreath", "16:9", 12, true, "alt:wreath"),
    item("16:9, 12 mm, frame title", "C corners", "16:9", 12, true, "alt:corners:fix=1"),
    item("16:9, 12 mm, frame title", "D cut", "16:9", 12, true, "alt:cut"),
  }
end

-- The vine as the engine draws it (perimeterflora=vine) on one paper: rows
-- of frame title x edge x backdrop, columns of band width and the kikko
-- band beside it at 12 mm.
local function vine_sheet(paper)
  return function()
    local out = {}
    for _, titled in ipairs({ true, false }) do
      for _, edge in ipairs({ "cell", "border" }) do
        for _, bd in ipairs({ "light", "dark" }) do
          local row = string.format("%s, %s, edge=%s, %s", paper, titled and "frame title" or "no title", edge, bd)
          for _, wmm in ipairs({ 6, 8, 12, 18 }) do
            out[#out + 1] = item(row, wmm .. " mm", paper, wmm, titled, "vine", nil, nil, edge, bd)
          end
          out[#out + 1] = item(row, "kikko, 12 mm", paper, 12, titled, "band:kikko", nil, nil, edge, bd)
        end
      end
    end
    return out
  end
end
SETS["vine-16:9"], SETS["vine-4:3"], SETS["vine-A4"] = vine_sheet("16:9"), vine_sheet("4:3"), vine_sheet("A4")

-- The vine's root in the foot-left corner, enlarged, at each width on each
-- paper, with the whole page.
function SETS.vineroot()
  local out = {}
  for _, p in ipairs({ "16:9", "4:3", "A4" }) do
    for _, wmm in ipairs({ 6, 12, 18 }) do
      out[#out + 1] = item(p .. ", " .. wmm .. " mm", "page", p, wmm, true, "vine")
      out[#out + 1] = item(p .. ", " .. wmm .. " mm", "foot-left corner", p, wmm, true, "vine", nil, "footleft")
      out[#out + 1] = item(p .. ", " .. wmm .. " mm", "top-right corner", p, wmm, true, "vine", nil, "topright")
    end
  end
  return out
end

-- The narrowest bands: 5 to 8 mm asked, and a 12 mm band in margins of
-- 25/10/8/12 mm, which narrows to 4.8 mm.
function SETS.vinewidth()
  local out = {}
  for _, wmm in ipairs({ 5, 6, 7, 8 }) do out[#out + 1] = item("16:9", wmm .. " mm", "16:9", wmm, true, "vine") end
  out[#out + 1] = item("16:9", "12 mm in margins 25/10/8/12", "16:9", 12, true, "vine", { 25, 10, 8, 12 })
  return out
end

-- The vine and surround on each paper at 6, 12 and 18 mm, with a title,
-- for timing (pages.tsv's secs; give SEEDS as 11,11,11 to time each page
-- three times).
function SETS.timing()
  local out = {}
  for _, p in ipairs({ "16:9", "4:3", "A4" }) do
    for _, wmm in ipairs({ 6, 12, 18 }) do
      out[#out + 1] = item(p .. " " .. wmm .. " mm", "vine", p, wmm, true, "vine")
      out[#out + 1] = item(p .. " " .. wmm .. " mm", "surround", p, wmm, true, "surround")
    end
  end
  return out
end

-- The vine at each density (band.lua's DENSITIES) on 16:9 at 6, 12 and
-- 18 mm, light and dark, and at 12 mm with edge=border and on 4:3 and A4.
-- Kinds "vine:density=NAME[,form=FORM]" (perimeterdensity, perimeterflora).
local DENSITIES = { "dense", "open", "sparse" }
function SETS.density()
  local out = {}
  for _, d in ipairs(DENSITIES) do
    local kind = "vine:density=" .. d
    for _, bd in ipairs({ "light", "dark" }) do
      for _, wmm in ipairs({ 6, 12, 18 }) do
        out[#out + 1] = item(d .. ", 16:9, " .. bd, wmm .. " mm", "16:9", wmm, true, kind, nil, nil, nil, bd)
      end
    end
    out[#out + 1] = item(d .. ", 12 mm", "16:9, edge=border", "16:9", 12, true, kind, nil, nil, "border")
    out[#out + 1] = item(d .. ", 12 mm", "4:3", "4:3", 12, true, kind)
    out[#out + 1] = item(d .. ", 12 mm", "A4", "A4", 12, true, kind)
  end
  return out
end

-- The narrowest bands at each density, 6 to 10 mm on 16:9, for the share
-- of solid ink (summary.md) that sets the narrowest band flora takes.
function SETS.densitywidth()
  local out = {}
  for _, d in ipairs(DENSITIES) do
    for _, wmm in ipairs({ 6, 7, 8, 9, 10 }) do out[#out + 1] = item(d, wmm .. " mm", "16:9", wmm, true, "vine:density=" .. d) end
  end
  return out
end

-- The three forms (perimeterflora) side by side at 12 mm on each paper.
local FORMS = { "vine", "pinwheel", "corners" }
function SETS.forms()
  local out = {}
  for _, p in ipairs({ "16:9", "4:3", "A4" }) do
    for _, f in ipairs(FORMS) do out[#out + 1] = item(p .. ", 12 mm", f, p, 12, true, "vine:form=" .. f) end
  end
  return out
end

-- One form at 6, 8, 12 and 18 mm on 16:9, light and dark, edge=cell and
-- border, beside the kikko band.
local function form_sheet(form)
  return function()
    local out = {}
    for _, wmm in ipairs({ 6, 8, 12, 18 }) do
      for _, c in ipairs({ { "light", "cell" }, { "dark", "cell" }, { "light", "border" }, { "dark", "border" } }) do
        out[#out + 1] = item(form .. ", " .. wmm .. " mm", c[1] .. ", edge=" .. c[2], "16:9", wmm, true, "vine:form=" .. form, nil, nil, c[2], c[1])
      end
      out[#out + 1] = item(form .. ", " .. wmm .. " mm", "kikko", "16:9", wmm, true, "band:kikko")
    end
    return out
  end
end
SETS["form-pinwheel"], SETS["form-corners"] = form_sheet("pinwheel"), form_sheet("corners")

-- Each form at each density, 16:9, 12 mm.
function SETS.formdensity()
  local out = {}
  for _, f in ipairs(FORMS) do
    for _, d in ipairs(DENSITIES) do out[#out + 1] = item(f, d, "16:9", 12, true, "vine:form=" .. f .. ",density=" .. d) end
  end
  return out
end

-- Where the new forms' stems meet, enlarged, as first drawn (the
-- prototypes A and C, ALTS above) and as the engine draws them: the
-- pinwheel's corners (where one plant's foot meets the other's side) and
-- the corners' joins of a side's vine to a corner's arms, at 12 and 18 mm.
function SETS.seams()
  local out = {}
  for _, wmm in ipairs({ 12, 18 }) do
    for _, c in ipairs({ { "pinwheel", "footright", "alt:wreath" }, { "pinwheel", "corner", "alt:wreath" },
      { "corners", "footthird", "alt:corners:fix=1" }, { "corners", "leftthird", "alt:corners:fix=1" } }) do
      local row = c[1] .. ", " .. wmm .. " mm, " .. c[2]
      out[#out + 1] = item(row, "first drawn", "16:9", wmm, true, c[3], nil, c[2])
      out[#out + 1] = item(row, "as built", "16:9", wmm, true, "vine:form=" .. c[1], nil, c[2])
    end
  end
  return out
end

-- corners in wide bands: 16:9 at 24, 27, 30, 34 and 40 mm and 4:3 at 28,
-- 30 and 40 mm, with a title.
function SETS.cornerswide()
  local out = {}
  for _, c in ipairs({ { "16:9", { 24, 27, 30, 34, 40 } }, { "4:3", { 28, 30, 40 } } }) do
    for _, wmm in ipairs(c[2]) do out[#out + 1] = item("corners, " .. c[1], wmm .. " mm", c[1], wmm, true, "vine:form=corners") end
  end
  return out
end

-- Each form at each density, 12 mm, on each paper; and each form at 6, 12,
-- 18 and 40 mm on A4, dense: the CPU seconds a page takes (pages.tsv's
-- secs; give SEEDS as 11,11,11 to time each page three times).
function SETS.formtime()
  local out = {}
  for _, p in ipairs({ "16:9", "4:3", "A4" }) do
    for _, f in ipairs(FORMS) do
      for _, d in ipairs(DENSITIES) do out[#out + 1] = item(p .. ", " .. f, d, p, 12, true, "vine:form=" .. f .. ",density=" .. d) end
    end
  end
  return out
end

function SETS.formtimewidth()
  local out = {}
  for _, f in ipairs(FORMS) do
    for _, wmm in ipairs({ 6, 12, 18, 40 }) do out[#out + 1] = item("A4, " .. f, wmm .. " mm", "A4", wmm, true, "vine:form=" .. f) end
  end
  return out
end

-- One form at each density at 6, 8, 12 and 18 mm on 16:9, with a title: a
-- form's scale before and after (OPTS formscale=).
local function form_scale(form)
  return function()
    local out = {}
    for _, d in ipairs(DENSITIES) do
      for _, wmm in ipairs({ 6, 8, 12, 18 }) do
        out[#out + 1] = item(form .. ", " .. d, wmm .. " mm", "16:9", wmm, true, "vine:form=" .. form .. ",density=" .. d)
      end
    end
    return out
  end
end
SETS["scale-pinwheel"], SETS["scale-corners"] = form_scale("pinwheel"), form_scale("corners")

-- The narrowest bands for pinwheel and corners at each density, 6 to 10 mm
-- on 16:9, for the share of solid ink (summary.md); formwidth-FORM takes
-- one form.
local function form_width(forms)
  return function()
    local out = {}
    for _, f in ipairs(forms) do
      for _, d in ipairs(DENSITIES) do
        for _, wmm in ipairs({ 6, 7, 8, 9, 10 }) do
          out[#out + 1] = item(f .. ", " .. d, wmm .. " mm", "16:9", wmm, true, "vine:form=" .. f .. ",density=" .. d)
        end
      end
    end
    return out
  end
end
SETS.formwidth = form_width({ "pinwheel", "corners" })
SETS["formwidth-pinwheel"], SETS["formwidth-corners"] = form_width({ "pinwheel" }), form_width({ "corners" })

-- Surround today and under the prototypes above: the columns of the sheets
-- of the margins' rules and of the top's.
local MARGIN_RULES = { { "today", "surround" }, { "scale", "surround:margin=scale,even=1" }, { "adapt", "surround:margin=adapt,even=1" } }
local TOP_RULES = { { "today", "surround" }, { "beside", "surround:top=beside" }, { "above", "surround:margin=scale,even=1,top=above" } }

-- A slide's measured page, its title and lines (tests/fixtures/slides).
local function slide(name)
  return function()
    local f = assert(io.open("tests/fixtures/slides/" .. name .. ".lua"))
    local spec = require("flora.serial").decode(f:read("a"))
    f:close()
    spec.pattern, spec.ornaments = nil, {}
    spec.top_inset = spec.tune and spec.tune.gesture.top_inset or 0
    return spec
  end
end

-- A 16:9 slide of a presentation theme, titled or not, as its class and
-- theme measure it: margins of 25 and `right` mm, the text block down to the
-- paper's foot, the title in a box of its own at its top.
local function theme_slide(titled, right)
  return function()
    local spec = page(paper_of("16:9"), 12, titled, { 25.1, right, 1.4, 5.63 })
    local t = spec.text
    spec.header, spec.top_inset, spec.reserve = "margin", 20, {}
    spec.lines = { { x0 = t.x0, y0 = t.y1 - 137, x1 = t.x0 + 210, y1 = t.y1 - 128 }, { x0 = t.x0, y0 = t.y1 - 151, x1 = t.x0 + 170, y1 = t.y1 - 142 } }
    if titled then
      table.insert(spec.lines, 1, { x0 = t.x0, y0 = t.y1 - 41, x1 = t.x0 + 101, y1 = t.y1 - 28 })
      spec.frametitle_height, spec.header_right = 52, t.x0 + 101
    end
    spec.tune = { plant = { root = 0.78, root_width = 2.2, tip_width = 1.2, stem_brush = 0.5, end_taper = 0.06, fork_ratio = 0.8 },
      gesture = { edge = 0.10, top_inset = 20, header_clip = 1, header_gap = 12 }, compose = { hero_shift = 21 } }
    return spec
  end
end

-- The theme's slide under each rule, titled or not, with its own right
-- margin of 10 mm and with one as wide as the left: which pages the rules
-- leave as they are (pages.tsv's md5).
SETS["surround-theme"] = function()
  local out = {}
  for _, right in ipairs({ 10, 25.1 }) do
    for _, titled in ipairs({ true, false }) do
      for _, c in ipairs({ { "today", "surround" }, { "A", "surround:margin=scale,even=1,top=above" }, { "B", "surround:margin=adapt,even=1,top=beside" } }) do
        local it = item(string.format("25/%g mm%s", right, titled and ", title" or ""), c[1], "16:9", right, titled, c[2])
        it.slide, it.unbanded = theme_slide(titled, right), true
        out[#out + 1] = it
      end
    end
  end
  return out
end

-- What to choose between: the margins' and the top's rules together, on
-- the pages that go wrong today and on a theme's.
SETS["surround-choice"] = function()
  local out = {}
  local cols = {
    { "I dag", "surround" },
    { "A: hela plantan skalas, topp över rubriken", "surround:margin=scale,even=1,top=above" },
    { "B: bara måtten anpassas, topp bredvid", "surround:margin=adapt,even=1,top=beside" },
  }
  for _, r in ipairs({
    { "16:9, rubrik, 12 mm", "16:9", 12, true, nil, slide("m12_t1_169") },
    { "16:9, temat (25/10 mm), rubrik", "16:9", 10, true, nil, theme_slide(true, 10) },
    { "16:9, 12 mm", "16:9", 12, false, { 12, 12, 12, 12 } },
    { "16:9, 25/10/8/12 mm", "16:9", 8, false, { 25, 10, 8, 12 } },
    { "A4, rubrik, 16 mm", "A4", 16, true, { 16, 16, 16, 16 } },
    { "A4, 12 mm", "A4", 12, false, { 12, 12, 12, 12 } },
  }) do
    for _, c in ipairs(cols) do
      local it = item(r[1], c[1], r[2], r[3], r[4], c[2], r[5])
      it.slide, it.unbanded = r[6], true
      out[#out + 1] = it
    end
  end
  return out
end

-- The margins' rules over even margins of 5 to 30 mm, without a title.
SETS["surround-margins"] = function()
  local out = {}
  for _, p in ipairs({ "16:9", "4:3", "A4" }) do
    for _, mm in ipairs({ 5, 6, 8, 10, 12, 16, 20, 25, 30 }) do
      for _, r in ipairs(MARGIN_RULES) do
        out[#out + 1] = item(p .. ", margins " .. mm .. " mm", r[1], p, mm, false, r[2], { mm, mm, mm, mm })
      end
    end
  end
  return out
end

-- The top's rules under a frame title, at margins of 12 to 30 mm.
SETS["surround-top"] = function()
  local out = {}
  for _, p in ipairs({ "16:9", "4:3", "A4" }) do
    for _, mm in ipairs({ 12, 16, 22, 30 }) do
      for _, r in ipairs(TOP_RULES) do
        out[#out + 1] = item(p .. ", title, margins " .. mm .. " mm", r[1], p, mm, true, r[2], { mm, mm, mm, mm })
      end
    end
  end
  return out
end

-- The other layouts that grow in a margin, at even margins of 12, 16 and
-- 25 mm: whether the fixed measures cross the text there too.
SETS["surround-class"] = function()
  local out = {}
  for _, p in ipairs({ "16:9", "A4" }) do
    for _, l in ipairs({ "left", "right", "centered", "split", "flank" }) do
      for _, mm in ipairs({ 12, 16, 25 }) do
        out[#out + 1] = item(p .. ", " .. l, mm .. " mm", p, mm, false, l, { mm, mm, mm, mm })
      end
    end
  end
  return out
end

-- How close the page's main stems come to the paper on the sides and along
-- the foot or top, and how far into the text block they reach (0: not at
-- all), in pt on the paper: `fn` paints the page of `spec`. Nothing is
-- known of a page grown without a frame map (layout=left).
local function stem_reach(spec, fn)
  local Plant = require("flora.plant")
  local main, on_frame = Plant.main, spec.on_frame
  local W, H, t = spec.width, spec.height, copy(spec.text)
  local frame, stems = nil, {}
  spec.on_frame = function(f) frame = f end
  swap(Plant, "main", function(...)
    local st, corner, cap = main(...)
    if frame and frame.map then stems[#stems + 1] = { st, frame.map } end
    return st, corner, cap
  end)
  local ok, pt = pcall(fn)
  Plant.main, spec.on_frame = main, on_frame
  if not ok then error(pt, 0) end
  -- Read once the page is painted: a prototype moves the stem's points.
  local r = { side = math.huge, foot = math.huge, text = 0 }
  for _, s in ipairs(stems) do
    local st, m = s[1], s[2]
    for i, q in ipairs(st.pts) do
      local x, y = Frames.apply(m, q[1], q[2])
      local w = Plant.width_at(st, st.cum[i]) / 2 * math.abs(m[1] + m[2])
      local dx, dy = math.min(x, W - x) - w, math.min(y, H - y) - w
      if dx < dy then r.side = math.min(r.side, dx) else r.foot = math.min(r.foot, dy) end
      r.text = math.max(r.text, math.min(x - t.x0, t.x1 - x, y - t.y0, t.y1 - y) + w)
    end
  end
  return pt, r
end

-- ------------------------------------------------------------------

local outdir, setname, seeds_arg, opts_arg = arg[1], arg[2], arg[3], arg[4]
if not (outdir and setname) or not SETS[setname] then
  local names = {}
  for k in pairs(SETS) do names[#names + 1] = k end
  table.sort(names)
  io.stderr:write("usage: texlua tools/frame_flora.lua OUTDIR SET [SEEDS [OPTS]]; SET is one of " .. table.concat(names, ", ") .. "\n")
  os.exit(2)
end
for form, factor in (opts_arg or ""):gmatch("formscale=(%a+):([%d.]+)") do Band.FORM_SCALE[form] = assert(tonumber(factor)) end
local seeds = {}
for s in (seeds_arg or "11"):gmatch("[^,]+") do seeds[#seeds + 1] = assert(tonumber(s), "a seed must be a number: " .. s) end

local tsv = assert(io.open(outdir .. "/pages.tsv", "w"))
local cols = { "file", "row", "col", "kind", "paper", "W", "H", "tx0", "ty0", "tx1", "ty1", "title", "reserve", "band_mm", "band_pt", "seed", "md5", "secs", "crop", "backdrop", "stem_side", "stem_foot", "stem_text", "lines" }
tsv:write(table.concat(cols, "\t"), "\n")
local function box(b) return b and string.format("%.2f,%.2f,%.2f,%.2f", b[1], b[2], b[3], b[4]) or "" end
local function reach(v) return v and v < math.huge and string.format("%.1f", v) or "" end
local n = 0
for _, it in ipairs(SETS[setname]()) do
  for _, seed in ipairs(seeds) do
    n = n + 1
    local spec
    local pattern = it.kind:match("^band:(.+)$")
    if pattern then
      spec = B.spec(pattern, it.wmm, it.paper, it.edge == "border" and "border" or false, it.backdrop or "light", it.margins)
      if not it.titled then spec.frametitle, spec.lines, spec.header_y, spec.header, spec.reserve = nil, nil, nil, nil, {} end
    else
      spec = it.slide and it.slide() or page(it.paper, it.wmm, it.titled, it.margins, it.edge, it.backdrop)
    end
    spec.seed = seed
    local t = { spec.text.x0, spec.text.y0, spec.text.x1, spec.text.y1 }
    local title = it.titled and spec.lines and spec.lines[1]
    local reserve = spec.reserve and spec.reserve[1]
    local lines = {}
    for _, l in ipairs(spec.lines or {}) do if l ~= title then lines[#lines + 1] = box({ l.x0, l.y0, l.x1, l.y1 }) end end
    local t0 = os.clock()
    Paint.reset_resources()
    local pt, laid, stem
    local alt = it.kind:match("^alt:(.+)$")
    local fit = it.kind:match("^surround:(.+)$")
    if alt then
      pt, laid = paint_alt(spec, alt)
    elseif fit then
      pt, stem = stem_reach(spec, function() return paint_fit(spec, fit) end)
      laid = it.wmm * MM
    else
      local vopts = it.kind:match("^vine:(.+)$")
      if it.kind == "vine" or vopts then
        spec.layout, spec.perimeter_flora = "perimeter", "vine"
        spec.perimeter_density = vopts and vopts:match("density=(%w+)") or nil
        spec.perimeter_flora = vopts and vopts:match("form=(%w+)") or "vine"
      elseif not pattern then
        spec.layout = it.kind
      end
      pt, stem = stem_reach(spec, function() return Compose.page(spec) end)
      local _, w = B.inner(spec, it.wmm * MM)
      laid = w
    end
    local secs = os.clock() - t0
    if it.unbanded then laid = 0 end
    local file = string.format("p%03d", n)
    Pdf.write(outdir .. "/" .. file .. ".pdf", pt, spec.width, spec.height)
    tsv:write(table.concat({ file, it.row, it.col, it.kind, it.paper[1], string.format("%.3f", spec.width), string.format("%.3f", spec.height),
      string.format("%.3f", t[1]), string.format("%.3f", t[2]), string.format("%.3f", t[3]), string.format("%.3f", t[4]),
      title and box({ title.x0, title.y0, title.x1, title.y1 }) or "", box(reserve), tostring(it.wmm), string.format("%.3f", laid),
      tostring(seed), md5.sumhexa(pt:body()), string.format("%.2f", secs),
      box(crop_box(it.crop, spec.width, spec.height)), it.backdrop or "light",
      reach(stem and stem.side), reach(stem and stem.foot), reach(stem and stem.text), table.concat(lines, ";") }, "\t"), "\n")
    io.stderr:write(string.format("frame_flora: %s %s | %s | seed %d: %.1f s\n", file, it.row, it.col, seed, secs))
  end
end
tsv:close()
