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
-- surround-top, surround-theme and surround-cases (surround in even
-- margins, under a title, on a theme's slide and in a few of each) and
-- surround-class (the other margin layouts), margin-fit (every layout but
-- surround at 8 to 40 mm) and margin-cases (a few of those pages); edge-stems
-- and edge-foot (how the main stems lie as the margins, or the foot alone,
-- grow, nothing painted), edge-corners (the stems over side by foot, for
-- their sharpest corner, `turn`), edge-fit (every layout at 20 to 40 mm),
-- edge-cases and fold-cases (a few corners); foot-fit, a line at the very
-- foot of the text over a low one (the ink on the lines); and ring-fit and
-- ring-stems (wreath and scrollwork round titles of every width, high and low
-- on the page, over a line at the foot or none; painted, or the stems alone)
-- and ring-cases (a few of those pages); and title-fit (layout=title over a
-- line of three widths, 6 to 25 mm under the paper's top and mid-page), and
-- narrow-fit (the fitted layouts in sides of 6 to 12 mm, over a full foot and
-- a low one).
-- SEEDS (default 11) is a comma-separated list of seeds. Writes
-- OUTDIR/<page>.pdf for each page
-- and OUTDIR/pages.tsv, one line a page: its sheet row and column labels,
-- the paper (pt), the text block, the frame title's and the reservation's
-- boxes, the band asked (mm) and laid (pt), the seed, the md5 of the body,
-- the seconds it took, the part shown enlarged, the backdrop, how near the
-- main stems come to the paper's sides and its foot or top and how far they
-- reach into the text block (pt), how far the paint runs off the paper (pt,
-- under 0 inside it), and the measured text lines. OPTS is a
-- comma-separated list of only=LAYOUT, paper=NAME, mm=N and wide=1
-- or 0, which take the pages of one layout, one paper, one margin or band
-- and those titled (or with lines as wide as the block) or not, col=NAME (margin-cases, edge-*, ring-*) and formscale=FORM:FACTOR, which lays Band.FORM_SCALE's factor for FORM
-- over the engine's, to try a scale before it is set there.
--
-- The pages are tests/pattern_perimeter.lua's (M.spec): the text block the
-- band + 4 mm in from every edge, or given margins; with a title, a frame
-- title in the block's top 16 pt, the theme's 20 pt top inset and header
-- clip, and a reservation in the top band's right half.

package.path = "./lua/?.lua;" .. package.path
require("flora.tune").gilt_dpi = 100

local B = dofile("tests/pattern_perimeter.lua")
local Surround = dofile("tests/surround_page.lua")
local Band = require("flora.band")
local Compose = require("flora.compose")
local Frames = require("flora.frames")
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
  if name == "lowleft" then return { 0, 0, 0.45 * W, 0.45 * W }
  elseif name == "highleft" then return { 0, H - 0.45 * W, 0.45 * W, H }
  elseif name == "top" then return { W / 2 - a, H - a * 0.55, W / 2 + a, H }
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

-- The theme's slide, titled or not, with its own right margin of 10 mm and
-- with one as wide as the left.
SETS["surround-theme"] = function()
  local out = {}
  for _, right in ipairs({ 10, 25.1 }) do
    for _, titled in ipairs({ true, false }) do
      local it = item(string.format("25/%g mm", right), titled and "title" or "no title", "16:9", right, titled, "surround")
      it.slide, it.unbanded = function() return Surround.theme(titled, right) end, true
      out[#out + 1] = it
    end
  end
  return out
end

-- Surround in narrow and uneven margins and under a title, and on a
-- theme's slide.
SETS["surround-cases"] = function()
  local out = {}
  for _, r in ipairs({
    { "16:9, rubrik, 12 mm", "16:9", 12, true, nil, slide("m12_t1_169") },
    { "16:9, rubrik, 30 mm", "16:9", 30, true, { 30, 30, 30, 30 } },
    { "16:9, temat (25/10 mm), rubrik", "16:9", 10, true, nil, function() return Surround.theme(true, 10) end },
    { "16:9, 12 mm", "16:9", 12, false, { 12, 12, 12, 12 } },
    { "16:9, 25/10/8/12 mm", "16:9", 8, false, { 25, 10, 8, 12 } },
    { "A4, rubrik, 16 mm", "A4", 16, true, { 16, 16, 16, 16 } },
    { "A4, 12 mm", "A4", 12, false, { 12, 12, 12, 12 } },
  }) do
    local it = item(r[1], "surround", r[2], r[3], r[4], "surround", r[5])
    it.slide, it.unbanded = r[6], true
    out[#out + 1] = it
  end
  return out
end

-- Surround in even margins `widths` (mm), a row a paper.
local function surround_in(widths, titled)
  return function()
    local out = {}
    for _, p in ipairs({ "16:9", "4:3", "A4" }) do
      for _, mm in ipairs(widths) do
        out[#out + 1] = item(p .. (titled and ", title" or ""), mm .. " mm", p, mm, titled, "surround", { mm, mm, mm, mm })
      end
    end
    return out
  end
end
SETS["surround-margins"] = surround_in({ 5, 6, 8, 10, 12, 16, 20, 25, 30 }, false)
SETS["surround-top"] = surround_in({ 8, 12, 16, 22, 30 }, true)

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

-- ------------------------------------------------------------------

-- The layouts at even margins of 8 to 40 mm on each paper: those that grow
-- in a margin on a page full of lines, with a frame title or not; the title
-- pages with their lines centred or as wide as the block. OPTS only=LAYOUT
-- takes one.
local MARGIN_LAYOUTS = { "left", "right", "split", "centered" }
local TITLE_LAYOUTS = { "flank", "title", "wreath", "scrollwork", "bouquet" }
local function on_page(layout, paper, margins, second)
  local full_text = false
  for _, l in ipairs(MARGIN_LAYOUTS) do full_text = full_text or l == layout end
  local make = full_text and Surround.text_page or Surround.title_page
  return function() return make(paper_of(paper), margins, second, 1, layout) end,
    full_text and (second and "title" or "no title") or (second and "wide lines" or "short lines")
end
SETS["margin-fit"] = function()
  local out = {}
  for _, list in ipairs({ MARGIN_LAYOUTS, TITLE_LAYOUTS }) do
    for _, l in ipairs(list) do
      for _, p in ipairs({ "16:9", "4:3", "A4" }) do
        for _, second in ipairs({ false, true }) do
          for _, mm in ipairs({ 8, 12, 16, 20, 25, 30, 40 }) do
            local make, what = on_page(l, p, mm, second)
            local it = item(l .. ", " .. p .. ", " .. what, mm .. " mm", p, mm, second, l)
            it.slide, it.unbanded = make, true
            out[#out + 1] = it
          end
        end
      end
    end
  end
  return out
end

-- The fitted layouts on 16:9 at 12 and 25 mm, a row each: the first three
-- with a frame title, flank round wide lines and round a narrow column. Run in
-- two trees (OPTS col=NAME names the column), the pages of both make one sheet.
SETS["margin-cases"] = function()
  local out = {}
  for _, r in ipairs({
    { "left (split, jämn sida)", "left", true }, { "right (split, udda sida)", "right", true }, { "centered", "centered", true },
    { "flank, breda rader", "flank", true }, { "flank, smal spalt", "flank", false }, { "title", "title", false },
  }) do
    for _, mm in ipairs({ 12, 25 }) do
      local it = item(r[1] .. ", " .. mm .. " mm", (arg[4] or ""):match("col=([^,]+)") or "page", "16:9", mm, r[3], r[2])
      it.slide, it.unbanded = on_page(r[2], "16:9", mm, r[3]), true
      out[#out + 1] = it
    end
  end
  return out
end

-- The column of the pages that are painted in one form: its label is OPTS
-- col=NAME, so that two trees' pages make one sheet.
local COL = (arg[4] or ""):match("col=([^,]+)") or "page"
local SCALED_LAYOUTS = { "left", "right", "split", "centered", "flank", "title", "surround" }

-- A page of `layout` in margins of `mm` (or left, right, foot, top).
local function margin_page(row, layout, paper, mm, second, stems, crop)
  local it = item(row, COL, paper, type(mm) == "table" and mm[1] or mm, second, layout, nil, crop)
  if layout == "surround" then it.slide = function() return Surround.spec(paper_of(paper), mm, second, 1) end
  else it.slide = on_page(layout, paper, mm, second) end
  it.unbanded, it.stems = true, stems
  return it
end

-- From `from` to `to` mm by `step`, added to `list`.
local function steps(list, from, to, step)
  for i = 0, math.floor((to - from) / step + 0.5) do list[#list + 1] = math.floor((from + i * step) * 10 + 0.5) / 10 end
  return list
end

-- Those pages on every paper at margins `widths`, titled (or with lines as
-- wide as the block) or not.
local function every(layouts, widths, stems)
  return function()
    local out = {}
    for _, l in ipairs(layouts) do
      for _, p in ipairs({ "16:9", "4:3", "A4" }) do
        for _, second in ipairs({ false, true }) do
          for _, mm in ipairs(widths) do
            out[#out + 1] = margin_page(string.format("%s, %s%s, %s mm", l, p, second and ", rubrik/breda rader" or "", mm), l, p, mm, second, stems)
          end
        end
      end
    end
    return out
  end
end
SETS["edge-stems"] = every(SCALED_LAYOUTS, steps(steps(steps({}, 8, 21, 1), 22, 37, 0.2), 38, 60, 1), true)
-- Side margins of 50 mm, where the foot alone (its mm the page's) scales
-- the plant and lets go of it.
SETS["edge-foot"] = function()
  local out = {}
  for _, l in ipairs({ "left", "right", "split", "centered", "surround" }) do
    for _, p in ipairs({ "16:9", "4:3", "A4" }) do
      for _, foot in ipairs(steps({}, 1, 40, 0.2)) do
        local margins, make = { 50, 50, foot, l == "surround" and foot or 25 }, nil
        if l == "surround" then make = function() return Surround.spec(paper_of(p), margins, false, 1) end
        else make = on_page(l, p, margins, false) end
        local it = item(string.format("%s, %s, foot %s mm", l, p, foot), COL, p, foot, false, l)
        it.slide, it.unbanded, it.stems = make, true, true
        out[#out + 1] = it
      end
    end
  end
  return out
end
-- Side by foot (surround: and side by top), for the stems' corners.
SETS["edge-corners"] = function()
  local out = {}
  local function add(l, p, tag, m, second)
    local make
    if l == "surround" then make = function() return Surround.spec(paper_of(p), m, second, 1) end
    else make = on_page(l, p, m, second) end
    local it = item(string.format("%s, %s, %s", l, p, tag), COL, p, m[1], second, l)
    it.slide, it.unbanded, it.stems = make, true, true
    out[#out + 1] = it
  end
  local sides, heights = { 8, 12, 16, 20, 24, 26, 28, 30, 32, 36 }, steps(steps(steps({}, 0, 15, 0.5), 16, 24, 1), 26, 36, 2)
  for _, l in ipairs(SCALED_LAYOUTS) do
    for _, p in ipairs({ "16:9", "4:3", "A4" }) do
      for _, second in ipairs({ false, true }) do
        for _, side in ipairs(sides) do
          for _, h in ipairs(heights) do
            local t = second and ", titled or wide" or ""
            add(l, p, string.format("side %s foot %s%s", side, h, t), { side, side, h, 25 }, second)
            if l == "surround" or l == "title" then add(l, p, string.format("side %s top %s%s", side, h, t), { side, side, 25, h }, second) end
          end
        end
      end
    end
  end
  return out
end
-- Side by foot (title: side by top) with a line at the very foot of the
-- text, for the ink on the lines.
SETS["foot-fit"] = function()
  local out = {}
  for _, l in ipairs(SCALED_LAYOUTS) do
    for _, p in ipairs({ "16:9", "4:3", "A4" }) do
      for _, side in ipairs({ 12, 16, 20, 24, 28, 32, 40 }) do
        for _, h in ipairs({ 6, 7, 8, 9, 10, 12, 15, 20 }) do
          local m = l == "title" and { side, side, 25, h } or { side, side, h, 25 }
          local wide = l == "flank" or l == "title"
          local make
          if l == "surround" then make = function() return Surround.spec(paper_of(p), m, false, 1) end
          else make = on_page(l, p, m, wide) end
          local it = item(string.format("%s, %s, side %s", l, p, side), (l == "title" and "top " or "foot ") .. h, p, side, wide, l)
          it.slide, it.unbanded = function()
            local s = make()
            local t = s.text
            s.lines = s.lines or {}
            s.lines[#s.lines + 1] = { x0 = t.x0, y0 = t.y0, x1 = t.x1, y1 = t.y0 + 8 }
            return s
          end, true
          out[#out + 1] = it
        end
      end
    end
  end
  return out
end
SETS["edge-fit"] = every(SCALED_LAYOUTS, { 20, 25, 30, 35, 40 })
local function rings(widths, shares, stems)
  return function()
    local out = {}
    for _, l in ipairs({ "wreath", "scrollwork" }) do
      for _, p in ipairs({ "16:9", "4:3", "A4" }) do
        for _, mm in ipairs(widths) do
          for _, share in ipairs(shares) do
            for _, place in ipairs({ "mid", "high", "low" }) do
              for _, unlined in ipairs({ false, true }) do
                local it = item(string.format("%s, %s, %g mm, %s", l, p, mm, place), string.format("width %g%s", share, unlined and "" or " line"), p, mm, share == 1, l)
                it.slide, it.unbanded, it.stems = function() return Surround.title_page(paper_of(p), mm, share, 1, l, place, unlined) end, true, stems
                out[#out + 1] = it
              end
            end
          end
        end
      end
    end
    return out
  end
end
SETS["ring-fit"] = rings({ 8, 12, 20, 30 }, { 0.45, 0.6, 0.8, 1 })
SETS["ring-stems"] = rings({ 8, 10, 12, 14, 16, 20, 25, 30, 40 }, { 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1 }, true)

-- A few of those pages as a sheet, a row each: layout, paper, margin, titled.
local function cases(rows)
  return function()
    local out = {}
    for _, r in ipairs(rows) do
      local mm = type(r[3]) == "table" and string.format("sida %g, fot %g, topp %g", r[3][1], r[3][3], r[3][4]) or r[3]
      out[#out + 1] = margin_page(string.format("%s, %s, %s mm", r[1], r[2], mm), r[1], r[2], r[3], r[4], nil, r[5])
    end
    return out
  end
end
SETS["edge-cases"] = cases({ { "left", "A4", 24.6, false, "lowleft" }, { "left", "A4", 24.8, false, "lowleft" },
  { "left", "A4", 30, false, "lowleft" }, { "centered", "16:9", 25, false, "lowleft" }, { "flank", "16:9", 25, true, "lowleft" },
  { "title", "4:3", 25, true, "highleft" }, { "surround", "16:9", 25, false, "lowleft" }, { "surround", "A4", 30, false, "lowleft" } })
SETS["fold-cases"] = cases({ { "flank", "16:9", { 28, 28, 10, 10 }, true, "lowleft" }, { "flank", "A4", { 28, 28, 11, 11 }, true, "lowleft" },
  { "left", "A4", { 20, 20, 5, 25 }, false, "lowleft" }, { "left", "16:9", { 12, 12, 4, 25 }, false, "lowleft" }, { "surround", "4:3", { 12, 12, 4, 25 }, false, "lowleft" },
  { "surround", "16:9", { 30, 30, 25, 3.8 }, false, "highleft" }, { "centered", "16:9", { 8, 8, 32, 25 }, false, "lowleft" },
  { "flank", "16:9", { 20, 20, 6, 25 }, true, "lowleft" }, { "flank", "16:9", { 24, 24, 7, 25 }, true, "lowleft" } })
SETS["ring-cases"] = cases({ { "wreath", "4:3", 20, false }, { "wreath", "16:9", 8, true }, { "wreath", "16:9", 16, true }, { "wreath", "4:3", 12, true },
  { "wreath", "A4", 12, true }, { "wreath", "A4", 20, true }, { "scrollwork", "16:9", 8, true }, { "scrollwork", "16:9", 16, true },
  { "scrollwork", "4:3", 12, true }, { "scrollwork", "A4", 12, true }, { "scrollwork", "A4", 20, true } })

-- layout=title over one line: short, beside the middle, past the gap between
-- the plants, and as wide as the block.
SETS["title-fit"] = function()
  local out = {}
  for _, p in ipairs({ "16:9", "4:3", "A4" }) do
    for _, over in ipairs({ 6, 7, 8, 9, 10, 12, 25, "mid" }) do
      for _, t in ipairs({ { "60 pt", 60 }, { "60 pt, left", 60, -80 }, { "160 pt", 160 }, { "wide", paper_of(p)[2] * MM - 50 * MM } }) do
        local it = item(string.format("%s, %s", p, over == "mid" and "mid-page" or over .. " mm over"), t[1], p, over == "mid" and 25 or over, false, "title")
        it.slide, it.unbanded = function() return Surround.title_line(paper_of(p), t[2], over, 1, t[3]) end, true
        out[#out + 1] = it
      end
    end
  end
  return out
end

-- The fitted layouts in narrow sides, over a foot of 25 mm and one of 6 (title:
-- under a top of 25 mm alone).
SETS["narrow-fit"] = function()
  local out = {}
  for _, l in ipairs(SCALED_LAYOUTS) do
    for _, p in ipairs({ "16:9", "4:3", "A4" }) do
      for _, foot in ipairs(l == "title" and { 25 } or { 25, 6 }) do
        for _, side in ipairs({ 6, 7, 8, 9, 10, 12 }) do
          local it = margin_page(string.format("%s, %s, foot %d mm, side %d mm", l, p, foot, side), l, p, { side, side, foot, 25 }, l == "flank" or l == "title")
          out[#out + 1] = it
        end
      end
    end
  end
  return out
end

local outdir, setname, seeds_arg, opts_arg = arg[1], arg[2], arg[3], arg[4]
local only = (opts_arg or ""):match("only=(%w+)")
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
tsv:setvbuf("line")
local cols = { "file", "row", "col", "kind", "paper", "W", "H", "tx0", "ty0", "tx1", "ty1", "title", "reserve", "band_mm", "band_pt", "seed", "md5", "secs", "crop", "backdrop", "stem_side", "stem_foot", "stem_text", "missed", "past", "turn", "ink_text", "ink_lines", "off", "lines" }
tsv:write(table.concat(cols, "\t"), "\n")
local function box(b) return b and string.format("%.2f,%.2f,%.2f,%.2f", b[1], b[2], b[3], b[4]) or "" end
local function reach(v) return v and v < math.huge and string.format("%.1f", v) or "" end
local n = 0
local paper_only, wide = (opts_arg or ""):match("paper=([%w:]+)"), (opts_arg or ""):match("wide=([01])")
local mm_only = tonumber((opts_arg or ""):match("mm=([%d.]+)"))
local function wanted(it)
  return (not only or it.kind == only) and (not paper_only or it.paper[1] == paper_only) and (not mm_only or it.wmm == mm_only)
    and (not wide or (wide == "1") == (it.titled or false))
end
for _, it in ipairs(SETS[setname]()) do if wanted(it) then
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
    if alt then
      pt, laid = paint_alt(spec, alt)
    else
      local vopts = it.kind:match("^vine:(.+)$")
      if it.kind == "vine" or vopts then
        spec.layout, spec.perimeter_flora = "perimeter", "vine"
        spec.perimeter_density = vopts and vopts:match("density=(%w+)") or nil
        spec.perimeter_flora = vopts and vopts:match("form=(%w+)") or "vine"
      elseif not pattern then
        spec.layout = it.kind
      end
      if it.stems then
        stem = Surround.stems(function()
          local s = it.slide()
          s.seed, s.layout = seed, it.kind
          return s
        end)
      else
        pt, stem = Surround.page(spec)
      end
      local _, w = B.inner(spec, it.wmm * MM)
      laid = w
    end
    local secs = os.clock() - t0
    if it.unbanded then laid = 0 end
    local file = pt and string.format("p%03d", n) or ""
    if pt then Pdf.write(outdir .. "/" .. file .. ".pdf", pt, spec.width, spec.height) end
    tsv:write(table.concat({ file, it.row, it.col, it.kind, it.paper[1], string.format("%.3f", spec.width), string.format("%.3f", spec.height),
      string.format("%.3f", t[1]), string.format("%.3f", t[2]), string.format("%.3f", t[3]), string.format("%.3f", t[4]),
      title and box({ title.x0, title.y0, title.x1, title.y1 }) or "", box(reserve), tostring(it.wmm), string.format("%.3f", laid),
      tostring(seed), pt and md5.sumhexa(pt:body()) or "", string.format("%.2f", secs),
      box(crop_box(it.crop, spec.width, spec.height)), it.backdrop or "light",
      reach(stem and stem.side), reach(stem and stem.foot), reach(stem and stem.text),
      stem and tostring(stem.missed) or "", reach(stem and stem.past), reach(stem and stem.turn), pt and it.unbanded and tostring(Surround.ink_in(spec, pt, { spec.text })) or "",
      pt and it.unbanded and tostring(Surround.ink_in(spec, pt, spec.lines or {})) or "",
      pt and it.unbanded and string.format("%.1f", Surround.off_paper(spec, pt)) or "", table.concat(lines, ";") }, "\t"), "\n")
    io.stderr:write(string.format("frame_flora: %s %s | %s | seed %d: %.1f s\n", file, it.row, it.col, seed, secs))
  end
end end
tsv:close()
