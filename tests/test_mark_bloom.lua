-- The running-head mark against the corner bloom (compose.lua): a mark that
-- a reserved area has moved or made smaller is left out where it meets the
-- bloom's oval, unless gesture.mark_over_bloom keeps it; every other page's
-- mark stands where it stood. The log says so once a page (init.lua).
local H = dofile("tests/helper.lua")
local Compose = require("flora.compose")
local Flower = require("flora.flower")
local Frames = require("flora.frames")
local Grow = require("flora.grow")
local Orn = require("flora.ornaments")
local Paint = require("flora.paint")
local Rng = require("flora.rng")
local Serial = require("flora.serial")
local Tune = require("flora.tune")

local K = Compose.MARK
local W, PH = 453.54, 256.07

-- ------------------------------------------------------------------
-- The oval holds every style's petals over the tilts the tuner offers, 0
-- to 70, and is not much larger than they need. 119 and 284 are the seeds of 1 to
-- 300 whose wedge, the style that reaches furthest, comes nearest its edge
-- (`just mark-measure bloom`); the wedge is tried at more seeds and tilts.
do
  local styles = {}
  for style in pairs(Tune.blooms) do styles[#styles + 1] = style end
  table.sort(styles)
  H.check(#styles >= 5, "every bloom style is measured")
  for _, style in ipairs(styles) do
    local wedge = style == "wedge"
    for _, tilt in ipairs(wedge and { 0, 15, 35, 50, 70 } or { 0, 35, 70 }) do
      Tune._with({ hero = { style = style, tilt = tilt } }, function()
        local side, down, up = Compose.bloom_extent()
        local far, at = 0, nil
        for _, seed in ipairs(wedge and { 1, 4, 119, 284 } or { 1, 119, 284 }) do
          local pt = Paint.new({ backend = "pdf" })
          pt.probe = function(x, y, pad)
            local u, v = (math.abs(x) + pad) / (28 * side), (math.abs(y) + pad) / (28 * (y < 0 and down or up))
            local d = math.sqrt(u * u + v * v)
            if d > far then far, at = d, seed end
          end
          Flower.hero(pt, Rng.new(seed):fork("hero"), { 0, 0, 28 })
        end
        H.check(far > 0.8 and far <= 1, string.format("%s, tilt %g: a petal reaches %.3f of the bloom's oval (seed %s)", style, tilt, far, at))
      end)
    end
  end
end

-- ------------------------------------------------------------------
-- Reserve x layout x header mode x setting x path.

-- The page of a 16:9 slide: `mode` margin or body, titled or not.
local function page(layout, mode, reserve, over, parity)
  local titled = mode ~= "untitled"
  local s = {
    width = W, height = PH, header_y = 240.09, running_head = true, seed = 3, page = parity or 1,
    text = { x0 = 71.13, y0 = 20, x1 = W - 71.13, y1 = 240.09 },
    lines = { { x0 = 71.13, x1 = W - 71.13, y0 = 90, y1 = 100 } },
    layout = layout, header = mode == "body" and "body" or "margin", frametitle = titled,
    mix = { density = 0.1 }, reserve = reserve,
    tune = { gesture = { top_inset = 20, header_clip = 1, header_gap = 12, mark_over_bloom = over }, compose = { hero_shift = 21 } },
  }
  if mode == "body" then s.body_top = 214 end
  if titled then
    s.frametitle_height, s.header_right = 26, 200
    -- The title starts right of the mark's rule span on the margin page, so
    -- its band is as deep as an untitled page's.
    if mode == "body" then s.lines[2] = { x0 = 71.13, x1 = 200, y0 = 218, y1 = 236 } end
  end
  return s
end

-- Each reserve as boxes on both sides of the page, so that a mirrored
-- plant's mark meets it as the left one's does.
local function both(x0, y0, x1, y1)
  return { { x0, y0, x1, y1 }, { W - x1, y0, W - x0, y1 } }
end
local CM = 28.45
local reserves = {
  { name = "none", boxes = {} },
  { name = "foot", boxes = both(0, 0, 3 * CM, 40), still = true },
  { name = "corner", boxes = both(0, PH - 1.2 * CM, 3 * CM, PH) },
  { name = "inset corner", boxes = both(0.8 * CM, PH - 1.6 * CM, 3.4 * CM, PH - 0.4 * CM) },
  { name = "beside", boxes = both(84, 150, 110, PH) },
  { name = "deep corner", boxes = both(0, 165, 3 * CM, PH) },
}

local function key(m) return string.format("%d %.4f %.4f", m.frame, m.size, m.y) end
local function keys(marks)
  local out = {}
  for i, m in ipairs(marks) do out[i] = key(m) end
  return table.concat(out, "; ")
end

-- Whether a mark at centre (hx, m.y), its box widened by `e` on every side,
-- by default what a kind may paint past it, meets the oval round `hero`.
local function meets(m, hx, hero, e)
  local half = m.size / 2 + (e or K.clear * m.size)
  local x, y, R = hero[1], hero[2], hero[3]
  local side, down, up = Compose.bloom_extent()
  local dx = math.max(math.abs(hx - x) - half, 0) / (R * side)
  -- The nearest of the box's heights to the centre, on its own side.
  local lo, hi = m.y - half - y, m.y + half - y
  local dy = lo > 0 and lo / (R * up) or hi < 0 and -hi / (R * down) or 0
  return dx * dx + dy * dy < 1
end

-- What C.page does with the plants' growth left out (a mark's place takes
-- no part in it): the marks painted, each plant's hero and mark centre, and
-- what C.header_mark returned for each plant.
local function painted(spec)
  local saved, out = {}, { marks = {}, heroes = {}, hx = {}, said = 0 }
  local none = function() end
  for _, k in ipairs({ "node_leaves", "tips", "holes", "details" }) do saved[k], Grow[k] = Grow[k], none end
  local draw, hero, header_mark = Orn.draw, Flower.hero, Compose.header_mark
  -- The heroes as the plants place them, not painted; a scaled plant's
  -- (surround's in a narrow margin) in the page's pt, as its mark is.
  local scale = 1
  Flower.hero = function(_, _, h) out.heroes[#out.heroes + 1] = { h[1] * scale, h[2] * scale, h[3] * scale } end
  Compose.header_mark = function(fs, ...)
    local m, band, why = header_mark(fs, ...)
    if why == "bloom" then out.said = out.said + 1 end
    return m, band, why
  end
  Orn.draw = function(kind, _, _, box)
    if kind.slot == "header" then
      out.boxes = out.boxes or {}
      out.boxes[#out.boxes + 1] = { size = box[3] - box[1], y = (box[2] + box[4]) / 2, x = (box[1] + box[3]) / 2 }
    end
  end
  spec.on_frame = function(f)
    scale = f.spec.scale or 1
    out.hx[#out.hx + 1] = (f.spec.at_size or f.spec).text.x0 - 6
  end
  Paint.reset_resources()
  local ok, pt = pcall(Compose.page, spec)
  for k, fn in pairs(saved) do Grow[k] = fn end
  Orn.draw, Flower.hero, Compose.header_mark = draw, hero, header_mark
  assert(ok, pt)
  if #out.hx == 0 then out.hx[1] = spec.text.x0 - 6 end
  out.body = pt:body()
  return out
end

local cells, left_out, moved_clear, kept_still, painted_marks = 0, 0, 0, 0, 0
local by_layout, marked = {}, {}
local modes = { "untitled", "margin", "body" }
for _, layout in ipairs(Frames.order) do
  -- The perimeter band has no corner bloom.
  for parity = 1, layout == "split" and 2 or 1 do
    if layout ~= "perimeter" then
      for _, mode in ipairs(modes) do
        local free = Compose.header_marks(page(layout, mode, {}, 0, parity))
        for _, r in ipairs(reserves) do
          local tag = string.format("%s %d, %s, %s", layout, parity, mode, r.name)
          local function spec(over) return page(layout, mode, r.boxes, over, parity) end
          local keep, _, none = Compose.header_marks(spec(1))
          local def, cut, n = Compose.header_marks(spec(0))
          local on, off = painted(spec(1)), painted(spec(0))
          H.check(none == 0 and on.said == 0, tag .. ": nothing is left out for the bloom with the setting on")

          -- What the rule should do, from the marks the setting keeps, the
          -- marks of the page without the reserve and the heroes painted.
          local was, expected, gone = {}, {}, 0
          for _, m in ipairs(free) do was[key(m)] = true end
          for _, m in ipairs(keep) do
            local hx, hero = on.hx[m.frame], on.heroes[m.frame]
            if was[key(m)] or not meets(m, hx, hero) then
              expected[#expected + 1] = m
              if was[key(m)] then kept_still = kept_still + 1 else moved_clear = moved_clear + 1 end
            else
              gone = gone + 1
            end
          end
          H.check(keys(def) == keys(expected) and n == gone, string.format(
            "%s: marks {%s} with %d left out, expected {%s} with %d", tag, keys(def), n, keys(expected), gone))

          -- The page paints the marks placed, and is told the same.
          for name, side in pairs({ on = { on, keep }, off = { off, def } }) do
            local boxes, list = side[1].boxes or {}, side[2]
            H.check(#boxes == #list, string.format("%s, %s: C.page paints %d marks, mark_layout places %d", tag, name, #boxes, #list))
            for i, m in ipairs(list) do
              local b = boxes[i]
              H.check(b and math.abs(b.size - m.size) < 1e-6 and math.abs(b.y - m.y) < 1e-6
                and math.abs(b.x - side[1].hx[m.frame]) < 1e-6, tag .. ", " .. name .. ": C.page paints a mark elsewhere")
              painted_marks = painted_marks + 1
            end
          end
          H.check(off.said == n, string.format("%s: C.header_mark left out %d marks, mark_layout %d", tag, off.said, n))

          -- The cut lines place the same marks, as a reused page needs.
          local again, _, m2 = Compose.mark_layout(spec(0)):place(cut)
          H.check(keys(again) == keys(def) and m2 == n, tag .. ": the lines kept place other marks")

          if r.name == "none" or r.still then
            H.check(on.body == off.body and keys(keep) == keys(free), tag .. ": a page the reserve leaves alone changed")
          end
          cells, left_out = cells + 1, left_out + n
          by_layout[layout] = (by_layout[layout] or 0) + n
          marked[layout] = (marked[layout] or 0) + #keep
        end
      end
    end
  end
end
for _, layout in ipairs(Frames.order) do
  if marked[layout] then
    print(string.format("  %s: %d marks, %d of them left out", layout, marked[layout], by_layout[layout]))
    H.check(marked[layout] == 0 or by_layout[layout] > 0, layout .. ": no cell pushes a mark onto the bloom")
  end
end
H.check(left_out > 0 and moved_clear > 0 and kept_still > 0, string.format(
  "the matrix must leave marks out (%d), move some clear (%d) and leave some alone (%d)", left_out, moved_clear, kept_still))
print(string.format("bloom matrix: %d cells, %d marks painted, %d left out, %d moved clear, %d not moved",
  cells, painted_marks, left_out, moved_clear, kept_still))

-- The margin at the oval: a corner reserve that reaches down a little
-- further each time pushes the mark onto the bloom from above. A mark whose
-- rays alone reach the oval is left out; one short of it by less than the
-- clearance placement keeps to a reserve stays.
do
  local hero
  local rays, close = 0, 0
  for low = PH - 10, 120, -0.5 do
    local function spec(over) return page("left", "untitled", { { 0, low, 3 * CM, PH } }, over) end
    local m = Compose.header_marks(spec(1))[1]
    if m then
      hero = hero or painted(spec(1)).heroes[1]
      local hx = spec(1).text.x0 - 6
      local def, _, n = Compose.header_marks(spec(0))
      local by_rays = meets(m, hx, hero) and not meets(m, hx, hero, 0)
      local by_head = not meets(m, hx, hero) and meets(m, hx, hero, K.clear * m.size + K.head)
      if by_rays then
        rays = rays + 1
        H.check(#def == 0 and n == 1, string.format("reserve down to %g: a mark whose rays reach the bloom stays", low))
      elseif by_head then
        close = close + 1
        H.check(#def == 1 and n == 0, string.format("reserve down to %g: a mark that does not reach the bloom is left out", low))
      end
    end
  end
  H.check(rays > 0 and close > 0, string.format("no page tries the margin: %d by its rays, %d by the clearance", rays, close))
  print(string.format("bloom margin: %d marks reach the oval by their rays alone, %d fall short by less than the clearance", rays, close))
end

-- ------------------------------------------------------------------
-- The log line, through flora.page and \florasetup: once for each page
-- shipped, whoever paints it; none with the setting, for the document or
-- for one page, nor without a reserve.
do
  local log = {}
  _G.tex = { sprint = function() end, error = function(m) error(m) end }
  _G.texio = { write_nl = function(_, s) log[#log + 1] = s end }
  local paint = Compose.page
  Compose.page = function() return { defs = {}, out = {} } end
  local Flora = require("flora.init")
  local s = page("surround", "untitled", {}, 0)
  local function lines(render, change)
    log = {}
    Flora.page({ width = W .. "pt", height = PH .. "pt", text_x0 = s.text.x0 .. "pt", text_x1 = s.text.x1 .. "pt",
      text_y0 = "20pt", text_y1 = "240.09pt", header_y = "240.09pt", seed = "3", page = 7,
      prepare_spec = function(spec)
        spec.running_head = true
        if change then change(spec) end
      end, render_page = render })
    local n = 0
    for _, l in ipairs(log) do if l == "flora: page 7 " .. Compose.MARK_LEFT_OUT then n = n + 1 end end
    return n
  end
  local base = "layout=surround, header=margin, tune={gesture={top_inset=20, header_clip=1}, compose={hero_shift=21}}"
  Flora.setup(base)
  H.check(lines() == 0, "a page without a reserve logs a mark left out")
  Flora.add_reserve("0pt", (PH - 1.2 * CM) .. "pt", (3 * CM) .. "pt", PH .. "pt")
  H.check(lines() == 1, "a mark left out is logged once")
  H.check(lines(function() return true end) == 1, "a page an adapter takes from its cache logs the mark left out, once")
  -- A page an adapter paints may hold what compose cannot lay out; the
  -- check for the log must not stop it.
  for name, change in pairs({
    ["an unknown layout"] = function(spec) spec.layout = "mine" end,
    ["a cycle"] = function(spec) spec.own = spec end,
    ["no text block"] = function(spec) spec.text = nil end,
  }) do
    local rendered = 0
    local ok, n = pcall(lines, function() rendered = rendered + 1; return true end, change)
    H.check(ok and rendered == 1 and n == 0, "an adapter's page with " .. name .. " is stopped by the log's check: " .. tostring(n))
  end
  Flora.setup("tune={gesture={mark_over_bloom=1}}", true)
  H.check(lines() == 0, "\\florathispage{tune=...} keeps the mark on its page")
  H.check(lines() == 1, "\\florathispage's setting ends with its page")
  Flora.setup("tune={gesture.mark_over_bloom=1}")
  H.check(lines() == 0, "\\florasetup{tune=...} keeps the mark")
  Compose.page = paint
  _G.tex, _G.texio = nil, nil
end

-- Frames laid out only to place marks (spec._placing) are the page's own,
-- save that a curved frame, which has no running head, leaves out the lines
-- and reserves: they are slow to carry through its inverse, and every page
-- with a reserve places its marks before it is painted.
do
  local curved = 0
  for _, layout in ipairs(Frames.order) do
    local function frames(placing)
      local s = page(layout, "margin", { { 0, 60, W, PH } }, 0)
      if layout == "perimeter" then s.perimeter_width, s.perimeter_flora = 12, "vine"; s.text.y0, s.text.y1, s.header_y = 60, 196, nil end
      s._placing = placing
      return Frames.of(s)
    end
    local painting, placing = frames(nil), frames(true)
    H.check(#painting > 0 and #painting == #placing, layout .. ": placing marks lays out other frames")
    for k, f in ipairs(placing) do
      local a, b = painting[k].spec, f.spec
      if f.inv then
        curved = curved + 1
        H.check(b.header_y == nil and b.lines == nil and #b.reserve == 0, layout .. ": a curved frame carries lines or reserves to place no mark")
        H.check(#a.reserve > 0 and a.lines ~= nil, layout .. ": a painted curved frame lost its lines or reserves")
      else
        H.check(a.header_y == b.header_y and Serial.encode({ a.lines, a.reserve }) == Serial.encode({ b.lines, b.reserve }),
          layout .. ": placing marks changed an affine frame")
      end
    end
  end
  H.check(curved >= 4, "the wreath and the scrollwork have curved frames")
end

-- The spec given is not changed by placing its marks.
do
  local s = page("surround", "untitled", reserves[3].boxes, 0)
  local before = Serial.encode(s)
  Compose.header_marks(s)
  H.check(Serial.encode(s) == before, "placing the marks changed the spec")
end

H.done("test_mark_bloom")
