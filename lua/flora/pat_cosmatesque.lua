-- Cosmatesque roundels (mock t-12): the figure of pattern_hero.lua's
-- cosmatesque motif -- Sierpinski triangles in a hexagon, in a ring of
-- alternating triangles -- as a cell in a square grid of roundels
-- touching edge to edge. The recursion depth follows the roundel's size
-- (pattern_hero.lua), or pattern_opts.cosmatesque_depth where set.

local K = require("flora.pat_kit")
local Hero = require("flora.pattern_hero")

local function rings(c, ink)
  if c._rings and c._ink == ink then return c._rings end
  local r = Hero.motifs.cosmatesque(c.x, c.y, c.circle[3], ink, c.opts)
  c._rings, c._ink = r, ink
  return r
end

local function paint(pt, c, ink)
  for _, ring in ipairs(rings(c, ink)) do ring.paint(pt) end
end

local function construct(pt, c, ink)
  for _, ring in ipairs(rings(c, ink)) do ring.construct(pt) end
end

return {
  name = "cosmatesque",
  title = "Cosmatesque roundels: Sierpinski triangles in a hexagon in a ring of triangles",
  tags = { "cosmati", "italian", "triangular", "roundels" },
  roles = { "band", "a", "b", "accent", "paper" },
  surface = true,
  scale = 34,
  -- No core is drawn (the figure's strokes are set by its own radii);
  -- width and core keep core_shows false, so glint=core says so.
  width = 1.6, core = 0.45, bands = "strap", lines_bands = "line",
  cells = function(env)
    local s = env.size
    local out = {}
    for i = math.floor(env.x0 / s) - 1, math.ceil(env.x1 / s) do
      for j = math.floor(env.y0 / s) - 1, math.ceil(env.y1 / s) do
        local x, y = i * s, j * s
        out[#out + 1] = { x = x, y = y, circle = { x, y, s / 2 }, opts = env.opts,
          verts = K.ring(x, y, s / 2, 24), paint = paint, construct = construct }
      end
    end
    return out
  end,
}
