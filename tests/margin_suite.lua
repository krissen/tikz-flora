-- The layouts whose plants are fitted to their margins (frames.lua's FITTED)
-- in every margin: paper x margin x form, each cell with a seed dealt in turn
-- (FLORA_MARGIN_SEEDS=n: with each of the first n). left, right, split and
-- centered lie on a page full of lines, with a frame title or not; flank and
-- title have lines as wide as the block or 0.45 of the page. Returns a
-- function of the test's name and its layouts, as test_margin_*.lua share
-- them out. On every page
--
--   lines  the paint keeps off the text lines, but for the little a leaf or
--          a petal may reach
--   title  no paint shows in the frame title's own box
--   stem   the main stems keep on the paper, and out of the text beside them
--   hero   every main stem reaches its bloom, with no corner on the way; in
--          the margins that once folded it too (surround_page's M.unfolded)
--   crest  title's crest lies over the title, on the page's centre line
--   short  title has both its plants over a title of any width, in the page's
--          middle or beside it
--   scale  a plant is drawn no smaller than its margin asks for: whole where
--          that is 25 mm, over a foot of 15 mm (flank goes by the room
--          beside its column alone)
--   clip   the header clip lies where the theme has it
--   eased  the stems do not jump where a plant stops being scaled
--          (tests/surround_page.lua's M.eased, with three seeds)
--
-- FLORA_MATRIX_VERBOSE=1 prints what each page measures.

local H = dofile("tests/helper.lua")
local S = dofile("tests/surround_page.lua")
local Frames = require("flora.frames")

local MARGINS = { 8, 12, 16, 20, 25, 30 }
-- Pages whose margins are not alike: left, right, foot, top, mm.
local WIDE_SIDE = { { 50, 50, 15, 25 }, { 50, 50, 10, 25 } }
-- And flank's over a low foot, which its plants' size does not count, under
-- a line at the block's very foot. Lowered out of the text, a run may come
-- nearer the paper's edge than a scaled one does elsewhere, but not over it.
local LOW_FOOT = { { 16, 16, 6, 25 }, { 20, 20, 6, 25 }, { 24, 24, 7, 25 }, { 26, 26, 8, 25 }, { 28, 28, 9, 25 }, { 36, 36, 7, 25 } }
-- Squares of 1 mm on the lines that may hold paint, and in margins under
-- 9 mm, where a plant is at its smallest.
local LINES = 4
local LINES_NARROW = { left = 6, right = 6, centered = 10, flank = 35, title = 0 }
-- How near the paper's edge a scaled stem may come, pt, a whole one, and
-- title's in margins under 9 mm, where it is scaled further than the others.
local EDGE, EDGE_WHOLE, EDGE_TITLE = 3.5, 0, 3
-- The sharpest corner a stem over a title may have, degrees.
local TURN = 45

-- Titles, pt wide and right of the page's middle, that end short of a plant.
local SHORT = { { 40, 0 }, { 60, -80 } }

local seeds_asked = tonumber(os.getenv("FLORA_MARGIN_SEEDS") or "")
local verbose = os.getenv("FLORA_MATRIX_VERBOSE")
local SEEDS = { 1, 2, 3 }
local FULL_TEXT = { left = true, right = true, split = true, centered = true }

local function check(tag, layout, spec, mm, k_least, edge)
  local t = spec.text
  local pt, stem = S.page(spec)
  local lines = S.ink_in(spec, pt, spec.lines)
  local title = spec.frametitle and S.ink_in(spec, pt, { spec.lines[1] }) or 0
  if verbose then
    io.stderr:write(string.format("%-40s lines %3d  title %d  side %5.1f  foot %5.1f  into %5.1f  missed %d\n",
      tag, lines, title, stem.side, stem.foot, stem.text, stem.missed))
  end
  H.check(lines <= (mm < 9 and LINES_NARROW[layout] or LINES), string.format("%s: %d mm2 of the lines hold paint", tag, lines))
  H.check(title == 0, string.format("%s: %d mm2 of the frame title hold paint", tag, title))
  H.check(stem.missed == 0, string.format("%s: %d main stems miss their bloom, by %.0f pt", tag, stem.missed, stem.past))
  H.check(stem.turn < (layout == "title" and TURN or S.TURN), string.format("%s: a main stem turns %.0f degrees at once", tag, stem.turn))
  for _, p in ipairs(layout == "title" and Frames.of(spec).title or {}) do
    local b = p.box
    H.check(p.slot ~= "crest" or math.abs(b[1] + b[3] - spec.width) < 0.01 and b[2] >= spec.title.y1 and b[4] <= spec.height,
      string.format("%s: the crest lies at %.0f %.0f %.0f %.0f", tag, b[1], b[2], b[3], b[4]))
  end
  if FULL_TEXT[layout] then
    H.check(stem.text <= 0, string.format("%s: a main stem reaches %.1f pt into the text block", tag, stem.text))
  end
  local whole = true
  for i, f in ipairs(pt.frames or {}) do
    local k = f.map and math.abs(f.map[1] + f.map[2]) or 1
    if k < 1 then whole = false end
    H.check(k > k_least - 0.02, string.format("%s: plant %d is drawn at %.2f, not %.2f", tag, i, k, k_least))
  end
  edge = edge or whole and EDGE_WHOLE or layout == "title" and mm < 9 and EDGE_TITLE or EDGE
  H.check(math.min(stem.side, stem.foot) >= edge, string.format("%s: a main stem comes %.1f pt from the paper's edge", tag, math.min(stem.side, stem.foot)))
  if spec.frametitle then
    H.check(math.abs((pt.header_clip or 0) - (t.y1 - 12)) < 0.01, string.format("%s: the header clip lies at %.1f", tag, pt.header_clip or 0))
  end
end

return function(name, layouts, papers)
  local n = 0
  local function each(tag, layout, make, mm, k_least, edge)
    n = n + 1
    for i = 1, seeds_asked or 1 do
      local seed = SEEDS[seeds_asked and i or (n - 1) % #SEEDS + 1]
      check(string.format("%s, %s, seed %d", layout, tag, seed), layout, make(seed), mm, k_least, edge)
    end
  end
  for _, layout in ipairs(layouts) do
    local page = FULL_TEXT[layout] and S.text_page or S.title_page
    for _, p in ipairs(papers or { 1, 2, 3 }) do
      local paper = S.PAPERS[p]
      for _, form in ipairs({ false, true }) do
        local what = FULL_TEXT[layout] and (form and ", title" or "") or (form and ", wide lines" or ", short lines")
        for _, mm in ipairs(MARGINS) do
          each(string.format("%s, %d mm%s", paper[1], mm, what), layout, function(seed) return page(paper, mm, form, seed, layout) end,
            mm, layout == "flank" and not form and 1 or math.min(1, mm / 25))
        end
      end
      for _, form in ipairs({ false, true }) do
        local tag = string.format("%s, %s%s", layout, paper[1], form and ", title or wide lines" or "")
        local function make(m, seed) return page(paper, m, form, seed, layout) end
        S.eased(H, tag, make, FULL_TEXT[layout])
        S.unfolded(H, tag, make)
      end
      if FULL_TEXT[layout] and paper[1] == "A4" then
        for _, m in ipairs(WIDE_SIDE) do
          each(string.format("A4, foot %d mm", m[3]), layout, function(seed) return page(paper, m, false, seed, layout) end, 50, math.min(1, m[3] / 15))
        end
      end
    end
    if layout == "title" then
      for _, p in ipairs(papers or { 1, 2, 3 }) do
        -- As low as the README says the plants keep clear, with every seed.
        for seed = 1, 3 do
          check(string.format("title, %s, 8 mm over it, seed %d", S.PAPERS[p][1], seed), layout,
            page(S.PAPERS[p], { 28, 28, 25, 8 }, true, seed, layout), 8, 8 / 25)
        end
        for _, over in ipairs({ 12, 25, "mid" }) do
          for _, s in ipairs(SHORT) do
            local tag = string.format("%s, a title of %d pt, %d pt off, %s over", S.PAPERS[p][1], s[1], s[2], over)
            local function make(seed) return S.title_line(S.PAPERS[p], s[1], over, seed, s[2]) end
            for seed = 1, 3 do
              local plants = #Frames.of(make(seed))
              H.check(plants == 2, string.format("%s, seed %d: %d plants of 2", tag, seed, plants))
            end
            each(tag, layout, make, over == "mid" and 25 or over, over == 12 and 12 / 25 or 1)
          end
        end
      end
    end
    if layout == "flank" then
      for _, p in ipairs(papers or { 1, 2, 3 }) do
        for _, m in ipairs(LOW_FOOT) do
          each(string.format("%s, %d mm over a foot of %d", S.PAPERS[p][1], m[1], m[3]), layout,
            function(seed) return page(S.PAPERS[p], m, true, seed, layout) end, m[1], math.min(1, m[1] / 25), 0)
        end
      end
    end
  end
  H.done(name)
end
