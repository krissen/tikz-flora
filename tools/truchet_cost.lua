-- What a truchet page costs: CPU seconds and the meeting search's work
-- counts, page by page (`just truchet-cost`). Run from a tree's root; the
-- tree's lua/ is measured. Read CPU seconds, not wall time.
--
--   texlua tools/truchet_cost.lua [WIDTH HEIGHT SCALE OUTER [SEED]]
--
-- Without arguments it prints the table of small-scale and A4 pages. Columns:
-- cpu seconds; drawings (first and each closed redraw); layouts (walls laid,
-- trial drops included); full and pair meeting searches; segment tests.
package.path = "./lua/?.lua;" .. package.path
require("flora.tune").gilt_dpi = 100
local Compose = require("flora.compose")
local Paint = require("flora.paint")
-- A tree from before the meeting search has no counts: zeros.
local found, Meetings = pcall(require, "flora.pat_truchet_meetings")
if not found then Meetings = { counters = { layouts = 0, full_searches = 0, pair_searches = 0, segment_tests = 0 } } end

local rows = {
  { 455, 256, 0.35, "margin" }, { 455, 256, 0.25, "margin" },
  { 595, 842, 0.25, "margin" }, { 595, 842, 1, "margin" }, { 595, 842, 1, "bleed" },
  { 595, 842, 0.5, "bleed" },
}
if arg[1] then rows = { { tonumber(arg[1]), tonumber(arg[2]), tonumber(arg[3]), arg[4], tonumber(arg[5]) } } end

print("page\tscale\touter\tcpu\tlayouts\tfull\tpair\tsegments\tkept\tweaves")
for _, r in ipairs(rows) do
  local W, H = r[1], r[2]
  for k in pairs(Meetings.counters) do Meetings.counters[k] = 0 end
  Paint.reset_resources()
  local t0 = os.clock()
  local pt = Compose.page({ width = W, height = H, layout = "surround", pattern = { truchet = 1 },
    pattern_scale = r[3], pattern_outer = r[4], seed = r[5] or 7,
    text = { x0 = W * .3, y0 = H * .25, x1 = W * .75, y1 = H * .75 } })
  local c = Meetings.counters
  print(string.format("%dx%d\t%g\t%s\t%.2f\t%d\t%d\t%d\t%d\t%d\t%d", W, H, r[3], r[4], os.clock() - t0,
    c.layouts, c.full_searches, c.pair_searches, c.segment_tests, #pt.pattern.kept, pt.pattern.weaves or 0))
end
