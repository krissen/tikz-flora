-- layout=surround in every margin: paper x margin x frame title, each cell
-- with a seed dealt in turn (FLORA_SURROUND_SEEDS=n: with each of the first
-- n), and the pages of a presentation theme. Returns a function of the
-- test's name and its papers' numbers (tests/surround_page.lua's PAPERS), as test_surround_*.lua
-- share them out. On every page
--
--   text   the paint keeps out of the text block, but for the little a leaf
--          or a petal may reach
--   stem   the main stems keep on the paper and out of the text block
--   top    the border runs along the top, between the top inset and the
--          text block or beside the frame title
--
-- A text block that leaves no room at the paper's foot, or under the top
-- inset, has the border over that end of it, and the end is not checked.
-- The plants of a margin of 25 mm or more are not scaled, and are held only
-- to what they have always kept: their stem may lie on the paper's edge,
-- and on a slide it can overshoot the hero, into the text.
--
-- FLORA_MATRIX_VERBOSE=1 prints what each page measures.

local H = dofile("tests/helper.lua")
local S = dofile("tests/surround_page.lua")

local MM = 72 / 25.4
local MARGINS = { 8, 12, 16, 20, 25, 30 }
local THEME = { 25.1, 10, 1.4, 5.63 }
-- The most and the least a page may measure: `text` in squares of 1 mm
-- that hold paint, `side`, `foot` and `into` (the text) in pt of the main
-- stems, `top` as the share of the top's stretches with paint. `beside` is
-- the top beside a title; `wide` holds with a side margin of 25 mm or more,
-- `overshot` on a slide with both so wide.
local LIMIT = { text = 20, side = 3.5, foot = 4, into = 0, top = 0.9 }
local BESIDE, WIDE, OVERSHOT = { top = 0.6 }, { side = -2.5 }, { text = 80, into = 30 }
-- How far a run laid over the text block takes of it, pt.
local OVER = 40

local seeds_asked = tonumber(os.getenv("FLORA_SURROUND_SEEDS") or "")
local verbose = os.getenv("FLORA_MATRIX_VERBOSE")
local SEEDS = { 1, 2, 3 }

local function check(tag, spec)
  local t, W, PH = spec.text, spec.width, spec.height
  local block = { x0 = t.x0, y0 = t.y0, x1 = t.x1, y1 = t.y1 }
  local under = PH - (spec.top_inset or 0)
  local over_foot, over_top = t.y0 < 6 * MM, under - t.y1 < 4 * MM
  local limit = {}
  local function lay(l) for k, v in pairs(l) do limit[k] = v end end
  lay(LIMIT)
  if over_foot then block.y0 = OVER end
  if over_top and spec.frametitle then
    block.y1 = t.y1 - spec.frametitle_height
    lay(BESIDE)
  elseif over_top then
    block.y1 = under - OVER
  end
  if over_foot or over_top then limit.into = math.huge end
  local narrow, wide = math.min(t.x0, W - t.x1), math.max(t.x0, W - t.x1)
  if wide > 24.9 * MM then lay(WIDE) end
  if narrow > 24.9 * MM and W < 500 then lay(OVERSHOT) end
  local pt, stem = S.page(spec)
  local ink = S.ink(spec, pt, block)
  if verbose then
    io.stderr:write(string.format("%-28s text %4d  side %5.1f  foot %5.1f  into %5.1f  top %.2f\n", tag, ink.text, stem.side, stem.foot, stem.text, ink.top))
  end
  H.check(ink.text <= limit.text, string.format("%s: %d mm2 of the text block hold paint", tag, ink.text))
  H.check(stem.side >= limit.side, string.format("%s: a main stem comes %.1f pt from the paper's side", tag, stem.side))
  H.check(stem.foot >= limit.foot, string.format("%s: a main stem comes %.1f pt from the paper's foot or top", tag, stem.foot))
  H.check(stem.text <= limit.into, string.format("%s: a main stem reaches %.1f pt into the text block", tag, stem.text))
  H.check(ink.top >= limit.top, string.format("%s: %.0f%% of the top has paint", tag, 100 * ink.top))
end

return function(name, papers)
  local n = 0
  local function each(tag, make)
    n = n + 1
    for i = 1, seeds_asked or 1 do
      local seed = SEEDS[seeds_asked and i or (n - 1) % #SEEDS + 1]
      local spec = make()
      spec.seed = seed
      check(string.format("%s, seed %d", tag, seed), spec)
    end
  end
  for _, p in ipairs(papers) do
    local paper = S.PAPERS[p]
    for _, titled in ipairs({ false, true }) do
      local title = titled and ", title" or ""
      for _, mm in ipairs(MARGINS) do
        each(string.format("%s, %d mm%s", paper[1], mm, title), function() return S.spec(paper, mm, titled, 1) end)
      end
      if paper[1] == "16:9" then
        each("16:9, theme" .. title, function() return S.theme(titled, 10) end)
      else
        each(paper[1] .. ", 25/10 mm" .. title, function() return S.spec(paper, THEME, titled, 1) end)
      end
    end
  end
  H.done(name)
end
