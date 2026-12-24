-- Geometric patterns (patterns.lua, pattern.lua): the settings, the pick
-- by name and group, where the field may paint, what density and the
-- edge modes do, and growth.
local H = dofile("tests/helper.lua")
local Settings = require("flora.settings")
local Patterns = require("flora.patterns")
local Compose = require("flora.compose")
local Paint = require("flora.paint")
local P = require("flora.progression")
local Rng = require("flora.rng")
local Pattern = require("flora.pattern")
local K = require("flora.pat_kit")

-- How much a frame paints: its painting operators (strokes and fills). A
-- frame's bytes are not a measure of it: a cell still being swept carries
-- a clip wedge it drops when it is done, so a later frame can be shorter.
local function painted(body)
  local n = 0
  for _ in body:gmatch("%s[SfBb]%*?%f[%s]") do n = n + 1 end
  return n
end

-- The construction lines' width on spec's page for pattern `name`, as
-- written into the PDF (" 0.30 w "): band_ink's, at the page's field factor.
local function cline_op(spec, name)
  local p = Patterns.by_name[name]
  local ff = Pattern.field_factor(spec, p)
  return string.format(" %.2f w ", Pattern.band_ink({}, p, spec, (spec.pattern_scale or 1) * ff, ff).cline)
end

-- Settings.
local s = Settings.parse("pattern=asanoha, edge=fade, outer=margin, scale=1.5")
H.check(s.pattern.asanoha == 1 and s.edge == "fade" and s.outer == "margin" and s.scale == 1.5, "pattern keys parse")
s = Settings.parse("pattern={japanese=2, stars_8_4=0}")
H.check(s.pattern.japanese == 2 and s.pattern.stars_8_4 == 0, "pattern weights and groups parse")
s = Settings.parse("hero=rose, edge=guilloche")
H.check(s.hero == "rose" and s.edge == "guilloche" and Settings.to_spec(s, {}).pattern_hero == "rose", "hero and guilloche parse")
for _, bad in ipairs({ "pattern=paisley", "pattern={asanoha=11}", "edge=soft", "outer=wrap", "scale=9", "hero=sun" }) do
  H.check(not pcall(Settings.parse, bad), bad .. " was accepted")
end

-- A later pattern setting replaces the earlier one; none returns to flora.
do
  local a = Settings.parse("pattern=asanoha")
  local b = Settings.merge(a, Settings.parse("pattern=stars_8_4"))
  H.check(b.pattern.stars_8_4 == 1 and b.pattern.asanoha == nil, "pattern settings merged instead of replacing")
  local c = Settings.merge(a, Settings.parse("pattern=none"))
  H.check(next(c.pattern) == nil, "pattern=none kept a pattern")
  local m = Settings.merge(Settings.parse("mix={gyps=2}"), Settings.parse("mix={cyme=0}"))
  H.check(m.mix.gyps == 2 and m.mix.cyme == 0, "mix stopped merging")
end

