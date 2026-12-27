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
-- surround at 8 to 40 mm) and margin-choice (its variants side by side). SEEDS (default 11) is
-- a comma-separated list of seeds. Writes OUTDIR/<page>.pdf for each page
-- and OUTDIR/pages.tsv, one line a page: its sheet row and column labels,
-- the paper (pt), the text block, the frame title's and the reservation's
-- boxes, the band asked (mm) and laid (pt), the seed, the md5 of the body,
-- the seconds it took, the part shown enlarged, the backdrop, how near the
-- main stems come to the paper's sides and its foot or top and how far they
-- reach into the text block (pt), and the measured text lines. OPTS is a
-- comma-separated list of only=LAYOUT and fit=NAME (the set margin-fit, issue
-- #89) and formscale=FORM:FACTOR, which lays Band.FORM_SCALE's
-- factor for FORM over the engine's, to try a scale before it is set there.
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
local Plant = require("flora.plant")
local Tune = require("flora.tune")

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

-- Issue #89: surround's fit tried on the other layouts. Each plant is grown
-- in the page as it measures in units of k pt and brought back, k being the
-- narrower of its side margin and its foot over the lengths its fit names for
-- them (0: that one does not count); a foot under 6 mm lets go of the scale
-- by degrees. `eased` brings plant.main's soft limit on the text's side in
-- by degrees before the text (eased_main): at the text's edge, as it is, a
-- title narrower than the page leaves a step in the stem.
local FITS = {
  A = { side = 70, foot = 70 },
  larger = { side = 57, foot = 57 },
  flank = { side = 70, foot = 0 },
  title = { side = 70, foot = 70, eased = true },
}

-- The room beside flank's contents: from the paper to the column its
-- measured lines fill.
local function beside(spec)
  local half = 0
  for _, l in ipairs(spec.lines or {}) do half = math.max(half, spec.width / 2 - l.x0, l.x1 - spec.width / 2) end
  return half > 0 and spec.width / 2 - half or spec.text.x0
end

local function fit_k(fit, side, foot)
  local function k(room, full) return full > 0 and math.max(fit.least or 0.4, math.min(1, room / full)) or 1 end
  local alone, least = k(side, fit.side), 6 * MM
  local both = math.min(alone, k(math.max(foot, least), fit.foot))
  return alone + (both - alone) * math.max(0, math.min(1, 2 * foot / least - 1))
end

-- The frames of `spec` under `fit`, `of` being the engine's Frames.of.
local function fitted(spec, fit, of)
  local laid = of(spec)
  local out = {}
  for key, v in pairs(laid) do out[key] = v end
  local function shallow(s) local c = {}; for key, v in pairs(s) do c[key] = v end; return c end
  for i, f in ipairs(laid) do
    local right = f.map and f.map[1] < 0
    local side = spec.layout == "flank" and beside(spec) or right and spec.width - spec.text.x1 or spec.text.x0
    local foot = spec.text.y0
    if spec.layout == "title" then
      -- Turned a quarter: its margin is over the title, its foot beside it.
      local b = spec.title or Frames.top_block(spec)
      side, foot = spec.height - b.y1, math.min(b.x0, spec.width - b.x1)
    end
    local k = fit_k(fit, side, foot)
    local g = { spec = shallow(f.spec), map = f.map, fn = f.fn, label = f.label }
    if k < 1 then
      local s = shallow(spec)
      -- Told, since what the tune says of them is not scaled with the page.
      s.top_inset = spec.top_inset or Tune.gesture.top_inset or 0
      s.clip_y = Frames.header_clip_y(spec)
      local small_page = Frames._shrunk(s, k)
      local b = spec.title
      small_page.title = b and { x0 = b.x0 / k, y0 = b.y0 / k, x1 = b.x1 / k, y1 = b.y1 / k }
      local again = of(small_page)
      local small = again[i]
      g = Frames._enlarged({ spec = shallow(small.spec), map = small.map or { 1, 0, 0, 1, 0, 0 }, label = small.label }, k)
      g.spec.at_size, g.spec.scale = f.spec, k
      -- Title's furniture (the crest over the title, at least 44 pt) is
      -- scaled with its plants; flank's piece at the foot keeps its size and
      -- place on the page.
      if spec.layout == "title" then
        out.title = {}
        for j, piece in ipairs(again.title) do
          local c = shallow(piece)
          c.box = {}
          for e = 1, 4 do c.box[e] = piece.box[e] * k end
          out.title[j] = c
        end
      elseif laid.title then
        g.spec.closed = {}
      end
      for _, piece in ipairs(spec.layout ~= "title" and laid.title or {}) do
        local m, e = Frames.invert(g.map), piece.box
        local ax, ay = Frames.apply(m, e[1] - 6, e[2] - 6)
        local bx, by = Frames.apply(m, e[3] + 6, e[4] + 6)
        table.insert(g.spec.closed, { math.min(ax, bx), math.min(ay, by), math.max(ax, bx), math.max(ay, by) })
      end
    end
    -- Left's frame is the page unmapped, which compose.lua would paint by the
    -- page's own spec.
    if not g.fn then g.map = { 1, 0, 0, 1, 0, 0 }; Frames._enlarged(g, 1) end
    g.spec.bend_fits = true
    out[i] = g
  end
  return out
end

-- plant.lua's main with its soft limit on the text's side eased in.
local function eased_main(main)
  return function(rng, m, ...)
    local pad = m.text_pad
    m.text_pad = nil
    local st, corner, cap = main(rng, m, ...)
    m.text_pad = pad
    if not pad then return st, corner, cap end
    for _, q in ipairs(st.pts) do
      local d = pad - q[1]
      local on = math.max(0, math.min(1, (q[2] - m.foot + 60) / 60))
      on = on * on * (3 - 2 * on)
      q[1] = q[1] + (pad - 0.5 * (d + math.sqrt(d * d + 36)) - q[1]) * on
    end
    local new = Plant.stem(st.pts, st.w0, st.w1)
    new.main, new.min = st.main, st.min
    return new, corner, cap
  end
end

-- S.page with the plants of `spec` fitted.
local function paint_fitted(spec, name)
  local fit, of, main = assert(FITS[name], "no fit " .. name), Frames.of, Plant.main
  Frames.of = function(s) return fitted(s, fit, of) end
  if fit.eased then rawset(Plant, "main", eased_main(main)) end
  local ok, pt, stem = pcall(Surround.page, spec)
  Frames.of = of
  rawset(Plant, "main", main)
  if not ok then error(pt, 0) end
  return pt, stem
end

-- The layouts at even margins of 8 to 40 mm on each paper: those that grow
-- in a margin on a page full of lines, with a frame title or not; the title
-- pages with their lines centred or as wide as the block. OPTS only=LAYOUT
-- takes one, fit=NAME draws it by one of FITS.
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

-- The same choice as one sheet: each layout on 16:9 at 12 mm and at 25 mm,
-- as it is, by A and by B, the variant tried against it; then wreath and
-- scrollwork as they are, round a title as wide as the block. The first three have a
-- frame title.
SETS["margin-choice"] = function()
  local out = {}
  for _, r in ipairs({
    { "left (split, jämn sida)", "left", "larger" }, { "right (split, udda sida)", "right", "larger" },
    { "centered", "centered", "larger" }, { "flank, breda rader", "flank", "flank", { 12 } }, { "flank, smal spalt", "flank", "flank", nil, true }, { "title", "title", "title" },
  }) do
    for _, mm in ipairs(r[4] or { 12, 25 }) do
      for _, c in ipairs({ { "i dag" }, { "A", "A" }, { "B", r[3] } }) do
        local second = r[2] ~= "title" and not r[5]
        local it = item(r[1] .. ", " .. mm .. " mm", c[1], "16:9", mm, second, r[2])
        it.slide, it.unbanded, it.fit = on_page(r[2], "16:9", mm, second), true, c[2]
        out[#out + 1] = it
      end
    end
  end
  for _, l in ipairs({ "wreath", "scrollwork" }) do
    for _, mm in ipairs({ 12, 16, 25 }) do
      local it = item(l .. ", bred rubrik", "i dag, " .. mm .. " mm", "16:9", mm, true, l)
      it.slide, it.unbanded = on_page(l, "16:9", mm, true), true
      out[#out + 1] = it
    end
  end
  return out
end

local outdir, setname, seeds_arg, opts_arg = arg[1], arg[2], arg[3], arg[4]
local only, fit_name = (opts_arg or ""):match("only=(%w+)"), (opts_arg or ""):match("fit=(%a+)")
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
local cols = { "file", "row", "col", "kind", "paper", "W", "H", "tx0", "ty0", "tx1", "ty1", "title", "reserve", "band_mm", "band_pt", "seed", "md5", "secs", "crop", "backdrop", "stem_side", "stem_foot", "stem_text", "missed", "past", "ink_text", "ink_lines", "lines" }
tsv:write(table.concat(cols, "\t"), "\n")
local function box(b) return b and string.format("%.2f,%.2f,%.2f,%.2f", b[1], b[2], b[3], b[4]) or "" end
local function reach(v) return v and v < math.huge and string.format("%.1f", v) or "" end
local n = 0
for _, it in ipairs(SETS[setname]()) do if not only or it.kind == only then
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
      local fit = it.fit or fit_name
      if fit then pt, stem = paint_fitted(spec, fit) else pt, stem = Surround.page(spec) end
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
      reach(stem and stem.side), reach(stem and stem.foot), reach(stem and stem.text),
      stem and tostring(stem.missed) or "", reach(stem and stem.past), it.unbanded and tostring(Surround.ink_in(spec, pt, { spec.text })) or "",
      it.unbanded and tostring(Surround.ink_in(spec, pt, spec.lines or {})) or "", table.concat(lines, ";") }, "\t"), "\n")
    io.stderr:write(string.format("frame_flora: %s %s | %s | seed %d: %.1f s\n", file, it.row, it.col, seed, secs))
  end
end end
tsv:close()
