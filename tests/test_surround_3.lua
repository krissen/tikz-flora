-- layout=surround and a running head: header_clip on or off, a head on the
-- page or none, a top inset or none, scaled plants and whole ones, and room
-- for the top under the head's clip or not. With the clip on, nothing shows
-- in the head's own box, whatever else the page asks for.

local H = dofile("tests/helper.lua")
local S = dofile("tests/surround_page.lua")
local Frames = require("flora.frames")
local Tune = require("flora.tune")

local MM = 72 / 25.4
local GAP, HEAD = 4, 9

-- The head stands `over` pt over the text block.
local function page(clip, head, inset, mm, over)
  local s = S.spec(S.PAPERS[1], { mm, mm, mm, 16 }, true, 3)
  s.header_y, s.running_head, s.reserve = s.text.y1 + over, head, {}
  s.top_inset = nil
  s.tune = { gesture = { header_clip = clip, header_gap = GAP, top_inset = inset } }
  return s
end

-- The header clip's line on page `s`, laid out but not painted.
local function clip_of(s)
  return Tune._with(s.tune, function() return Frames.of(s).clip_y end)
end

for _, mm in ipairs({ 12, 25 }) do
  for _, over in ipairs({ 6, 25 }) do
    for _, inset in ipairs({ 0, 20 }) do
      local tag = string.format("%d mm, head %d pt up, inset %d", mm, over, inset)
      local s = page(1, true, inset, mm, over)
      local line = s.header_y - GAP
      local t, W, PH = s.text, s.width, s.height
      local box = { x0 = t.x0, y0 = s.header_y, x1 = t.x1, y1 = s.header_y + HEAD }
      local pt = S.page(s)
      H.check(math.abs((pt.header_clip or 0) - line) < 0.01, string.format("%s: the clip lies at %.1f, not under the head at %.1f", tag, pt.header_clip or 0, line))
      H.check(S.ink(s, pt, box).text == 0, tag .. ": paint shows in the running head")
      local k = math.abs(pt.frames[2].map[1])
      H.check((k < 1) == (mm == 12 or over == 25), string.format("%s: the right plant's scale is %.2f", tag, k))
      -- Where there is room for it the top runs over the block, under the line.
      local edge = pt.frames[2].map[6]
      if over == 25 then H.check(math.abs(edge - math.min(line, PH - inset)) < 0.01, string.format("%s: the top hangs from %.1f", tag, edge)) end

      for _, head in ipairs({ true, false }) do
        H.check(clip_of(page(0, head, inset, mm, over)) == nil, tag .. ": header_clip=0 clips")
      end

      -- Without a head the line is raised to the inset; a page that does not
      -- say has one if its place or its lines show it.
      for _, c in ipairs({ { false, false, PH - inset }, { nil, false, line }, { nil, true, line } }) do
        s = page(1, c[1], inset, mm, c[2] and 0 or over)
        if c[2] then
          s.header_y = s.text.y1
          s.lines[#s.lines + 1] = { x0 = W / 2, y0 = s.header_y + 1, x1 = W / 2 + 40, y1 = s.header_y + 8 }
        end
        local want = c[2] and s.header_y - GAP or c[3]
        local at = clip_of(s)
        H.check(math.abs((at or 0) - want) < 0.01, string.format("%s, running_head %s%s: the clip lies at %.1f, not %.1f", tag, tostring(c[1]), c[2] and " with a line" or "", at or 0, want))
      end
    end
  end
end
-- Without the clip the same page has paint there, so the pages try it.
do
  local s = page(0, true, 0, 12, 25)
  local t = s.text
  local box = { x0 = t.x0, y0 = s.header_y, x1 = t.x1, y1 = s.header_y + HEAD }
  H.check(S.ink(s, S.page(s), box).text > 0, "a page without the clip has no paint in its running head")
end

H.done("surround_3")
