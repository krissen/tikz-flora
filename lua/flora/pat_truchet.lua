-- Truchet tiles in Smith's quarter-circle form: square tiles, each with
-- two quarter circles joining the midpoints of neighbouring sides, turned
-- one of two ways at random, so the arcs join into winding bands.
--
-- How the bands end where the field ends, by pattern.lua's ends handling
-- (auto takes this pattern's closed):
--   whole (ends=whole) a band is a unit: its arcs are the cells, grouped
--         by the band they belong to, so a band that cannot stand whole
--         falls away whole.
--   closed (ends=closed, the default) the field is drawn again
--         with the dropped tiles as a wall (pattern.lua's reweave): the
--         band ends along the wall are paired off (the first with the
--         second, the third with the fourth, ... from a start drawn from
--         the page's seed), and each pair is joined by a hairpin on the
--         dropped side of the wall, so every band turns back there and
--         none ends loose. A hairpin reaches half a tile past the wall;
--         its tile's pad says so, so pattern.lua walls tiles in until
--         the hairpin keeps the field's gap like everything it paints.

local K = require("flora.pat_kit")
local pi = math.pi
local SCALE, WIDTH = 18, 3
-- The hairpins keep this much painted band between them across a
-- one-tile gap, on top of the half band on each side (see hairpin).
local REACH_GAP = 0.5

local function paint(pt, c, ink)
  K.band(pt, c.arcs, ink, { many = true, core = "accent" })
end

local function construct(pt, c, ink)
  pt:stroke(c.arcs, ink.line, K.cline(ink), 1, { many = true })
end

local function quarter(cx, cy, r, a0)
  local c = { { "m", cx + r * math.cos(a0), cy + r * math.sin(a0) } }
  for _, s in ipairs(K.arc(cx, cy, r, a0, a0 + pi / 2)) do c[#c + 1] = s end
  return c
end

-- One quarter circle about (cx, cy) from a0, with its ends (the midpoints
-- of two tile sides) as doubled grid keys and the arc's own midpoint.
local function arc_of(cx, cy, r, a0, s)
  local a1 = a0 + pi / 2
  local p = { cx + r * math.cos(a0), cy + r * math.sin(a0) }
  local q = { cx + r * math.cos(a1), cy + r * math.sin(a1) }
  -- Whole-number keys, never "-0": an end computed as a hair negative
  -- (a cosine at a half turn) must key as the 0 of its neighbour arc.
  local function key(v) return string.format("%d,%d", math.floor(v[1] / (s / 2) + 0.5), math.floor(v[2] / (s / 2) + 0.5)) end
  return { p = p, q = q, kp = key(p), kq = key(q),
    mid = { cx + r * math.cos(a0 + pi / 4), cy + r * math.sin(a0 + pi / 4) },
    path = quarter(cx, cy, r, a0) }
end

-- The tiles over env's box, as today: one draw a tile, i then j.
local function tiles(env)
  local s, r = env.size, env.size / 2
  local list = {}
  for i = math.floor(env.x0 / s) - 1, math.ceil(env.x1 / s) do
    for j = math.floor(env.y0 / s) - 1, math.ceil(env.y1 / s) do
      local x, y = i * s, j * s
      local arcs
      if env.rng:next() < 0.5 then
        arcs = { arc_of(x, y, r, 0, s), arc_of(x + s, y + s, r, pi, s) }
      else
        arcs = { arc_of(x + s, y, r, pi / 2, s), arc_of(x, y + s, r, 3 * pi / 2, s) }
      end
      list[#list + 1] = { i = i, j = j, x = x, y = y, arcs = arcs }
    end
  end
  return list, s
end

local function tile_cell(t, s, arcs, pad)
  return { x = t.x + s / 2, y = t.y + s / 2, arcs = arcs, pad = pad,
    verts = { { t.x, t.y }, { t.x + s, t.y }, { t.x + s, t.y + s }, { t.x, t.y + s } },
    paint = paint, construct = construct }
end

-- ends=whole: one cell an arc, grouped by its band (the arcs joined at the
-- midpoints they share), so the field drops a band whole or not at all.
local function whole_cells(env)
  local list = tiles(env)
  local arcs, atnode = {}, {}
  for _, t in ipairs(list) do
    for _, a in ipairs(t.arcs) do
      arcs[#arcs + 1] = a
      for _, k in ipairs({ a.kp, a.kq }) do
        atnode[k] = atnode[k] or {}
        atnode[k][#atnode[k] + 1] = a
      end
    end
  end
  local band, nbands = {}, 0
  for _, a in ipairs(arcs) do
    if not band[a] then
      nbands = nbands + 1
      local stack = { a }
      band[a] = nbands
      while #stack > 0 do
        local cur = stack[#stack]
        stack[#stack] = nil
        for _, k in ipairs({ cur.kp, cur.kq }) do
          for _, nb in ipairs(atnode[k] or {}) do
            if not band[nb] then band[nb] = nbands; stack[#stack + 1] = nb end
          end
        end
      end
    end
  end
  local out = {}
  for _, a in ipairs(arcs) do
    -- fixed: an arc is never thinned toward the text nor left out as a
    -- lone cell; its band falls whole by the group's verdict (above).
    out[#out + 1] = { x = a.mid[1], y = a.mid[2], group = "band " .. band[a], fixed = true,
      verts = { a.p, a.mid, a.q }, arcs = { a.path }, paint = paint, construct = construct }
  end
  return out
end

-- ends=closed, the second drawing (pattern.lua's reweave): the tiles the
-- field kept, with a hairpin along the wall between dropped and kept tiles
-- joining each band that reaches the wall to the next one along it.
local function closed_cells(env)
  local list, s = tiles(env)
  local r = s / 2
  local kept = {}
  for _, t in ipairs(list) do
    if not env.blocked(t.x + r, t.y + r) then kept[t.i .. "," .. t.j] = t end
  end
  local function iskept(i, j) return kept[i .. "," .. j] ~= nil end
  local function vkey(x, y) return string.format("%.0f,%.0f", x / r, y / r) end
  local edges, outgoing = {}, {}
  for _, t in ipairs(list) do
    if iskept(t.i, t.j) then
      local x, y = t.x, t.y
      -- Each side the kept tile has to a tile that is not kept: a directed
      -- boundary edge, the tile on its left. Its direction is whole
      -- numbers, not a quotient of coordinates: the walk compares
      -- directions for equality, and (x + s - x) / s is not always 1.
      local sides = {
        { 0, -1, x, y, x + s, y, 1, 0 }, { 1, 0, x + s, y, x + s, y + s, 0, 1 },
        { 0, 1, x + s, y + s, x, y + s, -1, 0 }, { -1, 0, x, y + s, x, y, 0, -1 },
      }
      for _, sd in ipairs(sides) do
        if not iskept(t.i + sd[1], t.j + sd[2]) then
          local e = { tile = t, ax = sd[3], ay = sd[4], bx = sd[5], by = sd[6],
            mx = (sd[3] + sd[5]) / 2, my = (sd[4] + sd[6]) / 2,
            ux = sd[7], uy = sd[8] }
          edges[#edges + 1] = e
          local k = vkey(e.ax, e.ay)
          outgoing[k] = outgoing[k] or {}
          outgoing[k][#outgoing[k] + 1] = e
        end
      end
    end
  end
  -- The band's full width at this cell size and the bandwidth key
  -- (pattern.lua puts the key in env.opts; 1 when a caller made the
  -- env without it, as the settings' default).
  local bwkey = (env.opts and tonumber(env.opts.bandwidth)) or 1
  local bw = s * (WIDTH / SCALE) * bwkey
  -- How far a hairpin may reach from its wall: half a tile less half
  -- the band less REACH_GAP. Two hairpins from opposite sides of a
  -- one-tile gap then keep their centrelines at least a band width and
  -- two gaps apart in the painted band, and two about corners a tile
  -- apart cannot touch either: each stays within that reach of its
  -- own wall, and the walls across a gap are a tile apart. (The
  -- guarantee is in the comment at the pairing below; the test
  -- measures the reach on the painted paths.)
  local reach = math.max(r - bw / 2 - REACH_GAP, 0.05 * s)
  -- The hairpin from the midpoint of e1 to that of e2, along the wall
  -- on its dropped side (the right of its direction, the kept tiles on
  -- its left): two cubics through a midpoint M on the turn's bisector,
  -- at the turn's reach from the corner, handles along the tangents,
  -- so the hairpin meets both bands at right angles to the wall and
  -- stays within `reach` of the wall it runs along. A circle about the
  -- corner reaches the full half tile and meets the hairpin opposite;
  -- this flatter turn does not (see `reach` above).
  local function hairpin(e1, e2)
    local A, B = { e1.mx, e1.my }, { e2.mx, e2.my }
    local cx, cy, a0, sweep
    if e1.ux == e2.ux and e1.uy == e2.uy then
      cx, cy = (A[1] + B[1]) / 2, (A[2] + B[2]) / 2
      a0 = math.atan(A[2] - cy, A[1] - cx)
      sweep = pi
    else
      cx, cy = e2.ax, e2.ay
      a0 = math.atan(A[2] - cy, A[1] - cx)
      local ccw = (math.atan(B[2] - cy, B[1] - cx) - a0) % (2 * pi)
      local function dropped(sw)
        local m = a0 + sw / 2
        return not iskept(math.floor((cx + r * math.cos(m)) / s), math.floor((cy + r * math.sin(m)) / s))
      end
      sweep = dropped(ccw) and ccw or ccw - 2 * pi
      if not dropped(ccw) and not dropped(ccw - 2 * pi) then
        error(string.format("truchet hairpin at %.0f,%.0f: neither sweep lies on the dropped side", cx, cy))
      end
    end
    local sgn = sweep >= 0 and 1 or -1
    local am = a0 + sweep / 2
    local em = { math.cos(am), math.sin(am) }
    local is_quarter = math.abs(sweep) < 3 * pi / 4
    local mu = is_quarter and math.min(r, reach * math.sqrt(2)) or reach
    local M = { cx + mu * em[1], cy + mu * em[2] }
    local function tangent(a) return { -sgn * math.sin(a), sgn * math.cos(a) } end
    local ta, tm, tb = tangent(a0), tangent(am), tangent(a0 + sweep)
    local function dist(p, q) return math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2) end
    local ha = math.min(reach, dist(M, A) / 3)
    local hb = math.min(reach, dist(M, B) / 3)
    local hm = math.min(reach, dist(M, A) / 3, dist(M, B) / 3)
    -- A three-quarter turn's first cubic reaches out past its midpoint
    -- control point's distance from the corner unless the handle there
    -- is short; a quarter of it keeps the curve within the reach.
    if math.abs(sweep) > 5 * pi / 4 then hm = hm * 0.25 end
    local function off(p, t, h) return { p[1] + t[1] * h, p[2] + t[2] * h } end
    local p1, p2, p3, p4 = off(A, ta, ha), off(M, tm, -hm), off(M, tm, hm), off(B, tb, -hb)
    return { { "m", A[1], A[2] },
      { "c", p1[1], p1[2], p2[1], p2[2], M[1], M[2] },
      { "c", p3[1], p3[2], p4[1], p4[2], B[1], B[2] } }
  end
  -- Pair the wall's ends off along each loop: (1, 2), (3, 4), ... A
  -- closed orthogonal loop has an even number of unit edges, so the pairs
  -- come out even. Where the pairing starts is drawn from the page's seed
  -- (the same draw on every redraw pattern.lua makes while walling tiles
  -- in, so the phase holds): no page pairs its corners the same way as
  -- another, and no corner is always the odd one.
  --
  -- Two hairpins cannot meet: each stays within `reach` of its wall
  -- (its two cubics' control points do, measured against the wall
  -- segment they belong to, and a bezier point is a weighted mean of
  -- its controls, so it stays within the reach of that segment too).
  -- Across a one-tile gap the two walls are a tile apart, and twice
  -- the reach plus a band width plus two gaps is a tile, so the
  -- painted bands keep two gaps between them there; about corners a
  -- tile apart the same reach is what keeps the turns apart. The
  -- test measures the reach on the painted paths.
  local offset = env.rng:next() < 0.5 and 0 or 1
  local extra, used = {}, {}
  for _, e0 in ipairs(edges) do
    if not used[e0] then
      local loop, e = {}, e0
      -- The next edge along the wall: right turn first, then left, then
      -- straight round the corner. Chosen among all edges at the vertex,
      -- not only unused ones, this successor is a permutation of the
      -- boundary edges (at a pinch point it pairs each incoming edge
      -- with one outgoing), so the loops partition the edges and every
      -- loop closes where it started. Right first is what keeps a
      -- hairpin off a kept tile at a pinch point (two kept tiles meeting
      -- at a corner): the successor then joins the two lobes' edges
      -- across a dropped diagonal tile, where the short hairpin lies on
      -- the dropped side; the left turn would pair one lobe's own two
      -- edges and send its hairpin through that lobe.
      while e do
        used[e] = true
        loop[#loop + 1] = e
        if #loop > #edges then break end
        local prefs = { { e.uy, -e.ux }, { -e.uy, e.ux }, { e.ux, e.uy }, { -e.ux, -e.uy } }
        local nxt
        for _, p in ipairs(prefs) do
          for _, o in ipairs(outgoing[vkey(e.bx, e.by)] or {}) do
            if o.ux == p[1] and o.uy == p[2] then nxt = o; break end
          end
          if nxt then break end
        end
        e = nxt
        if e == e0 then break end
      end
      local function pair(a, b)
        local t = a.tile
        extra[t] = extra[t] or {}
        extra[t][#extra[t] + 1] = hairpin(a, b)
      end
      for k = 1 + offset, #loop - 1, 2 do pair(loop[k], loop[k + 1]) end
      if offset == 1 and #loop % 2 == 0 and #loop > 0 then pair(loop[#loop], loop[1]) end
    end
  end
  local out = {}
  for _, t in ipairs(list) do
    if iskept(t.i, t.j) then
      local arcs = { t.arcs[1].path, t.arcs[2].path }
      for _, hp in ipairs(extra[t] or {}) do arcs[#arcs + 1] = hp end
      -- A tile with a hairpin on it reaches half a tile past the wall,
      -- its arc's control points a little further (a quarter-turn
      -- cubic's control point stands 1.14 radii out): its pad says so
      -- to the judge (see the header).
      out[#out + 1] = tile_cell(t, s, arcs, extra[t] and r * 1.15 or nil)
    end
  end
  return out
end

return {
  name = "truchet",
  title = "Truchet tiles of quarter circles, turned at random into winding bands",
  tags = { "truchet", "tiles", "square" },
  roles = { "band", "accent" },
  scale = SCALE,
  width = WIDTH, core = 0.5, bands = "strap",
  -- Drawn again with the field's edge as a wall under ends=closed, its
  -- own ends value (auto takes it): the bands turn back paired along the
  -- wall, on its dropped side. Under ends=whole its bands fall whole;
  -- under cut they end tile by tile, as before.
  reweave = true, ends = "closed",
  cells = function(env)
    if env.blocked then return closed_cells(env) end
    local opts = env.opts or {}
    if opts.units then return whole_cells(env) end
    local list, s = tiles(env)
    local out = {}
    for _, t in ipairs(list) do
      out[#out + 1] = tile_cell(t, s, { t.arcs[1].path, t.arcs[2].path })
    end
    return out
  end,
}
