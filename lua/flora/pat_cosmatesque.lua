-- Cosmatesque hexagons (mock t-12's hexagon, without its ring): the
-- hexagon of pattern_hero.lua's cosmatesque motif -- Sierpinski
-- triangles on a dark ground, the smallest holes the paper -- as a cell
-- in a honeycomb tiling the field edge to edge. The recursion depth
-- follows the hexagon's size (pattern_hero.lua), at most 2 here.
--
-- The joint between neighbours, by the joint setting (auto takes this
-- pattern's gap):
--   flush   the hexagons meet edge to edge, a hairline outline on the
--         shared edge;
--   frame   a dark frame line along every edge, the stroke centred on
--         the edge so neighbouring cells share it;
--   gap     each hexagon shrunk a little (its side by 7%, so the paper
--         grout between neighbours is about 0,12 of a side wide at any
--         cell size), leaving a narrow paper grout.
--
-- Colour in small cells (trial, pattern_opts.colouring = "neighbours",
-- awaiting Kristian's choice): at depth 1 a cell shows one leaf colour
-- only, so a whole band of small cells is one colour. The honeycomb is
-- three-colourable -- the axial (q + 2r) mod 3 of a cell's place, which
-- differs for every neighbour -- and the trial turns each depth-1
-- cell's palette by its number, so neighbours always differ. Deeper
-- cells already show all three colours and are unchanged.

local K = require("flora.pat_kit")
local Hero = require("flora.pattern_hero")
local pi, cos, sin = math.pi, math.cos, math.sin

local function hexring(c, ink)
  if c._rings and c._ink == ink and c._shift == (c.shift or 0) then return c._rings end
  local R = c.R / 0.74
  local r = Hero.motifs.cosmatesque(c.x, c.y, R, ink, 2, c.shift)
  c._rings, c._ink, c._shift = r, ink, c.shift or 0
  return r
end

local function paint(pt, c, ink)
  local wrapped = not ink.lines
  if wrapped then pt.metal = pt.metal + 1 end
  local ok, err = pcall(function()
    hexring(c, ink)[1].paint(pt)
    if c.joint == "frame" then
      pt:stroke(K.path(c.verts), ink.dark or ink.band, math.max(1.2, c.R * 0.13), 1)
    end
  end)
  if wrapped then pt.metal = pt.metal - 1 end
  if not ok then error(err, 0) end
end

local function construct(pt, c, ink)
  hexring(c, ink)[1].construct(pt)
end

return {
  name = "cosmatesque",
  title = "Cosmatesque hexagons: Sierpinski triangles in a honeycomb of hexagons",
  tags = { "cosmati", "italian", "triangular", "roundels" },
  roles = { "band", "a", "b", "accent", "paper" },
  surface = true,
  joint = "gap",
  scale = 26,
  -- No core is drawn (the figure's strokes are set by its own radii);
  -- width and core keep core_shows false, so glint=core says so.
  width = 1.6, core = 0.45, bands = "strap", lines_bands = "line",
  cells = function(env)
    -- env.size is the hexagon's width across flats at this scale; its
    -- circumradius (its side) is that over sqrt(3). Pointy-top axial
    -- centres: x = size * (q + r/2), y = size * sqrt(3)/2 * r... in
    -- side units: dx = sqrt(3) * Rc, dy = 1.5 * Rc.
    local Rc = env.size / math.sqrt(3)
    local dx, dy = env.size, 1.5 * Rc
    local joint = (env.opts and env.opts.joint) or "gap"
    local colouring = env.opts and env.opts.colouring == "neighbours"
    local function radius()
      if joint == "gap" then return math.max(1, Rc * 0.93) end
      return Rc
    end
    local out = {}
    for r = math.floor((env.y0 - 2 * Rc) / dy), math.ceil((env.y1 + 2 * Rc) / dy) do
      for q = math.floor((env.x0 - 2 * Rc) / dx - r / 2), math.ceil((env.x1 + 2 * Rc) / dx - r / 2) do
        local x, y = dx * (q + r / 2), dy * r
        local verts, small = {}, radius()
        for k = 0, 5 do
          local a = pi / 2 + k * pi / 3
          verts[#verts + 1] = { x + Rc * cos(a), y + Rc * sin(a) }
        end
        out[#out + 1] = { x = x, y = y, R = small, joint = joint, opts = env.opts,
          shift = colouring and (q + 2 * r) % 3 or 0,
          verts = verts, tile = verts, paint = paint, construct = construct }
      end
    end
    return out
  end,
}