-- Every pattern describes itself and covers a box with cells.
for _, p in ipairs(Patterns.list) do
  H.check(p.name:match("^[%l%d_]+$") and #p.title > 10 and #p.tags > 0, p.name .. ": name, title or tags")
  local cells = p.cells({ x0 = 0, y0 = 0, x1 = 120, y1 = 120, size = p.scale, rng = Rng.new(1) })
  H.check(#cells > 10, p.name .. ": too few cells")
  for _, c in ipairs(cells) do
    H.check(c.x and c.y and #c.verts >= 3 and c.paint and c.construct, p.name .. ": incomplete cell")
  end
end

-- The catalog lists every pattern with its groups.
local listed = {}
for _, e in ipairs(require("flora.catalog").build().patterns) do listed[e.name] = #e.tags > 0 end
for _, p in ipairs(Patterns.list) do H.check(listed[p.name], p.name .. ": missing from the catalog") end

-- Patterns built on a tiling meet edge to edge: inside the box, every
-- tile edge's midpoint is the midpoint of exactly one other tile's edge,
-- so stars drawn from those midpoints join up.
for _, p in ipairs(Patterns.list) do
  local cells = p.cells({ x0 = 0, y0 = 0, x1 = 200, y1 = 200, size = p.scale, rng = Rng.new(1) })
  if cells[1].tile then
    -- Edge midpoints counted by nearness (K.nearset): the same midpoint
    -- computed from the two tiles' own vertices differs by rounding
    -- noise, which a printed decimal key splits at its boundaries.
    local seen, inside = K.nearset(1e-4), {}
    for _, c in ipairs(cells) do
      local T = c.tile
      for i = 1, #T do
        local a, b = T[i], T[i % #T + 1]
        local mx, my = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2
        local e = seen:find(mx, my)
        if e then e.n = e.n + 1 else e = { n = 1 }; seen:add(mx, my, e) end
        if mx > 40 and mx < 160 and my > 40 and my < 160 then inside[#inside + 1] = e end
      end
    end
    local odd = 0
    for _, e in ipairs(inside) do if e.n ~= 2 then odd = odd + 1 end end
    H.check(#inside > 20 and odd == 0, p.name .. ": " .. odd .. " tile edges inside the box are not shared by two tiles")
  end
end

-- Penrose rhombs have the cell size for their edge, at every size.
do
  local pen = Patterns.by_name.penrose_rhombs
  for _, size in ipairs({ 16, 20, 22, 24 }) do
    local cells = pen.cells({ x0 = 0, y0 = 0, x1 = 360, y1 = 270, size = size, rng = Rng.new(2) })
    local a, b = cells[1].tile[1], cells[1].tile[2]
    local edge = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
    H.check(math.abs(edge - size) < 1e-6, string.format("penrose edge %.2f for size %d", edge, size))
  end
end

-- Weights: a name overrides its groups; a group weighs its members.
local stars, asa = Patterns.by_name.stars_8_4, Patterns.by_name.asanoha
H.check(Patterns.weight({ japanese = 2 }, asa) == 2 and Patterns.weight({ japanese = 2 }, stars) == 0, "group weight")
H.check(Patterns.weight({ japanese = 2, asanoha = 0 }, asa) == 0, "a name overrides its group")
H.check(Patterns.pick(Rng.new(3), { girih = 1 }) == stars, "group pick")
H.check(Patterns.pick(Rng.new(3), { asanoha = 0 }) == nil, "all-zero weights pick nothing")

-- A page.
local function page(opts)
  local sp = { width = 360, height = 270, text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, seed = 7,
    layout = "left", pattern = { stars_8_4 = 1 } }
  for k, v in pairs(opts or {}) do sp[k] = v end
  local seen = {}
  sp.probe = function(x, y, r) seen[#seen + 1] = { x, y, r or 0 } end
  Paint.reset_resources()
  local pt = Compose.page(sp)
  return pt, seen, sp
end

local pt, seen, sp = page()
H.check(pt.pattern and pt.pattern.name == "stars_8_4" and pt.pattern.cells > 20, "pattern page painted no cells")
local clear = true
for _, q in ipairs(seen) do
  if q[1] + q[3] > sp.text.x0 and q[2] + q[3] > sp.text.y0 and q[2] - q[3] < sp.text.y1 and q[1] - q[3] < sp.text.x1 then
    clear = false
  end
end
H.check(clear, "the pattern painted on the text")
H.check(pt:body() == select(1, page()):body(), "the same seed paints a different page")
H.check(pt:body() ~= select(1, page({ seed = 8 })):body(), "another seed paints the same page")

-- A pattern weighed to nothing leaves the page to flora.
local flora = page({ pattern = { stars_8_4 = 0 }, mix = { gyps = 0, cyme = 0, umbel = 0 } })
H.check(not flora.pattern and #flora.out > 0, "zero weights did not fall back to flora")

-- Density fills monotonically; 0 paints nothing.
local last = -1
for _, d in ipairs({ 0, 0.5, 1, 2, 5 }) do
  local n = page({ mix = { density = d } }).pattern.cells
  H.check(n >= last, "density " .. d .. " paints fewer cells than less density")
  if d == 0 then H.check(n == 0, "density 0 paints cells") end
  last = n
end

-- Edge modes: whole cells keep a hard edge (no fewer cells than
-- dissolve), fade pales cells instead of dropping them, border adds a frame.
local dissolve = page().pattern.cells
local cell = page({ pattern_edge = "cell" }).pattern.cells
local fade = page({ pattern_edge = "fade" })
H.check(cell >= dissolve * 0.6, "cell mode keeps too few cells")
H.check(fade.pattern.cells >= dissolve, "fade drops cells")
H.check(not fade:body():find(" gs ", 1, true), "fade painted translucent instead of mixing with paper")
local framed = false
for _, q in ipairs(select(2, page({ pattern_edge = "border" }))) do
  if math.abs(q[1] - (sp.text.x0 - 6)) < 0.01 and math.abs(q[2] - (sp.text.y0 - 6)) < 0.01 then framed = true end
end
H.check(framed, "border painted no frame round the text")

-- Outer edge: margin keeps every point on the page; bleed runs off it.
local function off_page(points)
  for _, q in ipairs(points) do
    if q[1] < 0 or q[2] < 0 or q[1] > 360 or q[2] > 270 then return true end
  end
  return false
end
H.check(off_page(select(2, page())), "bleed stays on the page")
H.check(not off_page(select(2, page({ pattern_outer = "margin" }))), "margin runs off the page")

-- No cell's paint comes near the text, measured along its whole outline,
-- for every pattern, scale, layout, edge and outer mode. Outlines are
-- sampled every half point, so an edge across a line of text is caught
-- even when all its corners clear it.
local function samples(c)
  local out = {}
  if c.circle then
    for k = 0, 127 do
      local a = 2 * math.pi * k / 128
      out[#out + 1] = { c.circle[1] + c.circle[3] * math.cos(a), c.circle[2] + c.circle[3] * math.sin(a) }
    end
    return out
  end
  local P = c.verts
  for i = 1, #P do
    local a, b = P[i], P[i % #P + 1]
    local n = math.max(1, math.ceil(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2) / 0.5))
    for k = 0, n - 1 do out[#out + 1] = { a[1] + (b[1] - a[1]) * k / n, a[2] + (b[2] - a[2]) * k / n } end
  end
  return out
end
local function covers(c, x, y)
  if c.circle then return (x - c.circle[1]) ^ 2 + (y - c.circle[2]) ^ 2 <= c.circle[3] ^ 2 end
  local inside, P, j = false, c.verts, #c.verts
  for i = 1, #P do
    local a, b = P[i], P[j]
    if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then inside = not inside end
    j = i
  end
  return inside
end
local function rdist(x, y, r)
  local dx, dy = math.max(r[1] - x, 0, x - r[3]), math.max(r[2] - y, 0, y - r[4])
  return math.sqrt(dx * dx + dy * dy)
end
local lines = {}
for k = 0, 9 do lines[#lines + 1] = { x0 = 120, x1 = 330 - (k % 3) * 40, y0 = 210 - k * 17, y1 = 220 - k * 17 } end
local bad = 0
for _, p in ipairs(Patterns.list) do
  for _, scale in ipairs({ 1, 2.5, 4 }) do
    for _, layout in ipairs({ "right", "surround" }) do
      for _, edge in ipairs({ "cell", "dissolve", "fade", "border", "guilloche" }) do
        for _, outer in ipairs({ "bleed", "margin" }) do
          local pt = page({ pattern = { [p.name] = 1 }, pattern_scale = scale, layout = layout, pattern_edge = edge,
            pattern_outer = outer, mix = { density = 2 }, lines = layout == "surround" and lines or nil,
            text = layout == "right" and { x0 = 30, y0 = 40, x1 = 240, y1 = 230 } or { x0 = 120, y0 = 40, x1 = 330, y1 = 230 } })
          local info = pt.pattern
          local where = string.format("%s scale %s %s %s %s", p.name, scale, layout, edge, outer)
          for _, k in ipairs(info.kept) do
            local c = k.cell
            local reach = info.reach + (c.pad or 0)
            for _, q in ipairs(samples(c)) do
              for _, r in ipairs(info.avoid) do
                if rdist(q[1], q[2], r) - reach < info.gap - 1e-6 then bad = bad + 1; if bad < 4 then
                  io.stderr:write("near text: " .. where .. "\n") end end
              end
              if outer == "margin" and (q[1] - reach < 4 - 1e-6 or q[2] - reach < 4 - 1e-6
                  or q[1] + reach > 360 - 4 + 1e-6 or q[2] + reach > 270 - 4 + 1e-6) then
                bad = bad + 1; if bad < 4 then io.stderr:write("past the margin: " .. where .. "\n") end
              end
            end
            for _, r in ipairs(info.avoid) do
              for _, q in ipairs({ { r[1], r[2] }, { r[3], r[2] }, { r[3], r[4] }, { r[1], r[4] } }) do
                if covers(c, q[1], q[2]) then bad = bad + 1 end
              end
            end
          end
        end
      end
    end
  end
end
H.check(bad == 0, bad .. " cell outline samples too near the text or past the margin")

-- The reported case: a large asanoha triangle whose corners clear a line
-- of text while two of its edges cross it.
do
  local c = { verts = { { 156, 90 }, { 260, 90 }, { 208, 180 } } }
  H.check(require("flora.pattern").clearance(c, { 120, 130, 330, 140 }) == 0, "an edge across the text has clearance")
end

-- A border on a whole-page layout keeps the field off the whole framed
-- text block, even where a short page leaves it without lines.
do
  local short = { { x0 = 120, x1 = 330, y0 = 210, y1 = 220 }, { x0 = 120, x1 = 300, y0 = 193, y1 = 203 } }
  local pt = page({ layout = "surround", lines = short, pattern_edge = "border", mix = { density = 3 } })
  local Pat = require("flora.pattern")
  local frame = { 120 - 6, 40 - 6, 330 + 6, 230 + 6 }
  local inside = 0
  for _, k in ipairs(pt.pattern.kept) do if Pat.clearance(k.cell, frame) == 0 then inside = inside + 1 end end
  H.check(inside == 0, inside .. " cells inside or across the border frame")
end

-- Margin cells stay whole below the header clip (header=body) and a top
-- inset. Paint inside a clip is not probed, so the kept cells are measured.
do
  local function highest(pt)
    local y = -math.huge
    for _, k in ipairs(pt.pattern.kept) do
      local c, reach = k.cell, pt.pattern.reach + (k.cell.pad or 0)
      if c.circle then y = math.max(y, c.circle[2] + c.circle[3] + reach)
      else for _, q in ipairs(c.verts) do y = math.max(y, q[2] + reach) end end
    end
    return y
  end
  local pt = page({ pattern_outer = "margin", header = "body", body_top = 200 })
  H.check(#pt.pattern.kept > 0 and highest(pt) <= 200 + 1e-6, "margin-mode cells reach above the header clip")
  pt = page({ pattern_outer = "margin", tune = { gesture = { top_inset = 40 } } })
  H.check(#pt.pattern.kept > 0 and highest(pt) <= 270 - 40 + 1e-6, "margin-mode cells reach into the top inset")
end

-- Layout: a right margin pattern stays right of the text.
local _, right = page({ layout = "right", text = { x0 = 30, y0 = 40, x1 = 240, y1 = 230 } })
local ok = true
for _, q in ipairs(right) do if q[1] + q[3] < 240 and q[2] > 40 and q[2] < 230 then ok = false end end
H.check(ok, "a right-layout pattern painted left of the text")

-- Scale makes larger cells, so fewer of them.
H.check(page({ pattern_scale = 2 }).pattern.offered < page().pattern.offered, "scale 2 did not enlarge cells")

-- The palette paints the pattern: an ink for the leaves recolours the bands.
local plain = page():body()
local inked = page({ palette = { leaves = "kon-peki", blooms = "yu-yake" } }):body()
H.check(plain ~= inked, "the palette did not change the pattern's colours")

-- A "watch it grow" frame (spec.grow, as tools/grow-frame.sh renders)
-- paints more the later it is, nothing at 0, and the whole page at 1.
do
  local sizes = {}
  for _, g in ipairs({ 0, 0.3, 0.6, 0.9, 1 }) do sizes[#sizes + 1] = painted(page({ grow = g }):body()) end
  H.check(sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] < sizes[4], "spec.grow frames do not grow")
  H.check(page({ grow = 1 }):body() == page():body(), "spec.grow = 1 differs from the page")
  H.check(#page({ grow = 0 }).out <= 4, "spec.grow = 0 painted cells")
end

-- Growth: two parts per cell, the last frame the page painted at once.
for _, entry in ipairs(Patterns.list) do
  local name = entry.name
  local function spec()
    return { width = 360, height = 270, text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, seed = 7,
      layout = "left", pattern = { [name] = 1 } }
  end
  Paint.reset_resources()
  local ordinary = Compose.page(spec())
  Paint.reset_resources()
  local plan = P.plan(spec(), { resolution = 1 })
  H.check(plan.final:body() == ordinary:body(), name .. ": the grown page differs from the page")
  local lines, cells = 0, 0
  for _, part in ipairs(plan.parts) do
    if part.kind == "pattern_line" then lines = lines + 1 elseif part.kind == "pattern" then cells = cells + 1 end
  end
  H.check(cells == ordinary.pattern.cells and lines == cells, name .. ": parts per cell")
  local stages = P.stages(plan, 4)
  H.check(#stages == 4 and stages[4] == 1, name .. ": stages")
  local early = P.render(plan, 0.25)
  H.check(early and #early:body() < #plan.final:body(), name .. ": an early frame paints everything")
end

-- Celtic knotwork: every crossing has exactly one over strand, and a
-- strand alternates over and under along its whole length, for the weave
-- and for panels of mirrors; every strand closes; a cell's curves stay
-- inside its square and pad.
do
  local engine = Patterns.by_name.celtic_knot.engine
  local function check(label, inner, nx, ny)
    local loops = engine.trace(nx, ny, inner)
    local at = {}
    local crossings = 0
    for _, pts in ipairs(loops) do
      local last, first, n = nil, nil, 0
      for _, p in ipairs(pts) do
        local k = p.X .. "," .. p.Y
        at[k] = at[k] or { passes = 0, over = 0, cross = p.cross }
        at[k].passes = at[k].passes + 1
        if p.over then at[k].over = at[k].over + 1 end
        if p.cross then
          n = n + 1
          if last ~= nil then H.check(p.over ~= last, label .. ": two over or two under in a row at " .. k) end
          last, first = p.over, first == nil and p.over or first
        end
      end
      if n > 0 then H.check(n % 2 == 0 and last ~= first, label .. ": a strand does not close over/under") end
    end
    for k, v in pairs(at) do
      if v.cross then
        crossings = crossings + 1
        H.check(v.passes == 2 and v.over == 1, label .. ": crossing " .. k .. " has " .. v.over .. " over of " .. v.passes)
      end
    end
    H.check(crossings > 20, label .. ": too few crossings (" .. crossings .. ")")
  end
  check("weave", nil, 12, 9)
  for seed = 1, 6 do
    local rng, memo = Rng.new(seed), {}
    check("panels " .. seed, function(X, Y)
      local k = X * 1000 + Y
      if memo[k] == nil then memo[k] = rng:next() < 0.25 end
      return memo[k]
    end, 8, 8)
  end
  -- A cell's curves, as the field builds them, stay inside its square.
  for _, name in ipairs({ "celtic_knot" }) do
    local p = Patterns.by_name[name]
    for _, size in ipairs({ p.scale, p.scale * 2.5 }) do
      local cells = p.cells({ x0 = 0, y0 = 0, x1 = 200, y1 = 160, size = size, rng = Rng.new(2) })
      local reach = size * 0.1
      local bad = 0
      for _, c in ipairs(cells) do
        local lo, hi = c.x - size / 4 - reach, c.x + size / 4 + reach
        local lo2, hi2 = c.y - size / 4 - reach, c.y + size / 4 + reach
        for _, piece in ipairs(c.lines) do
          for _, cmd in ipairs(piece) do
            for i = 2, #cmd, 2 do
              if cmd[i] < lo or cmd[i] > hi or cmd[i + 1] < lo2 or cmd[i + 1] > hi2 then bad = bad + 1 end
            end
          end
        end
      end
      H.check(bad == 0, name .. ": " .. bad .. " curve points outside their cell's square and pad at size " .. size)
    end
  end
end

-- Emblem patterns are opt-in: only their own name or the group symbol
-- picks them, never an ordinary group.
do
  local emblems = { hexagram_lattice = true, khatam = true, greek_crosses = true }
  local function picks(weights)
    local got = {}
    for seed = 1, 60 do
      local p = Patterns.pick(Rng.new(seed), weights)
      got[p and p.name or "none"] = true
    end
    return got
  end
  for name in pairs(emblems) do H.check(Patterns.by_name[name] and Patterns.by_name[name].opt_in, name .. ": not opt-in") end
  for _, group in ipairs({ "square", "star", "triangular", "lattice", "tiling", "cross" }) do
    for name in pairs(picks({ [group] = 1 })) do
      H.check(not emblems[name], "pattern={" .. group .. "=1} picked the emblem " .. name)
    end
  end
  local only = picks({ symbol = 1 })
  local n = 0
  for name in pairs(only) do n = n + 1; H.check(emblems[name], "pattern={symbol=1} picked " .. name) end
  H.check(n == 3, "pattern={symbol=1} did not reach all three emblems (" .. n .. ")")
  H.check(picks({ khatam = 1 }).khatam and next(picks({ khatam = 1 }), "khatam") == nil, "pattern=khatam did not pick only khatam")
  H.check(Patterns.weight({ symbol = 2, khatam = 0 }, Patterns.by_name.khatam) == 0, "a name overrides symbol")
  H.check(Patterns.weight({ square = 3, star = 3 }, Patterns.by_name.khatam) == 0, "an ordinary group weighed an emblem")
  H.check(Patterns.weight({ symbol = 2 }, Patterns.by_name.asanoha) == 0, "symbol weighed an ordinary pattern")
  for _, e in ipairs(require("flora.catalog").build().patterns) do
    H.check(e.opt_in == (emblems[e.name] or false), e.name .. ": catalog opt_in")
  end
end

-- Compass growth: a circle pattern's construction lines are drawn as a
-- compass turns about each circle's centre, then its bands in a second turn.
-- `wedges` finds the wedge clips in a frame's body: the compass point,
-- how far it has turned (a fraction of a turn) and the line that follows.
local function wedges(body)
  local out, lines = {}, {}
  for l in (body .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
  for i, l in ipairs(lines) do
    local path = l:match("^q (.-) h W n$")
    if path and path:find(" l ", 1, true) and path:find(" c", 1, true) then
      local nums = {}
      for v in path:gmatch("%-?[%d%.]+") do nums[#nums + 1] = tonumber(v) end
      local cx, cy = nums[1], nums[2]
      local turn, prev = 0, math.atan(nums[4] - cy, nums[3] - cx)
      for j = 5, #nums, 6 do
        local a = math.atan(nums[j + 5] - cy, nums[j + 4] - cx)
        local d = (a - prev + math.pi) % (2 * math.pi) - math.pi
        turn, prev = turn + math.abs(d), a
      end
      out[#out + 1] = { x = cx, y = cy, f = turn / (2 * math.pi), next = lines[i + 1] }
    end
  end
  return out
end

-- The wedge opens through the fraction of a turn it is given, either way.
do
  local s = {}
  for _, c in ipairs(P.wedge(10, 20, 5, 0.3, 0.6, -1)) do
    for k = 2, #c do s[#s + 1] = string.format("%.4f", c[k]) end
    if c[1] ~= "z" then s[#s + 1] = c[1] end
  end
  local w = wedges("q " .. table.concat(s, " ") .. " h W n")
  H.check(#w == 1 and math.abs(w[1].f - 0.6) < 1e-3 and w[1].x == 10 and w[1].y == 20, "wedge opens the wrong angle")
end

for _, name in ipairs({ "overlapping_circles", "shippo", "seigaiha" }) do
  local function spec(extra)
    local s = { width = 360, height = 270, text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, seed = 7,
      layout = "left", pattern = { [name] = 1 } }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
  end
  for _, c in ipairs(Patterns.by_name[name].cells({ x0 = 0, y0 = 0, x1 = 60, y1 = 60, size = 16, rng = Rng.new(1) })) do
    H.check(c.sweep and c.sweep[1] == c.circle[1] and c.sweep[2] == c.circle[2], name .. ": a circle without its compass point")
  end

  -- Progression: every cell's lines and bands are swept, the bands
  -- after the lines.
  Paint.reset_resources()
  local plan = P.plan(spec(), { resolution = 1 })
  local swept_parts, forms, swept = {}, {}, { pattern_line = 0, pattern = 0 }
  for i, part in ipairs(plan.parts) do
    if swept[part.kind] then
      swept[part.kind] = swept[part.kind] + (part.sweep and 1 or 0)
      if part.form then swept_parts[#swept_parts + 1] = part; forms[part.form] = part end
    end
    if part.kind == "pattern_line" then
      local cell = plan.parts[i + 1]
      H.check(cell.kind == "pattern" and cell.birth >= part.birth + part.duration - 1e-12,
        name .. ": a cell is painted before its compass turn is done")
    end
  end
  local cells = plan.final.pattern.cells
  H.check(cells > 20 and swept.pattern_line == cells and swept.pattern == cells, name .. ": lines or bands not swept")
  -- Every swept part is done by 0.97, as every cell was before it swept.
  local late = 0
  for _, part in ipairs(plan.parts) do
    if part.sweep and part.birth + part.duration > 0.97 + 1e-9 then late = late + 1 end
  end
  H.check(late == 0, name .. ": " .. late .. " swept parts end after 0.97")

  -- How far each swept part is drawn in a frame: 0 before, the wedge's
  -- turn while it opens, 1 after.
  local function drawn(body)
    local out = {}
    for _, part in ipairs(swept_parts) do
      out[part] = body:find("/" .. part.form .. " Do", 1, true) and 1 or 0
    end
    for _, w in ipairs(wedges(body)) do
      local form = w.next and w.next:match("^/(%S+) Do$")
      if forms[form] then out[forms[form]] = w.f end
    end
    return out
  end
  local before, partial = {}, {}
  for _, t in ipairs({ 0.05, 0.15, 0.25, 0.35, 0.5, 0.65, 0.75, 0.9, 0.97 }) do
    local now = drawn(P.render(plan, t):body())
    for part, f in pairs(now) do
      H.check(f + 1e-3 >= (before[part] or 0), string.format("%s: a compass turned back at t = %.2f", name, t))
      if t == 0.5 and f > 0.02 and f < 0.98 then partial[part.kind] = true end
    end
    before = now
  end
  H.check(partial.pattern_line, name .. ": a half-grown frame holds no partial construction arc")
  H.check(partial.pattern, name .. ": a half-grown frame holds no partial band")

  -- spec.grow frames: partial arcs while growing, turning only forward,
  -- and the page grows. A cell's compass first turns once for its lines
  -- (the thin construction stroke follows the wedge), then once for its
  -- bands: its progress is the line's turn, or 1 and the band's.
  local last, sizes, seen = {}, {}, {}
  local cline = cline_op(spec(), name)
  for _, g in ipairs({ 0.2, 0.4, 0.5, 0.6, 0.8 }) do
    Paint.reset_resources()
    local body = Compose.page(spec({ grow = g })):body()
    sizes[#sizes + 1] = painted(body)
    local now = {}
    for _, w in ipairs(wedges(body)) do
      local key = string.format("%.2f,%.2f", w.x, w.y)
      local band = not w.next:find(cline, 1, true)
      local p = (band and 1 or 0) + w.f
      H.check(not now[key] or now[key] < 1 and p > 1, name .. ": a spec.grow cell swept twice at once")
      now[key] = p
      H.check(w.f > 0 and w.f < 1, name .. ": a spec.grow wedge outside the turn")
      H.check(not last[key] or p + 1e-3 >= last[key], name .. ": a spec.grow compass turned back")
      seen[band and "band" or "line"] = true
    end
    last = now
  end
  H.check(seen.line and seen.band, name .. ": spec.grow drew no partial line or band")
  for i = 2, #sizes do H.check(sizes[i] > sizes[i - 1], name .. ": spec.grow frames do not grow") end
  -- From 0.97 on, a spec.grow frame is the finished page: no compass is
  -- still turning, so the last frames of a sequence do not jump.
  Paint.reset_resources()
  local finished = Compose.page(spec()):body()
  for _, g in ipairs({ 0.97, 0.999 }) do
    Paint.reset_resources()
    local body = Compose.page(spec({ grow = g })):body()
    H.check(#wedges(body) == 0 and body == finished, string.format("%s: the spec.grow frame at %s is not the page", name, g))
  end
end

-- The hero (pattern_hero.lua). Every point a motif paints, Bezier control
-- points and stroke widths included, lies inside its disc; a curve stays
-- inside its control points, so this bounds the paint itself.
local Pat, Hero = require("flora.pattern"), require("flora.pattern_hero")
local function reach_of(cmds, width, f)
  for _, c in ipairs(cmds) do
    if type(c[1]) == "table" then reach_of(c, width, f)
    elseif c[1] == "o" then f(c[2], c[3], c[4] + width / 2)
    elseif c[1] ~= "z" then for i = 2, #c, 2 do f(c[i], c[i + 1], width / 2) end
    end
  end
end
local function hero_extent(d)
  local far = 0
  local probe = Paint.new({ backend = "pdf" })
  local function at(x, y, r) far = math.max(far, math.sqrt((x - d[1]) ^ 2 + (y - d[2]) ^ 2) + r) end
  probe.fill = function(_, cmds) reach_of(cmds, 0, at) end
  probe.stroke = function(_, cmds, _, w) reach_of(cmds, w, at) end
  local ink = { band = { 0, 0, 0 }, core = { 1, 1, 1 }, accent = { 1, 1, 0 }, line = { .5, .5, .5 }, fill = { { 1, 0, 0 }, { 0, 0, 1 } }, width = 1.5 }
  local rings = Hero.rings(d, ink)
  local last = 0
  for _, ring in ipairs(rings) do
    far = 0; ring.construct(probe); ring.paint(probe)
    H.check(far <= ring.r + 1e-6, d.name .. ": a ring paints beyond its radius")
    H.check(ring.r >= last - 1e-6, d.name .. ": rings do not run outward")
    last = ring.r
  end
  return last, #rings
end
for _, name in ipairs({ "rosette", "phyllotaxis", "rose", "guilloche", "turned_circles", "circle_disc" }) do
  for _, R in ipairs({ 24, 60, 135 }) do
    local outer = hero_extent({ 100, 100, R, name = name })
    H.check(outer <= R + 1e-6, name .. " paints beyond its disc")
  end
end

-- No cell enters the hero's disc, and the disc keeps the gap from the
-- text, for every hero on every pattern (opt-in ones by name), layout and
-- edge; a hero sits on the top corner of the field's side.
do
  local bad, placed = 0, 0
  for _, entry in ipairs(Patterns.list) do
    local pname = entry.name
    for _, name in ipairs({ "rosette", "phyllotaxis", "rose", "guilloche" }) do
      for _, layout in ipairs({ "left", "right", "surround", "split" }) do
        for _, edge in ipairs({ "dissolve", "cell", "guilloche" }) do
          local right = layout == "right" or layout == "split"
          local pt = page({ pattern = { [pname] = 1 }, pattern_hero = name, layout = layout, pattern_edge = edge,
            page = 1, mix = { density = 3 }, lines = layout == "surround" and lines or nil,
            text = right and { x0 = 30, y0 = 40, x1 = 240, y1 = 230 } or { x0 = 120, y0 = 40, x1 = 330, y1 = 230 } })
          local info, d = pt.pattern, pt.pattern.hero
          local where = string.format("%s %s %s %s", pname, name, layout, edge)
          if not d then bad = bad + 1; io.stderr:write("no hero: " .. where .. "\n") else
            placed = placed + 1
            H.check(d[2] == 270 and d[1] == ((layout == "left") and 0 or 360), where .. ": hero off its corner")
            for _, r in ipairs(info.avoid) do
              if rdist(d[1], d[2], r) - d[3] < info.gap - 1e-6 then bad = bad + 1; io.stderr:write("hero near text: " .. where .. "\n") end
            end
            for _, k in ipairs(info.kept) do
              local c = k.cell
              local reach = info.reach + (c.pad or 0)
              if covers(c, d[1], d[2]) then bad = bad + 1 end
              for _, q in ipairs(samples(c)) do
                if math.sqrt((q[1] - d[1]) ^ 2 + (q[2] - d[2]) ^ 2) - d[3] - reach < 6 - 1e-6 then
                  bad = bad + 1; if bad < 4 then io.stderr:write("in the hero: " .. where .. "\n") end
                end
              end
            end
          end
        end
      end
    end
  end
  H.check(bad == 0 and placed == 48 * #Patterns.list, bad .. " hero placements or cells too near the hero or text")
end

-- Under outer=margin the hero lies wholly on the page, inside the margin,
-- in the top corner of the field's side, still clear of the text, and no
-- cell enters it. Its paint lies within its disc (above), so the disc is
-- its reach.
do
  local bad, placed = 0, 0
  for _, pname in ipairs({ "stars_8_4", "rosette_lattice", "overlapping_circles", "celtic_knot" }) do
    for _, name in ipairs({ "rosette", "phyllotaxis", "rose", "guilloche" }) do
      for _, layout in ipairs({ "left", "right", "surround", "split" }) do
        for _, edge in ipairs({ "dissolve", "guilloche" }) do
          local right = layout == "right" or layout == "split"
          local pt = page({ pattern = { [pname] = 1 }, pattern_hero = name, layout = layout, pattern_edge = edge,
            pattern_outer = "margin", page = 1, mix = { density = 3 }, lines = layout == "surround" and lines or nil,
            text = right and { x0 = 30, y0 = 40, x1 = 240, y1 = 230 } or { x0 = 120, y0 = 40, x1 = 330, y1 = 230 } })
          local info, d = pt.pattern, pt.pattern.hero
          local where = string.format("margin %s %s %s %s", pname, name, layout, edge)
          -- The surround page's top corner, above its lines, is too
          -- shallow for a whole disc: it gets none.
          if not d then if layout ~= "surround" then bad = bad + 1; io.stderr:write("no hero: " .. where .. "\n") end else
            placed = placed + 1
            local x, y, R = d[1], d[2], d[3]
            if x - R < 4 - 1e-6 or x + R > 360 - 4 + 1e-6 or y - R < 4 - 1e-6 or y + R > 270 - 4 + 1e-6 then
              bad = bad + 1; io.stderr:write("hero past the margin: " .. where .. "\n")
            end
            local side_x = layout == "left" and x - R or 360 - (x + R)
            H.check(math.abs(side_x - 4) < 1e-6 and math.abs(270 - (y + R) - 4) < 1e-6, where .. ": hero off its corner")
            for _, r in ipairs(info.avoid) do
              if rdist(x, y, r) - R < info.gap - 1e-6 then bad = bad + 1; io.stderr:write("hero near text: " .. where .. "\n") end
            end
            for _, k in ipairs(info.kept) do
              local c = k.cell
              local reach = info.reach + (c.pad or 0)
              if covers(c, x, y) then bad = bad + 1 end
              for _, q in ipairs(samples(c)) do
                if math.sqrt((q[1] - x) ^ 2 + (q[2] - y) ^ 2) - R - reach < 6 - 1e-6 then bad = bad + 1 end
              end
            end
          end
        end
      end
    end
  end
  H.check(bad == 0 and placed >= 96, bad .. " margin heroes past the margin, near the text or under cells")
  -- Under bleed the same page keeps its hero on the corner.
  H.check(page({ pattern_hero = "rose" }).pattern.hero[1] == 0, "a bleed hero left its corner")
end

-- A corner with no room for a hero gets none, and the page is as without.
do
  local cramped = { pattern_hero = "rose", text = { x0 = 20, y0 = 40, x1 = 330, y1 = 260 } }
  H.check(page(cramped).pattern.hero == nil, "a hero squeezed into a cramped corner")
  cramped.pattern_hero = nil
  local a = page(cramped):body()
  cramped.pattern_hero = "rose"
  H.check(page(cramped):body() == a, "a page without room for its hero differs from one without")
end

-- A page without a hero, or hero=none, is the page as it was; a hero
-- changes it and still keeps its paint off the text.
do
  local plain = page():body()
  H.check(page({ pattern_hero = "none" }):body() == plain, "hero=none changed the page")
  local pt, seen = page({ pattern_hero = "rosette" })
  H.check(pt:body() ~= plain and pt.pattern.hero, "a hero left the page unchanged")
  local ok = true
  for _, q in ipairs(seen) do
    if q[1] + q[3] > sp.text.x0 and q[2] + q[3] > sp.text.y0 and q[2] - q[3] < sp.text.y1 and q[1] - q[3] < sp.text.x1 then ok = false end
  end
  H.check(ok, "a hero page painted on the text")
end

-- A hero grows: its rings as parts from the centre out, the last frame the
-- page, its rings born early and done by 0.6, beside cells swept by a
-- compass too; spec.grow
-- frames grow monotonically and end at the page.
for _, name in ipairs({ "rosette", "phyllotaxis", "rose", "guilloche" }) do
  for _, case in ipairs({ { "stars_8_4", "dissolve" }, { "overlapping_circles", "guilloche" }, { "celtic_knot", "dissolve" } }) do
    local pname, edge = case[1], case[2]
    local function spec()
      return { width = 360, height = 270, text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, seed = 7,
        layout = "left", pattern = { [pname] = 1 }, pattern_hero = name, pattern_edge = edge }
    end
    Paint.reset_resources()
    local ordinary = Compose.page(spec())
    Paint.reset_resources()
    local plan = P.plan(spec(), { resolution = 1 })
    H.check(plan.final:body() == ordinary:body(), name .. " " .. pname .. ": the grown hero page differs from the page")
    -- The hero's rings are born and done inside the growth, beside cells
    -- swept by a compass too.
    for _, part in ipairs(plan.parts) do
      if part.kind:find("^pattern_hero") then
        H.check(part.birth >= 0.02 - 1e-9 and part.birth + part.duration <= 0.6, name .. " " .. pname .. ": a hero ring outside its time")
      end
    end
    local births, cells = {}, 0
    for _, part in ipairs(plan.parts) do
      if part.kind == "pattern_hero" then births[#births + 1] = part.birth end
      if part.kind == "pattern" then cells = cells + 1 end
    end
    local _, n = hero_extent(ordinary.pattern.hero)
    H.check(#births == n and cells == ordinary.pattern.cells, name .. ": parts per ring")
    for i = 2, #births do H.check(births[i] > births[i - 1], name .. ": rings born out of order") end
    local sizes = {}
    for _, g in ipairs({ 0, 0.05, 0.2, 0.4, 0.6, 0.8, 0.95 }) do
      local s = spec(); s.grow = g
      Paint.reset_resources()
      sizes[#sizes + 1] = painted(Compose.page(s):body())
    end
    for i = 2, #sizes do H.check(sizes[i] > sizes[i - 1], name .. " " .. edge .. ": spec.grow frames do not grow") end
    local s = spec(); s.grow = 1
    Paint.reset_resources()
    H.check(Compose.page(s):body() == ordinary:body(), name .. ": spec.grow = 1 differs from the page")
  end
end

-- The guilloche band lies between the text and the field: every point of
-- it, strokes included, at least 2pt from the text block and 2pt short
-- of the gap the cells keep, at several block sizes and strand widths.
do
  for _, t in ipairs({ { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, { x0 = 30, y0 = 40, x1 = 240, y1 = 230 }, { x0 = 50, y0 = 50, x1 = 70, y1 = 60 } }) do
    for _, w in ipairs({ 0.6, 1.6 }) do
      local b = Hero.band(t, 9, 4, w)
      local near, far = math.huge, 0
      local function at(x, y, r)
        local d = rdist(x, y, { t.x0, t.y0, t.x1, t.y1 })
        near = math.min(near, d - r); far = math.max(far, d + r)
      end
      reach_of(b.strands[1], w, at); reach_of(b.strands[-1], w, at)
      for _, c in ipairs(b.crossings) do
        reach_of(c.piece, w, at)
        -- The clip covers the crossing: both strands, outlines included.
        H.check(c.clip >= 2 * w, string.format("a crossing's clip of %.2f is too small for strands %.1f wide", c.clip, w))
      end
      reach_of(b.dots, 0.35, at)
      reach_of(b.rules, 0.5, at)
      H.check(#b.crossings % 2 == 0 and #b.crossings >= 4, "the band's crossings do not alternate round it")
      H.check(near >= 2 and far <= 18 - 2, string.format("guilloche band from %.2f to %.2f of the text", near, far))
    end
  end
  -- No strand stroke ends where it can be seen: in the emitted stream,
  -- every stroke at a strand's width is closed, or lies inside a clip disc
  -- with both its ends, caps included, outside the disc. So no outline's
  -- round cap can fall across the other strokes of a strand at an eye.
  for _, t in ipairs({ { x0 = 120, y0 = 40, x1 = 330, y1 = 230 }, { x0 = 50, y0 = 50, x1 = 70, y1 = 60 } }) do
    for _, w in ipairs({ 1.6, 1.0 }) do
      local pb = Paint.new({ backend = "pdf" })
      local ink = { band = { 0, 0, 0.2 }, core = { 1, 1, 1 }, accent = { 1, 0.8, 0 }, line = { .5, .5, .5 },
        fill = { { 0.9, 0.1, 0.1 }, { 0.1, 0.1, 0.9 } }, width = w }
      local b = Hero.paint_band(pb, t, 9, 4, ink)
      local function nums(str) local out = {} for v in str:gmatch("%-?[%d%.]+") do out[#out + 1] = tonumber(v) end return out end
      local clip, closed, pieces, seams = nil, 0, 0, 0
      for _, line in ipairs(pb.out) do
        if line:find(" W n$") then
          local n = nums(line:match("^q (.*) W n$"))
          local cx, cy = 0, 0
          for j = 7, 25, 6 do cx, cy = cx + n[j] / 4, cy + n[j + 1] / 4 end
          clip = { cx, cy, math.sqrt((n[1] - cx) ^ 2 + (n[2] - cy) ^ 2) }
        elseif line == "Q" then clip = nil
        elseif line:find(" S Q$") then
          local width = tonumber(line:match("([%d%.]+) w "))
          local strand = math.abs(width - w * 72 / 72.27) < 0.02 or math.abs(width - 0.55 * w * 72 / 72.27) < 0.02
          if strand then
            local path = line:match(" 1 j (.*) S Q$")
            if path:find(" h$") then closed = closed + 1
            else
              local n = nums(path)
              local ends = { { n[1], n[2] }, { n[#n - 1], n[#n] } }
              local hidden = clip ~= nil
              for _, e in ipairs(ends) do
                if hidden and math.sqrt((e[1] - clip[1]) ^ 2 + (e[2] - clip[2]) ^ 2) < clip[3] + width / 2 then hidden = false end
              end
              if hidden then pieces = pieces + 1 else seams = seams + 1 end
            end
          end
        end
      end
      H.check(seams == 0, seams .. " strand strokes end in sight on the guilloche band")
      H.check(closed == 4 and pieces == #b.crossings, string.format("guilloche band: %d closed strand strokes, %d clipped pieces for %d crossings", closed, pieces, #b.crossings))
    end
  end
  -- The page paints it: a strand point 9 +- 4 out from the text's bottom.
  local _, seen2 = page({ pattern_edge = "guilloche" })
  local banded = false
  for _, q in ipairs(seen2) do
    local d = rdist(q[1], q[2], { sp.text.x0, sp.text.y0, sp.text.x1, sp.text.y1 })
    if q[2] < sp.text.y0 and d > 4.9 and d < 13.1 then banded = true end
  end
  H.check(banded, "edge=guilloche painted no band round the text")
end

-- Every pattern key's default (Settings.PATTERN) is what the field does
-- with the key unset: a page with the key set to its default paints the
-- same page.
do
  local unset = page():body()
  for k, d in pairs(Settings.PATTERN) do
    local set = page({ [Settings.SPEC[k]] = d }):body()
    H.check(set == unset, k .. "=" .. tostring(d) .. " paints another page than leaving " .. k .. " unset")
  end
end

-- Every colourway names its pattern roles and describes itself, and the
-- catalog carries both.
do
  local Inks = require("flora.inks")
  local listed = {}
  for _, c in ipairs(require("flora.catalog").build().colourways) do listed[c.name] = c end
  for _, name in ipairs(Inks.colourway_order) do
    local c = listed[name]
    H.check(c and c.about and #c.about > 20, name .. ": no description in the catalog")
    H.check(c and c.pattern and c.pattern.band and c.pattern.fielda and c.pattern.fieldb, name .. ": no pattern roles in the catalog")
  end
end

-- The ground is painted only when asked for.
do
  local off = page({ pattern = { asanoha = 1 }, pattern_palette = nil })
  local on = page({ pattern = { asanoha = 1 }, pattern_ground = "on" })
  H.check(off.pattern.inks.ground == nil, "asanoha painted a ground with ground unset")
  H.check(on.pattern.inks.ground ~= nil and on.pattern.grounded > 0, "ground=on painted no ground")
end

-- Truchet's ends (auto, closed, bleed, whole, cut) over the edge modes,
-- in a field and in a perimeter band, under both outer values, light and
-- dark, at two seeds, with a reservation beside the text: under every
-- ends but cut every band end in the field's interior is shared by
-- exactly two arcs and no arc crosses another; under all of them the
-- arcs keep the field's gap (pattern.lua's GAP plus half the band) from
-- the text and the reservation (tests/pattern_units.lua). The crossing
-- count (the expensive invariant) runs on the ends that draw hairpins.
do
  local Units = dofile("tests/pattern_units.lua")
  local truchet = Patterns.by_name.truchet
  local function truchet_case(case)
    local c = { pattern = { truchet = 1 }, seed = case.seed or 7,
      reserve = { { 150, 238, 230, 262 } } }
    for k, v in pairs(case) do c[k] = v end
    return c
  end
  local function truchet_check(case, deep, painted)
    local label = "truchet ends=" .. (case.pattern_ends or "auto") .. " edge=" .. case.pattern_edge
      .. " " .. case.layout .. (case.pattern_outer and " outer=" .. case.pattern_outer or "")
      .. (case.pattern_scale and " scale=" .. case.pattern_scale or "")
      .. (case.backdrop and " " .. case.backdrop or "") .. " seed " .. (case.seed or 7)
    local pt2, _, sp2 = page(truchet_case(case))
    H.check(#pt2.pattern.kept > 0, label .. ": no cell kept")
    local box = { 3, 3, sp2.width - 3, sp2.height - 3 }
    local ff = Pattern.field_factor(sp2, truchet)
    local w = Pattern.band_ink({}, truchet, sp2, (sp2.pattern_scale or 1) * ff, ff).width
    if case.pattern_ends ~= "cut" then
      local open, crossings, mind = Units.truchet(pt2.pattern.kept, box, deep, painted and w or nil)
      H.check(open == 0, label .. ": " .. open .. " band ends inside the field are not shared by exactly two arcs")
      if deep then H.check(crossings == 0, label .. ": " .. crossings .. " arc crossings") end
      if painted then
        H.check(mind > w, string.format("%s: unjoined arcs come within %.2f pt, a band width %.2f: the painted bands touch", label, mind, w))
      end
    end
    -- The gap check reads the cells' paths as painted: under a band's
    -- border edge the clip at the inner edge (and round the reservation)
    -- is what keeps the gap there, and the paths run past it to be cut.
    if not (case.layout == "perimeter" and case.pattern_edge == "border") then
      local rects = { { sp2.text.x0, sp2.text.y0, sp2.text.x1, sp2.text.y1 } }
      for _, r in ipairs(sp2.reserve or {}) do rects[#rects + 1] = r end
      local clear = Units.clearance(pt2.pattern.kept, rects)
      H.check(clear >= 6 + w / 2 - 1e-6,
        string.format("%s: arcs come within %.2f pt of the text or reservation (gap plus half band is %.2f)", label, clear, 6 + w / 2))
    end
    return pt2, sp2
  end
  -- A hairpin is a round turn: every sampled point of a hairpin arc
  -- (a cell's arcs past its two tile arcs) stands one radius, half a
  -- tile, from the corner it turns about -- the midpoint of its two
  -- ends on a straight run, a tile corner at a turn. Returns the
  -- greatest deviation from that radius, in pt.
  local function hairpin_deviation(pt2)
    local worst = 0
    for _, k in ipairs(pt2.pattern.kept) do
      local cell = k.cell
      if cell.arcs and cell.verts then
        local V = cell.verts
        local s = math.sqrt((V[2][1] - V[1][1]) ^ 2 + (V[2][2] - V[1][2]) ^ 2)
        for i, p in ipairs(cell.arcs) do
          if i > 2 then
            local pts = Units.polyline(p)
            local A, B = pts[1], pts[#pts]
            local C = { (A[1] + B[1]) / 2, (A[2] + B[2]) / 2 }
            if math.abs(A[1] - B[1]) > 1e-4 and math.abs(A[2] - B[2]) > 1e-4 then
              for _, v in ipairs(V) do
                local da = math.sqrt((v[1] - A[1]) ^ 2 + (v[2] - A[2]) ^ 2)
                local db = math.sqrt((v[1] - B[1]) ^ 2 + (v[2] - B[2]) ^ 2)
                if math.abs(da - s / 2) < 0.01 and math.abs(db - s / 2) < 0.01 then C = v end
              end
            end
            for _, q in ipairs(pts) do
              local d = math.abs(math.sqrt((q[1] - C[1]) ^ 2 + (q[2] - C[2]) ^ 2) - s / 2)
              if d > worst then worst = d end
            end
          end
        end
      end
    end
    return worst
  end
  local ENDS = { "auto", "closed", "bleed", "whole", "cut" }
  local function deep_ends(ends) return ends == "auto" or ends == "closed" or ends == "bleed" end
  for _, ends in ipairs(ENDS) do
    for _, edge in ipairs({ "dissolve", "cell", "fade", "border", "guilloche" }) do
      truchet_check({ layout = "surround", pattern_edge = edge, pattern_ends = ends }, deep_ends(ends))
    end
    for _, edge in ipairs({ "cell", "border", "fade", "dissolve", "rows" }) do
      truchet_check({ layout = "perimeter", pattern_edge = edge, pattern_ends = ends, perimeter_width = 12,
        text = { x0 = 90, y0 = 60, x1 = 270, y1 = 210 } }, deep_ends(ends))
    end
  end
  for _, ends in ipairs({ "closed", "whole" }) do
    truchet_check({ layout = "surround", pattern_edge = "cell", pattern_ends = ends, pattern_outer = "margin" }, true)
    truchet_check({ layout = "perimeter", pattern_edge = "cell", pattern_ends = ends, pattern_outer = "margin",
      perimeter_width = 12, text = { x0 = 90, y0 = 60, x1 = 270, y1 = 210 } }, true)
    truchet_check({ layout = "surround", pattern_edge = "cell", pattern_ends = ends, backdrop = "dark" }, true)
    truchet_check({ layout = "surround", pattern_edge = "cell", pattern_ends = ends, seed = 11 }, true)
    truchet_check({ layout = "perimeter", pattern_edge = "cell", pattern_ends = ends, seed = 11,
      perimeter_width = 12, text = { x0 = 90, y0 = 60, x1 = 270, y1 = 210 } }, true)
    truchet_check({ layout = "left", pattern_edge = "cell", pattern_ends = ends }, true)
  end
  -- The hairpin meetings: round
  -- hairpins, and a tile dropped wherever two bands would meet in the
  -- paint, across layouts, scales and seeds under the default edge
  -- (dissolve, where the walls are thinnest), and every edge and outer
  -- at two seeds. Painted separation is checked throughout (mind > a
  -- band width between bands sharing no end).
  for _, layout in ipairs({ "left", "right", "surround" }) do
    for _, scale in ipairs({ 0.5, 1, 1.7 }) do
      for seed = 1, 8 do
        truchet_check({ layout = layout, pattern_edge = "dissolve", pattern_scale = scale, seed = seed }, true, true)
      end
    end
  end
  for _, edge in ipairs({ "dissolve", "cell", "fade", "border", "guilloche" }) do
    for _, outer in ipairs({ "bleed", "margin" }) do
      for _, seed in ipairs({ 1, 5 }) do
        truchet_check({ layout = "surround", pattern_edge = edge, pattern_outer = outer, seed = seed }, true, true)
      end
    end
  end
  -- The narrow margin: on a 360x270 surround page whose
  -- text leaves only a thin field at scale 0.5, the field is almost
  -- all edge, so the meeting drops take a far larger share than on
  -- open pages -- measured 5.7-7.7% of the tiles the field kept (of
  -- 464 at bandwidth 1, seeds 1-6; the worst at bandwidth 0.25) --
  -- but still no meetings, no open ends, and no painted touch. The
  -- share is measured on the closed drawing itself: tiles the field
  -- kept (not blocked) against cells it returned.
  do
    local orig_cells = truchet.cells
    local last
    truchet.cells = function(env)
      local cs = orig_cells(env)
      if env.blocked then
        local s, n = env.size, 0
        for i = math.floor(env.x0 / s) - 1, math.ceil(env.x1 / s) do
          for j = math.floor(env.y0 / s) - 1, math.ceil(env.y1 / s) do
            if not env.blocked(i * s + s / 2, j * s + s / 2) then n = n + 1 end
          end
        end
        last = { n, n - #cs }
      end
      return cs
    end
    for _, bw in ipairs({ 1, 0.25 }) do
      for seed = 1, 6 do
        truchet_check({ layout = "surround", pattern_edge = "dissolve", pattern_scale = 0.5,
          pattern_bandwidth = bw, seed = seed, width = 360, height = 270,
          text = { x0 = 45, y0 = 40, x1 = 315, y1 = 230 } }, true, true)
        H.check(last ~= nil and last[1] > 0 and last[2] / last[1] <= 0.10,
          "truchet narrow margin bw=" .. bw .. " seed " .. seed .. ": dropped share "
            .. (last and string.format("%.1f%% (%d/%d)", 100 * last[2] / last[1], last[2], last[1]) or "unmeasured")
            .. " over the 10% bound")
      end
    end
    truchet.cells = orig_cells
  end
  -- The hairpins stay round turns at every scale.
  for _, scale in ipairs({ 0.5, 1, 1.7 }) do
    local pt2 = truchet_check({ layout = "surround", pattern_edge = "dissolve", pattern_scale = scale, seed = 3 }, true, true)
    local V = pt2.pattern.kept[1].cell.verts
    local s = math.sqrt((V[2][1] - V[1][1]) ^ 2 + (V[2][2] - V[1][2]) ^ 2)
    local dev = hairpin_deviation(pt2)
    H.check(dev < 0.02 * s, "truchet hairpins scale " .. scale .. ": a hairpin stands up to " .. string.format("%.3f", dev)
      .. " pt off its circle (radius " .. string.format("%.2f", s / 2) .. ")")
  end
  -- The pgf backend ends the bands butt too (paint.lua's cap in both
  -- branches); the painted joints themselves are measured in pixels
  -- in tests/test_pattern_raster.py.
  do
    local pgfpt = page({ pattern = { truchet = 1 }, layout = "surround", pattern_edge = "cell", backend = "pgf" })
    H.check(pgfpt:body():find("\\pgfsetbuttcap", 1, true) ~= nil,
      "truchet pgf: no butt-capped band stroke (the core streak is back in pgf)")
  end
  -- The walling-in looks only near each kept cell and still finds what a
  -- look at every failed cell finds: random places, many a rounding off a
  -- whole number of reaches, negative ones too.
  do
    local rng, differ, hits = Rng.new(5), 0, 0
    for round = 1, 200 do
      local reach = 0.75 * (1 + rng:next() * 40)
      local function coord()
        local v = (math.floor(rng:next() * 8) - 4) * reach
        local r = rng:next()
        if r < 0.25 then return v * (1 + 2 ^ -52) end
        if r < 0.5 then return v * (1 - 2 ^ -52) end
        if r < 0.75 then return v end
        return v + (rng:next() - 0.5) * reach
      end
      local entries, failed = {}, {}
      for i = 1, 30 do entries[i] = { v = { x = coord(), y = coord() } } end
      for i = 1, 1 + round % 20 do failed[i] = { x = coord(), y = coord() } end
      Pattern.wall_in(entries, failed, reach)
      for _, e in ipairs(entries) do
        local near = false
        for _, c in ipairs(failed) do
          if (e.v.x - c.x) ^ 2 + (e.v.y - c.y) ^ 2 < reach * reach then near = true; break end
        end
        if near then hits = hits + 1 end
        if near ~= (e.dead == true) then differ = differ + 1 end
      end
    end
    H.check(differ == 0 and hits > 1000, "walling-in: " .. differ .. " cells judged otherwise than by every failed cell (" .. hits .. " walled)")
  end
  -- The closed field's cost stays in the meeting search's segment
  -- tests: one whole-field search, then each trial drop
  -- rescores only the tile pairs its changed tiles touch, instead of
  -- searching the whole field per candidate. Counted, not timed, so
  -- the bound holds on any machine; before the optimisation the same
  -- page examined 2,985,936 segment pairs in 13 whole searches (4
  -- dropped tiles), this page's shape being the slowest measured.
  do
    local Meetings = require("flora.pat_truchet_meetings")
    Meetings.counters.segment_tests = 0
    Meetings.counters.full_searches = 0
    Meetings.counters.layouts = 0
    page({ width = 595, height = 842, layout = "surround", pattern = { truchet = 1 },
      pattern_scale = 0.5, seed = 7, text = { x0 = 595 * .3, y0 = 842 * .25, x1 = 595 * .75, y1 = 842 * .75 } })
    local c = Meetings.counters
    H.check(c.full_searches == 1,
      "truchet perf: " .. c.full_searches .. " whole-field meeting searches on one closed drawing, not 1")
    H.check(c.layouts <= 12,
      "truchet perf: " .. c.layouts .. " wall layouts on one closed drawing (more than one per trial drop plus the first)")
    H.check(c.segment_tests <= 500000,
      "truchet perf: " .. c.segment_tests .. " segment-pair tests on the slowest page shape, not at most 500000 (was 2985936)")
    -- A margin page at a small scale walls its field in more than once;
    -- the meetings are sought on the last drawing alone (before that:
    -- 3 whole searches, 109 layouts, 1393160 segment pairs).
    for _, k in ipairs({ "segment_tests", "full_searches", "layouts" }) do c[k] = 0 end
    local pt2 = page({ width = 455, height = 256, layout = "surround", pattern = { truchet = 1 },
      pattern_scale = 0.35, pattern_outer = "margin", seed = 7,
      text = { x0 = 455 * .3, y0 = 256 * .25, x1 = 455 * .75, y1 = 256 * .75 } })
    H.check(pt2.pattern.weaves > 2, "truchet perf margin: " .. pt2.pattern.weaves .. " drawings, the page no longer walls its field in")
    H.check(c.full_searches == 1,
      "truchet perf margin: " .. c.full_searches .. " whole-field meeting searches, not 1")
    H.check(c.layouts <= 45, "truchet perf margin: " .. c.layouts .. " wall layouts, not at most 45")
    H.check(c.segment_tests <= 550000,
      "truchet perf margin: " .. c.segment_tests .. " segment-pair tests, not at most 550000")
  end
  -- The tiles list reused between a field's first and closed drawings
  -- keyed by box, size and stream state (band strips never reuse,
  -- their paths are shifted in place): a page repainted after other
  -- scales, sizes, seeds and a band is still the same page, and the
  -- other scale is still itself.
  do
    local function tbody(opts) return page(opts):body() end
    local first = tbody({ layout = "surround", pattern = { truchet = 1 }, seed = 7 })
    local other = tbody({ layout = "surround", pattern = { truchet = 1 }, seed = 7, pattern_scale = 0.5 })
    H.check(other ~= first, "truchet tiles cache: scale 0.5 paints the scale 1 page")
    tbody({ layout = "perimeter", pattern = { truchet = 1 }, seed = 7, pattern_scale = 0.5,
      pattern_edge = "cell", perimeter_width = 12, text = { x0 = 90, y0 = 60, x1 = 270, y1 = 210 } })
    tbody({ width = 595, height = 842, layout = "surround", pattern = { truchet = 1 }, seed = 8 })
    H.check(tbody({ layout = "surround", pattern = { truchet = 1 }, seed = 7 }) == first,
      "truchet tiles cache: the first page repainted after other scales, sizes, seeds and a band differs")
    H.check(tbody({ layout = "surround", pattern = { truchet = 1 }, seed = 7, pattern_scale = 0.5 }) == other,
      "truchet tiles cache: the scale 0.5 page repainted differs")
  end
  -- Mutations: each invariant fails when its fault is put back.
  do
    local orig_cells = truchet.cells
    truchet.cells = function(env)
      local cs = orig_cells(env)
      if env.blocked then
        for _, c in ipairs(cs) do
          local arcs = {}
          for i = 1, math.min(2, #c.arcs) do arcs[i] = c.arcs[i] end
          c.arcs = arcs
        end
      end
      return cs
    end
    local mpt, _, msp = page(truchet_case({ layout = "surround", pattern_edge = "cell", pattern_ends = "closed" }))
    truchet.cells = orig_cells
    local mopen = Units.truchet(mpt.pattern.kept, { 3, 3, msp.width - 3, msp.height - 3 }, false)
    H.check(mopen > 0, "mutation (truchet hairpins stripped): open ends not caught")
    local kept2 = {}
    for i, k in ipairs(mpt.pattern.kept) do kept2[i] = k end
    kept2[#kept2 + 1] = { cell = { arcs = { { { "m", -5, 135 }, { "l", 365, 135 } } } } }
    local _, mcross = Units.truchet(kept2, { 3, 3, msp.width - 3, msp.height - 3 }, true)
    H.check(mcross > 0, "mutation (an arc drawn across the field): crossings not caught")
    local ff = Pattern.field_factor(msp, truchet)
    local w = Pattern.band_ink({}, truchet, msp, (msp.pattern_scale or 1) * ff, ff).width
    local bad_clear = Units.clearance({ kept2[#kept2] },
      { { msp.text.x0, msp.text.y0, msp.text.x1, msp.text.y1 } })
    H.check(bad_clear < 6 + w / 2, "mutation (an arc across the text): the gap check not caught")
    -- Flattened hairpins (straight chords for the turns): the roundness
    -- check catches them.
    truchet.cells = function(env)
      local cs = orig_cells(env)
      for _, c in ipairs(cs) do
        for i = 3, #c.arcs do
          local A = c.arcs[i][1]
          local L = c.arcs[i][#c.arcs[i]]
          local bx, by = L[#L - 1], L[#L]
          c.arcs[i] = { { "m", A[2], A[3] }, { "l", (A[2] + bx) / 2, (A[3] + by) / 2 }, { "l", bx, by } }
        end
      end
      return cs
    end
    local fpt = page(truchet_case({ layout = "surround", pattern_edge = "cell", pattern_ends = "closed" }))
    truchet.cells = orig_cells
    local V2 = fpt.pattern.kept[1].cell.verts
    local s2 = math.sqrt((V2[2][1] - V2[1][1]) ^ 2 + (V2[2][2] - V2[1][2]) ^ 2)
    H.check(hairpin_deviation(fpt) >= 0.02 * s2, "mutation (truchet hairpins flattened to chords): the roundness check not caught")
    -- Round caps back on the bands: no butt-capped stroke remains for
    -- the streak check to find.
    local K = require("flora.pat_kit")
    truchet.cells = function(env)
      local cs = orig_cells(env)
      for _, c in ipairs(cs) do
        c.paint = function(pt, cell, ink) K.band(pt, cell.arcs, ink, { many = true, core = "accent" }) end
      end
      return cs
    end
    local cpt = page({ pattern = { truchet = 1 }, layout = "surround", pattern_edge = "cell", backend = "pgf" })
    truchet.cells = orig_cells
    H.check(cpt:body():find("\\pgfsetbuttcap", 1, true) == nil, "mutation (truchet bands with round caps): the pgf butt-cap check not caught")
  end
  -- Growth: truchet's turns and the phyllotaxis hero (840 seeds, no
  -- contour) grow frame by frame and end at the finished page.
  local function growcheck(label, opts)
    local sizes = {}
    for _, g in ipairs({ 0, 0.3, 0.6, 0.9, 1 }) do
      local o = { grow = g }
      for k, v in pairs(opts) do o[k] = v end
      sizes[#sizes + 1] = painted(page(o):body())
    end
    H.check(sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] < sizes[4],
      label .. ": spec.grow frames do not grow")
    local grown = { grow = 1 }
    for k, v in pairs(opts) do grown[k] = v end
    H.check(page(grown):body() == page(opts):body(),
      label .. ": spec.grow = 1 differs from the page")
  end
  growcheck("truchet closed", { pattern = { truchet = 1 }, pattern_ends = "closed",
    layout = "surround", pattern_edge = "cell" })
  growcheck("phyllotaxis hero", { pattern_hero = "phyllotaxis" })
end

-- The 4.6.12 stars: every star point lies inside its own tile, so no ray
-- ends free (the tiling check above holds the tiles edge to edge).
do
  local cells = Patterns.by_name.stars_4_6_12.cells(
    { x0 = 0, y0 = 0, x1 = 200, y1 = 200, size = 15, rng = Rng.new(1) })
  local kinds, bad = {}, 0
  local function inside(x, y, P)
    local c, j = false, #P
    for i = 1, #P do
      local a, b = P[i], P[j]
      if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then c = not c end
      j = i
    end
    return c
  end
  for _, c in ipairs(cells) do
    kinds[c.kind] = (kinds[c.kind] or 0) + 1
    if c.x > 40 and c.x < 160 and c.y > 40 and c.y < 160 then
      for i = 2, #c.verts, 2 do
        if not inside(c.verts[i][1], c.verts[i][2], c.tile) then bad = bad + 1 end
      end
    end
  end
  H.check(kinds[12] and kinds[6] and kinds[4], "stars_4_6_12: a tile kind is missing")
  H.check(bad == 0, "stars_4_6_12: " .. bad .. " star points lie outside their tile (a ray ends free)")
end

-- Cosmatesque (joint auto, gap, flush, frame; every edge mode; field
-- and perimeter band; light and dark; scales 1 and 0.5; a reservation):
-- neighbouring hexagons never overlap; under flush and frame there is
-- no gap between neighbours; under gap the grout is one width
-- everywhere (0.07 of a side shrunk a cell, so the paper between
-- neighbours is 2 * 0.07 * cos(30°) of the full side, in proportion to
-- the cell). The hero's ring keeps 24 + 24 triangles and the cell's
-- recursion depth stays at most 2 at any cell size.
do
  local cosma = Patterns.by_name.cosmatesque
  -- A kept cell's painted hexagon: its verts scaled about their
  -- centroid to the radius the cell paints with (c.R, which the gap
  -- joint shrinks and flush/frame leave at the full side), never
  -- rebuilt from the centre and never recomputed from the joint:
  -- a perimeter strip's copy carries R with it (pattern.lua), turned
  -- for its side, so the outline is read from the verts themselves
  -- at the painted radius.
  local function cellpoly(c)
    local cx, cy = 0, 0
    for _, v in ipairs(c.verts) do cx, cy = cx + v[1], cy + v[2] end
    cx, cy = cx / #c.verts, cy / #c.verts
    local Rc = math.sqrt((c.verts[1][1] - cx) ^ 2 + (c.verts[1][2] - cy) ^ 2)
    local s = (c.R or Rc) / Rc
    local P = {}
    for _, v in ipairs(c.verts) do P[#P + 1] = { cx + (v[1] - cx) * s, cy + (v[2] - cy) * s } end
    return P, cx, cy
  end
  local function inside_strict(q, P)
    for i = 1, #P do
      local a, b = P[i], P[i % #P + 1]
      local ex, ey = b[1] - a[1], b[2] - a[2]
      if (ex * (q[2] - a[2]) - ey * (q[1] - a[1])) / math.sqrt(ex * ex + ey * ey) <= 1e-6 then
        return false
      end
    end
    return true
  end
  local function seg_d(q, a, b)
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and ((q[1] - a[1]) * dx + (q[2] - a[2]) * dy) / l2 or 0
    t = math.max(0, math.min(1, t))
    return math.sqrt((q[1] - a[1] - t * dx) ^ 2 + (q[2] - a[2] - t * dy) ^ 2)
  end
  local function seg_seg(a, b, c, d)
    local function cross(o, p, q) return (p[1] - o[1]) * (q[2] - o[2]) - (p[2] - o[2]) * (q[1] - o[1]) end
    -- Signs with an epsilon: segments that only meet at an end have a
    -- cross product of float dust there, not a sign.
    local function sgn(v) return v > 1e-9 and 1 or v < -1e-9 and -1 or 0 end
    local d1, d2, d3, d4 = sgn(cross(c, d, a)), sgn(cross(c, d, b)), sgn(cross(a, b, c)), sgn(cross(a, b, d))
    if d1 * d2 < 0 and d3 * d4 < 0 then return true end
    return math.min(seg_d(a, c, d), seg_d(b, c, d), seg_d(c, a, b), seg_d(d, a, b))
  end
  -- Neighbour pairs of the kept cells and what lies between their
  -- hexagons: overlap (a vertex strictly inside the other, or edges
  -- crossing) and the least distance between the polygons. Pairs are
  -- compared only within one turning of the hexagon (its first vertex's
  -- direction modulo a sixth of a turn), so a band of whole rows is
  -- checked strip by strip, not across its mitres.
  local function neighbours(kept)
    local cells = {}
    for _, k in ipairs(kept) do
      local c = k.cell
      local P, cx, cy = cellpoly(c)
      local Rc = math.sqrt((c.verts[1][1] - cx) ^ 2 + (c.verts[1][2] - cy) ^ 2)
      local ang = math.floor((math.atan(c.verts[1][2] - cy, c.verts[1][1] - cx) % (math.pi / 3)) / (math.pi / 12) + 0.5) % 4
      cells[#cells + 1] = { x = cx, y = cy, P = P, Rc = Rc, ang = ang }
    end
    local R = cells[1] and cells[1].Rc or 1
    local buckets = {}
    for i, c in ipairs(cells) do
      local bk = math.floor(c.x / (2 * R)) .. "," .. math.floor(c.y / (2 * R))
      buckets[bk] = buckets[bk] or {}
      buckets[bk][#buckets[bk] + 1] = i
    end
    local overlap, worst_gap, pairs_n, seen = 0, 0, 0, {}
    for i, c in ipairs(cells) do
      local P, cx, cy = c.P, math.floor(c.x / (2 * R)), math.floor(c.y / (2 * R))
      for ix = cx - 1, cx + 1 do
        for iy = cy - 1, cy + 1 do
          for _, j in ipairs(buckets[ix .. "," .. iy] or {}) do
            if j > i and not seen[i .. "|" .. j] then
              local o = cells[j]
              local d = math.sqrt((o.x - c.x) ^ 2 + (o.y - c.y) ^ 2)
              if d < 2.6 * R and o.ang == c.ang then
                seen[i .. "|" .. j] = true
                pairs_n = pairs_n + 1
                local Q, bad, crossed = o.P, false, false
                for _, q in ipairs(P) do if inside_strict(q, Q) then bad = true end end
                for _, q in ipairs(Q) do if inside_strict(q, P) then bad = true end end
                local dmin = math.huge
                for a = 1, #P do
                  for b = 1, #Q do
                    local dd = seg_seg(P[a], P[a % #P + 1], Q[b], Q[b % #Q + 1])
                    if dd == true then crossed = true; dd = 0 end
                    dmin = math.min(dmin, dd)
                  end
                end
                -- A shared edge touches at distance 0 without overlapping;
                -- a vertex strictly inside, or edges properly crossing, is.
                if bad or crossed then overlap = overlap + 1 end
                worst_gap = math.max(worst_gap, dmin)
              end
            end
          end
        end
      end
    end
    return overlap, worst_gap, pairs_n
  end
  local function cosma_check(case)
    local label = "cosmatesque joint=" .. (case.pattern_joint or "auto") .. " edge=" .. case.pattern_edge
      .. " " .. case.layout .. (case.backdrop and " " .. case.backdrop or "")
      .. " scale " .. (case.pattern_scale or 1)
    local c = { pattern = { cosmatesque = 1 }, seed = 7, reserve = { { 150, 238, 230, 262 } } }
    for k, v in pairs(case) do c[k] = v end
    local pt2 = page(c)
    H.check(#pt2.pattern.kept > 0, label .. ": no cell kept")
    local joint = case.pattern_joint or "auto"
    if joint == "auto" then joint = "gap" end
    local overlap, gap, npairs = neighbours(pt2.pattern.kept)
    H.check(npairs > 0, label .. ": no neighbour pairs")
    H.check(overlap == 0, label .. ": " .. overlap .. " neighbouring hexagons overlap")
    if joint == "gap" then
      local c0 = pt2.pattern.kept[1].cell
      local Rc = math.sqrt((c0.verts[1][1] - c0.x) ^ 2 + (c0.verts[1][2] - c0.y) ^ 2)
      local want = 2 * (Rc - Rc * 0.93) * math.cos(math.pi / 6)
      H.check(math.abs(gap - want) < 0.15,
        string.format("%s: grout %.2f pt between neighbours, not the one width %.2f", label, gap, want))
    else
      H.check(gap <= 1e-6, string.format("%s: %.2f pt of daylight between neighbouring hexagons under joint=%s", label, gap, joint))
    end
    return pt2
  end
  for _, joint in ipairs({ "auto", "gap", "flush", "frame" }) do
    for _, edge in ipairs({ "dissolve", "cell", "fade", "border", "guilloche" }) do
      cosma_check({ layout = "surround", pattern_edge = edge, pattern_joint = joint })
    end
    for _, edge in ipairs({ "cell", "border", "fade", "dissolve", "rows" }) do
      cosma_check({ layout = "perimeter", pattern_edge = edge, pattern_joint = joint, perimeter_width = 12,
        text = { x0 = 90, y0 = 60, x1 = 270, y1 = 210 } })
    end
    cosma_check({ layout = "surround", pattern_edge = "cell", pattern_joint = joint, pattern_scale = 0.5 })
    cosma_check({ layout = "perimeter", pattern_edge = "cell", pattern_joint = joint, pattern_scale = 0.5,
      perimeter_width = 12, text = { x0 = 90, y0 = 60, x1 = 270, y1 = 210 } })
  end
  cosma_check({ layout = "surround", pattern_edge = "cell", pattern_joint = "auto", backdrop = "dark" })
  cosma_check({ layout = "surround", pattern_edge = "cell", pattern_joint = "flush", backdrop = "dark" })
  -- Mutations, each self-checked: the same page unmutated passes the
  -- measure, the mutated page fails it. A cell shifted into its
  -- neighbour overlaps and breaks the grout's one width against the
  -- unmutated page's own gap; a painted radius changed at runtime
  -- (the gap shrink made deeper, flush hexagons grown past their
  -- side) moves the measured grout off the specified width and into
  -- overlap, which is what the painted-R measurement above is for.
  do
    local orig_cells = cosma.cells
    local function grout_want(pt2)
      local c0 = pt2.pattern.kept[1].cell
      local Rc = math.sqrt((c0.verts[1][1] - c0.x) ^ 2 + (c0.verts[1][2] - c0.y) ^ 2)
      return 2 * (Rc - Rc * 0.93) * math.cos(math.pi / 6)
    end
    local basept = page({ pattern = { cosmatesque = 1 }, pattern_joint = "gap", layout = "surround", pattern_edge = "cell" })
    local boverlap, bgap = neighbours(basept.pattern.kept)
    H.check(boverlap == 0 and math.abs(bgap - grout_want(basept)) < 0.15,
      "mutation baseline (cosmatesque gap): the unmutated page does not pass its own measure")
    cosma.cells = function(env)
      local cs = orig_cells(env)
      local mid, bd = nil, math.huge
      for _, c in ipairs(cs) do
        local d = (c.x - 60) ^ 2 + (c.y - 135) ^ 2
        if d < bd then mid, bd = c, d end
      end
      if mid then
        mid.x = mid.x + 3
        for _, v in ipairs(mid.verts) do v[1] = v[1] + 3 end
      end
      return cs
    end
    local mpt = page({ pattern = { cosmatesque = 1 }, pattern_joint = "gap", layout = "surround", pattern_edge = "cell" })
    cosma.cells = orig_cells
    local moverlap, mgap = neighbours(mpt.pattern.kept)
    H.check(moverlap > 0 or math.abs(mgap - bgap) > 0.5,
      "mutation (a cosmatesque cell shifted): overlap/grout faults not caught against the baseline")
    local function radius_mutation(joint, factor)
      cosma.cells = function(env)
        local cs = orig_cells(env)
        for _, c in ipairs(cs) do if c.R then c.R = c.R * factor end end
        return cs
      end
      local m = page({ pattern = { cosmatesque = 1 }, pattern_joint = joint, layout = "surround", pattern_edge = "cell" })
      cosma.cells = orig_cells
      local ov, gp = neighbours(m.pattern.kept)
      return ov, gp
    end
    local _, mgap2 = radius_mutation("gap", 0.60 / 0.93)
    H.check(math.abs(mgap2 - grout_want(basept)) > 0.15,
      "mutation (cosmatesque gap radius shrunk to 0.60 of the side): the grout width fault not caught")
    local fov = radius_mutation("flush", 1.2)
    H.check(fov > 0, "mutation (cosmatesque flush radius grown to 1.2 of the side): the overlap fault not caught")
  end
  -- Depth cap and the hero's ring, by counting painted paths.
  do
    local spec = { width = 360, height = 270, seed = 7, layout = "left", pattern = { cosmatesque = 1 } }
    Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse("colourway=tsuki-mi")), spec)
    local base = Pattern.role_inks(Rng.new(7):fork("pattern inks"), cosma, spec)
    local ink = Pattern.band_ink(Pattern.cell_inks(base, 1), cosma, spec, 1, 1)
    local function count_paths(paintfn, cell)
      local n, by_rgb = 0, {}
      local fake = { metal = 0,
        fill = function(_, path, rgb, _, opt)
          local m = opt and opt.many
          local cnt = m and #path or 1
          n = n + cnt
          by_rgb[rgb] = (by_rgb[rgb] or 0) + cnt
        end,
        stroke = function() end }
      paintfn(fake, cell, ink)
      return n, by_rgb
    end
    local big = cosma.cells({ x0 = 0, y0 = 0, x1 = 300, y1 = 300, size = 240, rng = Rng.new(1) })[1]
    local n_cell = count_paths(big.paint, big)
    H.check(n_cell == 73, "cosmatesque cell: " .. n_cell .. " painted paths at a large size, not depth 2's 73 (the cap is gone)")
    local Hero = require("flora.pattern_hero")
    local rings = Hero.motifs.cosmatesque(0, 0, 180, ink, {})
    local n_ring, by_rgb = 0, {}
    local fake = { metal = 0,
      fill = function(_, path, rgb, _, opt)
        if opt and opt.many then
          n_ring = n_ring + #path
          by_rgb[rgb] = (by_rgb[rgb] or 0) + #path
        end
      end,
      stroke = function() end }
    rings[2].paint(fake)
    local kinds = 0
    for _ in pairs(by_rgb) do kinds = kinds + 1 end
    H.check(n_ring == 48 and kinds == 2, "cosmatesque hero ring: " .. n_ring .. " triangles in " .. kinds .. " colours, not 24 + 24")
    -- The cellcolour key at depth 1: varied deals neighbouring cells
    -- different leaf colours; single (and no key at the cells level)
    -- lays them in the one colour.
    local function leaf_colours(cell)
      local _, by_rgb = count_paths(cell.paint, cell)
      H.check(by_rgb[ink.dark] ~= nil and by_rgb[ink.paper] ~= nil, "cosmatesque cell: ground or paper holes missing")
      local out = {}
      for rgb in pairs(by_rgb) do
        if rgb ~= ink.dark and rgb ~= ink.paper then out[rgb] = true end
      end
      return out
    end
    local function neighbours_differ(opts, trial)
      local cells = cosma.cells({ x0 = 0, y0 = 0, x1 = 90, y1 = 90, size = 13, rng = Rng.new(1), opts = opts })
      local a, best, bd = cells[1], nil, math.huge
      for _, c in ipairs(cells) do
        local d = (c.x - a.x) ^ 2 + (c.y - a.y) ^ 2
        if d > 1e-6 and d < bd then best, bd = c, d end
      end
      local la, lb = leaf_colours(a), leaf_colours(best)
      local na, nb = 0, 0
      for _ in pairs(la) do na = na + 1 end
      for _ in pairs(lb) do nb = nb + 1 end
      local shared = false
      for rgb in pairs(la) do if lb[rgb] then shared = true end end
      H.check(na == 1 and nb == 1, "cosmatesque depth-1 cell: not one leaf colour (" .. trial .. ")")
      return shared
    end
    H.check(not neighbours_differ({ cellcolour = "varied" }, "varied"),
      "cosmatesque cellcolour=varied: neighbouring depth-1 cells share a leaf colour")
    H.check(neighbours_differ({}, "no key"),
      "cosmatesque cellcolour: depth-1 cells without the key no longer paint in one colour")
    -- The key on whole pages: single and varied differ where cells
    -- are at depth 1 (scale 0.5 here) and agree where they are deeper
    -- (scale 2); auto is varied.
    local function cc_body(extra)
      local o = { pattern = { cosmatesque = 1 }, layout = "surround", pattern_edge = "cell", pattern_scale = 0.5 }
      for k, v in pairs(extra) do o[k] = v end
      return page(o):body()
    end
    H.check(cc_body({ pattern_cellcolour = "single" }) ~= cc_body({ pattern_cellcolour = "varied" }),
      "cellcolour: single and varied paint the same page at depth 1")
    H.check(cc_body({}) == cc_body({ pattern_cellcolour = "varied" }), "cellcolour: auto is not varied at depth 1")
    H.check(cc_body({ pattern_cellcolour = "single", pattern_scale = 2 }) == cc_body({ pattern_cellcolour = "varied", pattern_scale = 2 }),
      "cellcolour: single and varied differ on deeper cells")
    -- Across a perimeter band's mitres a few neighbours share a
    -- colour whatever the per-side phases: the four steps of -1
    -- around the band sum to -4, not 0 (mod 3), and where the
    -- remaining same-colour pairs fall among the mitres depends on
    -- the page. Measured on the painted cells of this 640x360 band
    -- (the kept copies carry their strip side; a cell across its
    -- strip's mitre diagonal was clipped away by its strip and is
    -- no neighbour): 3, 1, 1, 1 at the four mitres (bottom-left,
    -- top-left, bottom-right, top-right) — each mitre counted and
    -- bounded on its own (pat_cosmatesque.lua's PHASE).
    do
      local mpt = page({ width = 640, height = 360, layout = "perimeter", perimeter_width = 12,
        text = { x0 = 170, y0 = 90, x1 = 470, y1 = 270 }, pattern = { cosmatesque = 1 }, pattern_edge = "rows" })
      local bw = mpt.pattern.band.w
      local function painted(c)
        local x, y = c.x, c.y
        if c.side == 1 then
          if x < bw and y < bw and y > x then return false end
          if x > 640 - bw and y < bw and x + y > 640 then return false end
        elseif c.side == 2 then
          if x > 640 - bw and y < bw and x + y < 640 then return false end
          if x > 640 - bw and y > 360 - bw and y - x > -280 then return false end
        elseif c.side == 3 then
          if x > 640 - bw and y > 360 - bw and y - x < -280 then return false end
          if x < bw and y > 360 - bw and x + y < 360 then return false end
        elseif c.side == 4 then
          if x < bw and y > 360 - bw and x + y > 360 then return false end
          if x < bw and y < bw and y < x then return false end
        end
        return true
      end
      local cells = {}
      for _, k in ipairs(mpt.pattern.kept) do
        if k.cell.verts and k.cell.R and painted(k.cell) then cells[#cells + 1] = k.cell end
      end
      local v0 = cells[1].verts
      local s0 = math.sqrt((v0[2][1] - v0[1][1]) ^ 2 + (v0[2][2] - v0[1][2]) ^ 2)
      local mitres = {
        { f = function(x, y) return y - x end, inside = function(x, y) return x <= bw and y <= bw end },
        { f = function(x, y) return (360 - y) - x end, inside = function(x, y) return x <= bw and y >= 360 - bw end },
        { f = function(x, y) return y - (640 - x) end, inside = function(x, y) return x >= 640 - bw and y <= bw end },
        { f = function(x, y) return (360 - y) - (640 - x) end, inside = function(x, y) return x >= 640 - bw and y >= 360 - bw end },
      }
      local per_mitre, same_within, neigh = { 0, 0, 0, 0 }, 0, 0
      for i = 1, #cells do
        for j = i + 1, #cells do
          local a, b = cells[i], cells[j]
          if math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) < 2.0 * s0 then
            neigh = neigh + 1
            if a.shift == b.shift then
              local across = false
              for mi, m in ipairs(mitres) do
                local fa, fb = m.f(a.x, a.y), m.f(b.x, b.y)
                if fa * fb < 0 then
                  local t = fa / (fa - fb)
                  if m.inside(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t) then
                    across = true
                    per_mitre[mi] = per_mitre[mi] + 1
                  end
                end
              end
              if not across then same_within = same_within + 1 end
            end
          end
        end
      end
      H.check(neigh > 100, "cosmatesque mitres: only " .. neigh .. " neighbour pairs on the band page")
      H.check(same_within == 0, "cosmatesque mitres: " .. same_within .. " same-colour neighbours within a side")
      local mitre_names = { "bottom-left", "top-left", "bottom-right", "top-right" }
      local mitre_bound = { 3, 1, 1, 1 }
      for mi = 1, 4 do
        H.check(per_mitre[mi] <= mitre_bound[mi], "cosmatesque mitres: " .. per_mitre[mi]
          .. " same-colour neighbours across the " .. mitre_names[mi] .. " mitre (more than this page's "
          .. mitre_bound[mi] .. ")")
      end
    end
    -- The frame line's reach is in the cell's pad: measured on the
    -- stroke the paint actually draws, at three bandwidths.
    for _, bwk in ipairs({ 0.25, 1, 4 }) do
      local cells = cosma.cells({ x0 = 0, y0 = 0, x1 = 90, y1 = 90, size = 26, rng = Rng.new(1),
        opts = { joint = "frame", bandwidth = bwk } })
      local c = cells[5]
      local bw = 26 * (1.6 / 26) * bwk
      local fw = math.max(1.2, c.R * 0.13)
      H.check(c.pad ~= nil and math.abs(c.pad - math.max(0, fw / 2 - bw / 2)) < 1e-9,
        "cosmatesque frame pad at bandwidth " .. bwk .. ": pad " .. tostring(c.pad) .. ", frame half " .. fw / 2 .. ", band half " .. bw / 2)
      local widths = {}
      local fake = { metal = 0, fill = function() end,
        stroke = function(_, _, _, w) widths[#widths + 1] = w end }
      c.paint(fake, c, ink)
      H.check(widths[#widths] == fw, "cosmatesque frame stroke at bandwidth " .. bwk .. ": painted width " .. tostring(widths[#widths]) .. ", not " .. fw)
      H.check(fw / 2 <= bw / 2 + (c.pad or 0) + 1e-9,
        "cosmatesque frame line at bandwidth " .. bwk .. ": painted reach past the judge's allowance")
    end
    local plain = cosma.cells({ x0 = 0, y0 = 0, x1 = 90, y1 = 90, size = 26, rng = Rng.new(1), opts = { joint = "gap" } })[5]
    H.check(plain.pad == nil, "cosmatesque pad: set without the frame joint")
  end
  -- Growth and touches for the pattern and the hero.
  do
    local function grow2(label, opts)
      local sizes = {}
      for _, g in ipairs({ 0, 0.3, 0.6, 0.9, 1 }) do
        local o = { grow = g }
        for k, v in pairs(opts) do o[k] = v end
        sizes[#sizes + 1] = painted(page(o):body())
      end
      H.check(sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] < sizes[4],
        label .. ": spec.grow frames do not grow")
      local grown = { grow = 1 }
      for k, v in pairs(opts) do grown[k] = v end
      H.check(page(grown):body() == page(opts):body(), label .. ": spec.grow = 1 differs from the page")
    end
    grow2("cosmatesque pattern", { pattern = { cosmatesque = 1 }, layout = "surround", pattern_edge = "cell" })
    grow2("cosmatesque hero", { pattern_hero = "cosmatesque" })
    for _, tcase in ipairs({
      { pattern_glint = "on" }, { pattern_glint = "cells" }, { pattern_glint = "knobs" },
      { pattern_deviant = "on" }, { pattern_stray = "on" },
    }) do
      tcase.pattern = { cosmatesque = 1 }
      tcase.layout = "surround"
      local pt2 = page(tcase)
      local rep = pt2.pattern.touches or {}
      local laid = (rep.places or 0) > 0 or (rep.deviants and #rep.deviants > 0) or rep.stray ~= nil
      H.check(laid, "cosmatesque touches: nothing laid for " .. (tcase.pattern_glint or tcase.pattern_deviant or tcase.pattern_stray or "?"))
    end
    -- joint on a pattern with no joint changes nothing.
    local plain = page({ pattern = { truchet = 1 }, layout = "surround", pattern_edge = "cell" })
    local jointed = page({ pattern = { truchet = 1 }, layout = "surround", pattern_edge = "cell", pattern_joint = "frame" })
    H.check(plain:body() == jointed:body(), "joint=frame changed a truchet page")
  end
end

-- ends=whole under outer=margin (truchet, sikku_kolam: cells that fall
-- away as units): a band with no cell on the paper is dropped in
-- choose, so the kept cells are the painted ones -- none lies wholly
-- outside the paper, none is left out by the fits check at painting,
-- and no stray is reported laid on an empty page.
do
  local function whole_page(name, layout, scale, seed)
    local sp = { width = 455, height = 256, seed = seed, layout = layout,
      text = { x0 = 150, y0 = 50, x1 = 390, y1 = 205 } }
    local lines, y = {}, 196
    while y > 50 do lines[#lines + 1] = { x0 = 150, x1 = 390, y = y, y0 = y - 2, y1 = y + 8, h = 8, d = 2 }; y = y - 14 end
    sp.lines = lines
    Settings.to_spec(Settings.merge(Settings.from_spec(sp),
      Settings.parse("pattern=" .. name .. ", ends=whole, outer=margin, deviant=on, stray=on"
        .. (layout == "perimeter" and ", edge=cell" or "") .. ", scale=" .. scale)), sp)
    sp.layout = layout
    Paint.reset_resources()
    return Compose.page(sp)
  end
  local function off_paper(c)
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, q in ipairs(c.verts) do
      x0, y0, x1, y1 = math.min(x0, q[1]), math.min(y0, q[2]), math.max(x1, q[1]), math.max(y1, q[2])
    end
    return x1 < 0 or x0 > 455 or y1 < 0 or y0 > 256
  end
  for _, name in ipairs({ "truchet", "sikku_kolam" }) do
    for _, layout in ipairs({ "left", "surround", "perimeter" }) do
      for _, sc in ipairs({ 0.5, 1.5 }) do
        for _, seed in ipairs({ 1, 3 }) do
          local pt = whole_page(name, layout, sc, seed)
          local off = 0
          for _, k in ipairs(pt.pattern.kept) do if off_paper(k.cell) then off = off + 1 end end
          local where = name .. " " .. layout .. " scale " .. sc .. " seed " .. seed
          H.check(off == 0, where .. ": " .. off .. " kept cells lie entirely outside the paper")
          H.check((pt.pattern.unfit or 0) == 0, where .. ": " .. (pt.pattern.unfit or 0)
            .. " kept cells left out by the fits check at painting")
        end
      end
    end
  end
  -- The empty page: every band off the paper (left, scale 1.5, seed 3).
  -- Before the drop in choose, 28 cells stood in kept, none painted,
  -- and the report said a stray was laid.
  local pt = whole_page("truchet", "left", 1.5, 3)
  H.check(#pt.pattern.kept == 0, "truchet left scale 1.5 seed 3: kept is not empty on the empty page")
  H.check(not (pt.pattern.touches and pt.pattern.touches.stray),
    "truchet left scale 1.5 seed 3: a stray is reported laid on an empty page")
end

-- Phyllotaxis: 840 seeds, filled, with no stroke round them.
do
  local Hero = require("flora.pattern_hero")
  local p8 = Patterns.by_name.stars_8_4
  local spec = { width = 360, height = 270, seed = 7, layout = "left", pattern = { stars_8_4 = 1 } }
  Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse("colourway=tsuki-mi")), spec)
  local base = Pattern.role_inks(Rng.new(7):fork("pattern inks"), p8, spec)
  local ink = Pattern.band_ink(Pattern.cell_inks(base, 1, true), p8, spec, 1, 1)
  local circles, strokes = 0, 0
  local fake = {
    fill = function(_, path)
      for _, sub in ipairs(path) do
        for _, c in ipairs(sub) do if c[1] == "o" then circles = circles + 1 end end
      end
    end,
    stroke = function() strokes = strokes + 1 end,
  }
  for _, ring in ipairs(Hero.motifs.phyllotaxis(0, 0, 90, ink)) do ring.paint(fake) end
  H.check(circles == 840, "phyllotaxis: " .. circles .. " seeds painted, not 840")
  H.check(strokes == 0, "phyllotaxis: " .. strokes .. " contour strokes painted")
end

H.done("pattern")
