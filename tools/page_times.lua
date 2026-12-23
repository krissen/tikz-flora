-- What a page of each layout costs (docs/testing.md): CPU seconds, virtual-
-- machine instructions, and a digest of what it painted. Run from a tree's
-- root so that its lua/ is used; run it from two trees to compare them.
--
--   texlua tools/page_times.lua ["WIDTH HEIGHT LAYOUT SEED PATTERN"]...
--
-- WIDTH and HEIGHT are in pt and PATTERN is a pattern's name or none. The
-- default pages are a slide, a half-size slide and A4 in the layouts whose
-- costs differ most. Each has a margin of 0.12 of its width; flank, wreath
-- and scrollwork stand round a title in the page's middle.
--
-- One tab-separated line a page: the page, the seconds, the instructions in
-- millions, the images registered, and the md5 of the body and the images'
-- pixels. Each page is painted twice, since counting slows the run. The
-- instructions do not depend on what else the machine runs; the seconds do.

package.path = "./lua/?.lua;" .. package.path
local Compose = require("flora.compose")
local Paint = require("flora.paint")

local pages = { table.unpack(arg) }
if #pages == 0 then
  pages = { "454 255 left 7 none", "454 255 flank 7 none", "454 255 wreath 7 none", "454 255 scrollwork 7 none",
    "227 128 scrollwork 7 none", "595.28 841.89 left 7 none", "595.28 841.89 scrollwork 7 none" }
end

local function paint(page)
  local w, h, layout, seed, pattern = page:match("^(%S+) (%S+) (%S+) (%d+) (%S+)$")
  w, h = tonumber(w), tonumber(h)
  if not (w and h) then
    io.stderr:write("page_times: not a page: ", page, '\nusage: texlua tools/page_times.lua ["WIDTH HEIGHT LAYOUT SEED PATTERN"]...\n')
    os.exit(2)
  end
  local m = w * 0.12
  ---@type table<string, any>
  local spec = { width = w, height = h, layout = layout, seed = tonumber(seed), lines = {}, text = { x0 = m, y0 = m, x1 = w - m, y1 = h - m } }
  if pattern ~= "none" then spec.pattern = { [pattern] = 1 } end
  if layout == "flank" or layout == "wreath" or layout == "scrollwork" then
    spec.title = { x0 = w * 0.35, x1 = w * 0.65, y0 = h * 0.45, y1 = h * 0.6 }
    spec.lines = { spec.title }
  end
  Paint.reset_resources()
  return Compose.page(spec):body()
end

print("page\tcpu_s\tminstr\timages\tmd5")
for _, page in ipairs(pages) do
  local t0 = os.clock()
  local t = { paint(page) }
  local secs = os.clock() - t0
  for _, x in ipairs(Paint.resources().xobjects) do
    if x.image then t[#t + 1] = md5.sum(x.image.rgb) .. md5.sum(x.image.alpha) end
  end
  local n = 0
  debug.sethook(function() n = n + 1 end, "", 10000)
  paint(page)
  debug.sethook()
  print(string.format("%s\t%.2f\t%.0f\t%d\t%s", page, secs, n / 100, #t - 1, md5.sumhexa(table.concat(t))))
end
