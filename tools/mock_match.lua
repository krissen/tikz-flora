-- Squares of pattern drawn to stand beside the mocks (the geometry study's
-- sheets): each pattern or hero that has a mock, over the whole square
-- with no text, as many cells across as the mock shows, so mock and engine
-- compare at the same crop and scale. An entry's sixth field gives its own
-- page instead: { width, height, text = { x0, y0, x1, y1 }, layout } (the
-- pattern audit's sheets: truchet against a text block, and in a band).
--
--   texlua tools/mock_match.lua OUTDIR SETUP [ONLY]
--
-- SETUP is a \florasetup key list (colourway=tsuki-mi). Writes
-- OUTDIR/<name>.pdf for each entry in MOCKS below, or only for the names
-- ONLY lists (comma-separated).

package.path = "./lua/?.lua;" .. package.path
local Paint = require("flora.paint")
local Compose = require("flora.compose")
local Pdf = require("flora.pdfout")
local Settings = require("flora.settings")

local out, setup = assert(arg[1], "usage: mock_match.lua OUTDIR SETUP [ONLY]"), arg[2] or ""
local only
if arg[3] and arg[3] ~= "" then
  only = {}
  for n in arg[3]:gmatch("[^,]+") do only[n] = true end
end
-- The output's name, the pattern or hero, the square's side in pt (as
-- many cells as the mock shows across), prototype options (pattern.lua's
-- pattern_opts) and settings of its own after SETUP. The sides of the y and f mocks come from
-- their measured periods: y-02 6.15 periods of hexagram's 30 pt, y-03
-- 6.15 of khatam's 28, y-04 14.65 arm widths of the crosses' 12, y-08 8
-- grid units of the knotwork's 16, f-14 (its pattern, 182 px
-- square) 2.9 periods of the rosettes' 30. t-05 is 400 pt: measured on
-- the mock, its rhombs' edge is 1.65 times shorter than the 240 pt the
-- first sheet gave.
local MOCKS = {
  { "t-01", "overlapping_circles", 110 }, { "t-03", "stars_8_4", 76 }, { "t-05", "penrose_rhombs", 400 },
  { "t-06", "truchet", 126 }, { "t-10", "sikku_kolam", 150 }, { "t-11", "asanoha", 117 },
  { "t-07", "hero=phyllotaxis", 200 }, { "t-08", "hero=rosette", 200 }, { "t-09", "hero=guilloche", 200 },
  { "t-13", "hero=rose", 200 },
  { "y-02", "hexagram_lattice", 184 },
  { "y-03", "khatam", 172 },
  { "y-03__split", "khatam", 172, nil, "starfill=split" }, { "y-03__paper", "khatam", 172, nil, "gapfill=paper" },
  { "y-04", "greek_crosses", 176 }, { "y-08", "celtic_knot", 129 },
  { "f-14", "rosette_lattice", 87 },
  -- Hexagram in a large crop, three periods across, and its keys.
  { "y-02__big", "hexagram_lattice", 90 },
  { "y-02__big-paper", "hexagram_lattice", 90, nil, "gapfill=paper" },
  { "y-02__big-rows", "hexagram_lattice", 90, nil, "alternate=rows" },
  { "y-02__big-three", "hexagram_lattice", 90, nil, "alternate=three" },
  { "y-02__big-lines", "hexagram_lattice", 90, nil, "finish=lines" },
  -- The knot panel: y-08 is 278 px, 8.97 of its 31 px units.
  { "y-08__panel", "celtic_knot", 144 },
  -- The two new heroes beside the two they are not to be taken for.
  { "t-09__new", "hero=turned_circles", 200 }, { "t-01__new", "hero=circle_disc", 200 },
  -- Asanoha on a ground, in thin gold lines.
  { "t-11__gold", "asanoha", 117, nil, "ground=panel, bands=line, bandwidth=0.5, patternpalette={band=gold}" },
  -- The pattern audit (issue #59): phyllotaxis at 420, 620 and 840 seeds
  -- on the mock's size curve and colour (gold centre to red rim), then
  -- 840 without its contour line and with today's colour direction.
  { "t-07__420c", "hero=phyllotaxis", 200, { phyllotaxis_n = 420, phyllotaxis_curve = true } },
  { "t-07__620c", "hero=phyllotaxis", 200, { phyllotaxis_n = 620, phyllotaxis_curve = true } },
  { "t-07__840c", "hero=phyllotaxis", 200, { phyllotaxis_n = 840, phyllotaxis_curve = true } },
  { "t-07__840no", "hero=phyllotaxis", 200,
    { phyllotaxis_n = 840, phyllotaxis_curve = true, phyllotaxis_outline = false } },
  { "t-07__840today", "hero=phyllotaxis", 200,
    { phyllotaxis_n = 840, phyllotaxis_curve = true, phyllotaxis_today_colour = true } },
  { "t-07__840todayno", "hero=phyllotaxis", 200,
    { phyllotaxis_n = 840, phyllotaxis_curve = true, phyllotaxis_today_colour = true, phyllotaxis_outline = false } },
  -- The 4.6.12 stars at the mock's contact angle (44°, the default) and
  -- at two larger ones (pattern_opts.stars4612_angle).
  { "t-04", "stars_4_6_12", 190 },
  { "t-04__60", "stars_4_6_12", 190, { stars4612_angle = 60 } },
  { "t-04__75", "stars_4_6_12", 190, { stars4612_angle = 75 } },
  -- The cosmatesque (t-12): as a hero, as a grid of roundels, and in a
  -- 12 mm band at the size-led depth and forced one level deeper.
  { "t-12", "hero=cosmatesque", 200 },
  { "t-12__todaydark", "hero=cosmatesque", 200, { cosmatesque_today_dark = true } },
  { "audit-cosmatesque-hero169", "hero=cosmatesque", 0, nil, nil,
    { 640, 360, { 60, 60, 420, 300 }, "right" } },
  { "audit-cosmatesque-field169", "cosmatesque", 0, nil, nil,
    { 640, 360, { 190, 110, 450, 250 }, "surround" } },
  { "audit-cosmatesque-grid", "cosmatesque", 220 },
  { "audit-cosmatesque-band", "cosmatesque", 0, nil, "perimeterwidth=12",
    { 640, 360, { 170, 90, 470, 270 }, "perimeter" } },
  { "audit-cosmatesque-band3", "cosmatesque", 0, { cosmatesque_depth = 3 }, "perimeterwidth=12",
    { 640, 360, { 170, 90, 470, 270 }, "perimeter" } },
  -- Truchet against a text block on a 16:9 page, and in a 12 mm perimeter
  -- band (edge=cell in both): today (cut), closed at the edge (reweave)
  -- and whole bands falling away (units).
  { "audit-truchet-field-cut", "truchet", 0, nil, nil,
    { 640, 360, { 190, 110, 450, 250 }, "surround" } },
  { "audit-truchet-field-closed", "truchet", 0, { reweave = true }, nil,
    { 640, 360, { 190, 110, 450, 250 }, "surround" } },
  { "audit-truchet-field-whole", "truchet", 0, { units = true }, nil,
    { 640, 360, { 190, 110, 450, 250 }, "surround" } },
  { "audit-truchet-band-cut", "truchet", 0, nil, "perimeterwidth=12",
    { 640, 360, { 170, 90, 470, 270 }, "perimeter" } },
  { "audit-truchet-band-closed", "truchet", 0, { reweave = true }, "perimeterwidth=12",
    { 640, 360, { 170, 90, 470, 270 }, "perimeter" } },
  { "audit-truchet-band-whole", "truchet", 0, { units = true }, "perimeterwidth=12",
    { 640, 360, { 170, 90, 470, 270 }, "perimeter" } },
}
for _, m in ipairs(MOCKS) do
  if only and not only[m[1]] then goto skip end
  local side = m[3]
  local hero = m[2]:match("^hero=(.*)")
  local spec = { width = side, height = side, seed = 7, layout = "surround",
    -- A text block of a point in the corner, so the field takes the square.
    text = { x0 = side - 1, y0 = 0, x1 = side, y1 = 1 } }
  if m[6] then
    local pg = m[6]
    spec = { width = pg[1], height = pg[2], seed = 7, layout = pg[4],
      text = { x0 = pg[3][1], y0 = pg[3][2], x1 = pg[3][3], y1 = pg[3][4] } }
  end
  local line = (hero and "pattern=stars_8_4, hero=" .. hero .. ", outer=margin, density=0" or "pattern=" .. m[2] .. ", density=10, edge=cell")
    .. (setup ~= "" and ", " .. setup or "") .. (m[5] and ", " .. m[5] or "")
  Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse(line)), spec)
  spec.mix = spec.mix or {}
  spec.pattern_opts = m[4]
  Paint.reset_resources()
  local pt = Compose.page(spec)
  Pdf.write(out .. "/" .. m[1] .. ".pdf", pt, spec.width, spec.height)
  ::skip::
end
