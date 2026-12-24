-- Which whole-row bands lay a cell's edge along the paper's edge, where half
-- its contour shows as short dashes: every pattern with a repeat at band
-- widths LO-HI mm (6-20 by default) on the papers of
-- tests/pattern_perimeter.lua. One line per pattern that does, with the
-- widths per paper; run from the repository root.
--
--   texlua tools/row_edges.lua [LO HI [PATTERN...]]

package.path = "./lua/?.lua;" .. package.path
local B = dofile("tests/pattern_perimeter.lua")
local Pattern = require("flora.pattern")
local Patterns = require("flora.patterns")

local lo, hi = tonumber(arg[1]) or 6, tonumber(arg[2]) or 20
local names = { table.unpack(arg, 3) }
if #names == 0 then
  for name in pairs(Patterns.by_name) do names[#names + 1] = name end
  table.sort(names)
end
for _, name in ipairs(names) do
  local p, found = Patterns.by_name[name], {}
  for _, paper in ipairs(B.PAPERS) do
    local widths = {}
    for wmm = lo, hi do
      local spec = B.spec(name, wmm, paper, "rows", "light")
      local band = Pattern.perimeter_band(spec, p, {})
      local plan = band and Pattern.row_plan(spec, p, band.w)
      if band and plan then
        local size = p.scale * (spec.pattern_scale or 1) * plan.f
        local _, _, edged = Pattern.measure_row_phase(p, size, band.w, plan.period, plan.along)
        if edged then widths[#widths + 1] = wmm end
      end
    end
    if #widths > 0 then found[#found + 1] = paper[1] .. ": " .. table.concat(widths, " ") end
  end
  if #found > 0 then print(name, table.concat(found, "; ")) end
end
