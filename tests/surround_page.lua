-- Pages of layout=surround and what they measure, for
-- tests/surround_suite.lua and tools/frame_flora.lua.
--
--   M.spec(paper, margins, titled, seed)  a page of PAPERS with `margins`
--       (mm: one number, or left, right, foot, top)
--   M.theme(titled, right)  a slide of a presentation theme
--   M.page(spec)     paints it: the painter, and how the main stems lie
--   M.ink(spec, pt)  where its paint lies: in the text, and along the top

package.path = "./lua/?.lua;" .. package.path
local Compose = require("flora.compose")
local Frames = require("flora.frames")
local Paint = require("flora.paint")
local Plant = require("flora.plant")
local Flora = dofile("tests/perimeter_flora.lua")

local M = {}
local MM = 72 / 25.4
M.PAPERS = Flora.PAPERS

function M.spec(paper, margins, titled, seed)
  local m = type(margins) == "table" and margins or { margins, margins, margins, margins }
  local spec = Flora.spec(12, paper, titled, "light", seed, false, m)
  spec.layout = "surround"
  -- The title's box is the page's first line, and its end the head's.
  if titled then spec.header_right = spec.lines[1].x1 end
  return spec
end

-- A 16:9 slide of a presentation theme, titled or not, as its class and
-- theme measure it: margins of 25 and `right` mm, the text block down to the
-- paper's foot, the title in a box of its own at its top.
function M.theme(titled, right)
  local spec = M.spec(M.PAPERS[1], { 25.1, right, 1.4, 5.63 }, titled, 11)
  local t = spec.text
  -- The inset in the tune alone, as settings give it.
  spec.header, spec.top_inset, spec.reserve = "margin", nil, {}
  spec.lines = { { x0 = t.x0, y0 = t.y1 - 137, x1 = t.x0 + 210, y1 = t.y1 - 128 }, { x0 = t.x0, y0 = t.y1 - 151, x1 = t.x0 + 170, y1 = t.y1 - 142 } }
  if titled then
    table.insert(spec.lines, 1, { x0 = t.x0, y0 = t.y1 - 41, x1 = t.x0 + 101, y1 = t.y1 - 28 })
    spec.frametitle_height, spec.header_right = 52, t.x0 + 101
  end
  spec.tune = { plant = { root = 0.78, root_width = 2.2, tip_width = 1.2, stem_brush = 0.5, end_taper = 0.06, fork_ratio = 0.8 },
    gesture = { edge = 0.10, top_inset = 20, header_clip = 1, header_gap = 12 }, compose = { hero_shift = 21 } }
  return spec
end

-- The page's top inset, pt, from the spec or its tune.
function M.inset(spec)
  return spec.top_inset or spec.tune and spec.tune.gesture and spec.tune.gesture.top_inset or 0
end

-- Paints `spec` and returns the painter and how close the page's main stems
-- come to the paper on the sides and along the foot or top, and how far
-- into the text block they reach (0: not at all): { side, foot, text }, in
-- pt on the paper. Nothing is known of a page grown without a frame map
-- (layout=left).
function M.page(spec)
  local main, on_frame = Plant.main, spec.on_frame
  local W, H = spec.width, spec.height
  local t = { x0 = spec.text.x0, y0 = spec.text.y0, x1 = spec.text.x1, y1 = spec.text.y1 }
  local frame
  local r = { side = math.huge, foot = math.huge, text = 0 }
  spec.on_frame = function(f) frame = f end
  rawset(Plant, "main", function(...)
    local st, corner, cap = main(...)
    local m = frame and frame.map
    for i, q in ipairs(m and st.pts or {}) do
      local x, y = Frames.apply(m, q[1], q[2])
      local w = Plant.width_at(st, st.cum[i]) / 2 * math.abs(m[1] + m[2])
      local dx, dy = math.min(x, W - x) - w, math.min(y, H - y) - w
      if dx < dy then r.side = math.min(r.side, dx) else r.foot = math.min(r.foot, dy) end
      r.text = math.max(r.text, math.min(x - t.x0, t.x1 - x, y - t.y0, t.y1 - y) + w)
    end
    return st, corner, cap
  end)
  Paint.reset_resources()
  local ok, pt = pcall(Compose.page, spec)
  rawset(Plant, "main", main)
  spec.on_frame = on_frame
  if not ok then error(pt, 0) end
  return pt, r
end

-- Where the paint of `pt`, a page of `spec` as M.page left it, shows, read
-- from the ends of its paths, the page's own clips applied: `text`, how many
-- squares of 1 mm in the text block hold any; and `top`, the share of the
-- band over the block that does, in stretches of 5 mm from where the upper
-- plant's foot may start (nil where a title leaves none). `block`, when given, stands in for the text block.
function M.ink(spec, pt, block)
  local W, H, t = spec.width, spec.height, block or spec.text
  local ceil = math.min(H - M.inset(spec), pt.header_clip or H)
  local cut = {}
  for _, r in ipairs(spec.reserve or {}) do cut[#cut + 1] = r end
  local from = 0
  for _, f in ipairs(pt.frames) do
    local s = f.spec
    if s.clip_x1 then
      local ax, ay = Frames.apply(f.map, s.clip_x1, 0)
      local bx, by = Frames.apply(f.map, s.width, s.clip_y1)
      cut[#cut + 1] = { math.min(ax, bx), math.min(ay, by), math.max(ax, bx), math.max(ay, by) }
      from = math.max(ax, bx)
    end
  end
  local cells, text, stretch, top = {}, 0, {}, 0
  local function point(x, y)
    if x < 0 or x > W or y < 0 or y > ceil then return end
    for _, r in ipairs(cut) do if x > r[1] and x < r[3] and y > r[2] and y < r[4] then return end end
    if x > t.x0 and x < t.x1 and y > t.y0 and y < t.y1 then
      local key = math.floor(x / MM) * 1000 + math.floor(y / MM)
      if not cells[key] then cells[key], text = true, text + 1 end
    elseif y >= t.y1 and x > from and x < t.x1 then
      local i = math.floor((x - from) / (5 * MM))
      if not stretch[i] then stretch[i], top = true, top + 1 end
    end
  end
  -- What is painted inside a shape's own clip (a shading's box) shows no
  -- further out than the clip's path, which counts in its place. A clip as
  -- wide as half the page is the page's or a plant's.
  local open, shapes = {}, 0
  for _, chunk in ipairs(pt.out) do
    if chunk:find("W n", 1, true) then
      local x0, x1 = math.huge, -math.huge
      Flora.each_point(chunk, function(x) x0, x1 = math.min(x0, x), math.max(x1, x) end)
      local shape = x1 - x0 < W / 2
      if shape and shapes == 0 then Flora.each_point(chunk, point) end
      open[#open + 1], shapes = shape, shapes + (shape and 1 or 0)
    elseif chunk:find("^q /%S+ gs$") then  -- a transparency group
      open[#open + 1] = false
    elseif chunk == "Q" then
      if table.remove(open) then shapes = shapes - 1 end
    elseif shapes == 0 then
      Flora.each_point(chunk, point)
    end
  end
  assert(#open == 0, "a clip is left open")
  local n = math.ceil((t.x1 - from) / (5 * MM))
  return { text = text, top = n > 0 and top / n or nil }
end

return M
