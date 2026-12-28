-- layout=surround in every margin: paper x margin x frame title, each cell
-- with a seed dealt in turn (FLORA_SURROUND_SEEDS=n: with each of the first
-- n), and the pages of a presentation theme. Returns a function of the
-- test's name and its papers' numbers (tests/surround_page.lua's PAPERS), as test_surround_*.lua
-- share them out. On every page
--
--   text   the paint keeps out of the text block, but for the little a leaf
--          or a petal may reach
--   stem   the main stems keep on the paper and out of the text block
--   title  no paint shows in the frame title's own box
--   scale  a plant is drawn no smaller than the narrowest margin that holds
--          a run of its own asks for: whole where that is 25 mm
--   clip   on a theme's slide the header clip lies where the theme has it
--   top    the border runs along the top, between the top inset and the
--          text block or beside the frame title
--
-- A text block that leaves no room at the paper's foot, or under the top
-- inset, has the border over that end of it, and the end is not checked.
-- And the stems do not jump where a plant stops being scaled, nor fold
-- (tests/surround_page.lua's M.eased and M.unfolded).
--
-- FLORA_MATRIX_VERBOSE=1 prints what each page measures.

local H = dofile("tests/helper.lua")
local S = dofile("tests/surround_page.lua")

local MM = 72 / 25.4
local MARGINS = { 8, 12, 16, 20, 25, 30, 35, 40 }
local THEME = { 25.1, 10, 1.4, 5.63 }
-- The most and the least a page may measure: `text` and `title` in squares
-- of 1 mm that hold paint, `side`, `foot` and `into` (the text) in pt of the
-- main stems, and `top` as the share of the top's stretches with paint.
local LIMIT = { text = 20, side = 3.5, foot = 4, into = 0, top = 0.9, title = 0 }
-- And on a page with a side under 10 mm, where a plant is drawn smaller than
-- 0.4: its stems lie nearer the paper, and no bloom reaches the text.
local NARROW, NARROW_TEXT, NARROW_SIDE, NARROW_FOOT = 10 * MM, 2, 2.9, 3.3
-- How far a run laid over the text block takes of it, pt.
local OVER = 40

local seeds_asked = tonumber(os.getenv("FLORA_SURROUND_SEEDS") or "")
local verbose = os.getenv("FLORA_MATRIX_VERBOSE")
local SEEDS = { 1, 2, 3 }

local function check(tag, spec, clip_y)
  local t, W, PH = spec.text, spec.width, spec.height
  local block = { x0 = t.x0, y0 = t.y0, x1 = t.x1, y1 = t.y1 }
  local under = PH - S.inset(spec)
  local over_foot, over_top = t.y0 < 6 * MM, under - t.y1 < 4 * MM
  local limit = {}
  for k, v in pairs(LIMIT) do limit[k] = v end
  if over_foot then block.y0 = OVER end
  if over_top and spec.frametitle then
    block.y1 = t.y1 - spec.frametitle_height
  elseif over_top then
    block.y1 = under - OVER
  end
  if over_foot or over_top then limit.into = math.huge end
  if math.min(t.x0, W - t.x1) < NARROW - 0.01 then limit.text, limit.side, limit.foot = NARROW_TEXT, NARROW_SIDE, NARROW_FOOT end
  local pt, stem = S.page(spec)
  local ink = S.ink(spec, pt, block)
  local title = spec.frametitle and S.ink(spec, pt, spec.lines[1]).text or 0
  if verbose then
    io.stderr:write(string.format("%-28s text %4d  side %5.1f  foot %5.1f  into %5.1f  top %.2f  title %d\n", tag, ink.text, stem.side, stem.foot, stem.text, ink.top or -1, title))
  end
  H.check(ink.text <= limit.text, string.format("%s: %d mm2 of the text block hold paint", tag, ink.text))
  H.check(stem.side >= limit.side, string.format("%s: a main stem comes %.1f pt from the paper's side", tag, stem.side))
  H.check(stem.foot >= limit.foot, string.format("%s: a main stem comes %.1f pt from the paper's foot or top", tag, stem.foot))
  H.check(stem.text <= limit.into, string.format("%s: a main stem reaches %.1f pt into the text block", tag, stem.text))
  H.check(ink.top or (spec.header_right or 0) + 8 >= t.x1, tag .. ": the top has no room, though the title leaves some")
  H.check((ink.top or 1) >= limit.top, string.format("%s: %.0f%% of the top has paint", tag, 100 * (ink.top or 1)))
  H.check(title <= limit.title, string.format("%s: %d mm2 of the frame title hold paint", tag, title))
  for i, room in ipairs({ over_foot and t.x0 or math.min(t.x0, t.y0), over_top and W - t.x1 or math.min(W - t.x1, under - t.y1) }) do
    local k = math.abs(pt.frames[i].map[1])
    H.check(k > math.min(1, room / (25 * MM)) - 0.02, string.format("%s: plant %d is drawn at %.2f in %.0f mm", tag, i, k, room / MM))
  end
  if clip_y then
    H.check(math.abs((pt.header_clip or 0) - clip_y) < 0.01, string.format("%s: the header clip lies at %.1f, not %.1f", tag, pt.header_clip or 0, clip_y))
  end
end

return function(name, papers)
  local n = 0
  local function each(tag, make, clipped)
    n = n + 1
    for i = 1, seeds_asked or 1 do
      local seed = SEEDS[seeds_asked and i or (n - 1) % #SEEDS + 1]
      local spec = make()
      spec.seed = seed
      check(string.format("%s, seed %d", tag, seed), spec, clipped and spec.header_y and spec.header_y - 12)
    end
  end
  for _, p in ipairs(papers) do
    local paper = S.PAPERS[p]
    for _, titled in ipairs({ false, true }) do
      local title = titled and ", title" or ""
      local function make(m, seed) return S.spec(paper, m, titled, seed) end
      S.eased(H, paper[1] .. title, make)
      S.unfolded(H, paper[1] .. title, make)
      for _, mm in ipairs(MARGINS) do
        each(string.format("%s, %d mm%s", paper[1], mm, title), function() return S.spec(paper, mm, titled, 1) end)
      end
      if paper[1] == "16:9" then
        each("16:9, theme" .. title, function() return S.theme(titled, 10) end, true)
      else
        each(paper[1] .. ", 25/10 mm" .. title, function() return S.spec(paper, THEME, titled, 1) end)
      end
    end
  end
  H.done(name)
end
