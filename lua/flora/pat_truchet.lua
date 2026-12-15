-- Truchet tiles in Smith's quarter-circle form: square tiles, each with
-- two quarter circles joining the midpoints of neighbouring sides, turned
-- one of two ways at random, so the arcs join into winding bands.
--
-- How the bands end where the field ends, by pattern.lua's ends handling
-- (prototype options for the pattern audit; the default under ends=auto
-- is still cut, today's tile by tile):
--   whole (pattern_opts.units, ends=whole) a band is a unit: its arcs are
--         the cells, grouped by the band they belong to, so a band that
--         cannot stand whole falls away whole.
--   closed (pattern_opts.reweave, ends=closed) the field is drawn again
--         with the dropped tiles as a wall (pattern.lua's reweave): a
--         band reaching the wall turns back there, in a hairpin joining
--         it to the next band along the wall, so no band ends loose.

local K = require("flora.pat_kit")
local pi = math.pi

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
  local function key(v) return string.format("%.0f,%.0f", v[1] / (s / 2), v[2] / (s / 2)) end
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

local function tile_cell(t, s, arcs)
  return { x = t.x + s / 2, y = t.y + s / 2, arcs = arcs,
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
      -- boundary edge, the tile on its left.
      local sides = {
        { 0, -1, x, y, x + s, y }, { 1, 0, x + s, y, x + s, y + s },
        { 0, 1, x + s, y + s, x, y + s }, { -1, 0, x, y + s, x, y },
      }
      for _, sd in ipairs(sides) do
        if not iskept(t.i + sd[1], t.j + sd[2]) then
          local e = { tile = t, ax = sd[3], ay = sd[4], bx = sd[5], by = sd[6],
            mx = (sd[3] + sd[5]) / 2, my = (sd[4] + sd[6]) / 2,
            ux = (sd[5] - sd[3]) / s, uy = (sd[6] - sd[4]) / s }
          edges[#edges + 1] = e
          local k = vkey(e.ax, e.ay)
          outgoing[k] = outgoing[k] or {}
          outgoing[k][#outgoing[k] + 1] = e
        end
      end
    end
  end
  -- The hairpin from the midpoint of e1 to that of e2, along the wall: a
  -- semicircle on a straight run, a quarter or three-quarter turn of a
  -- circle about the wall's corner, through the kept side.
  local function hairpin(e1, e2)
    local A, B = { e1.mx, e1.my }, { e2.mx, e2.my }
    local cx, cy, a0, a1
    if e1.ux == e2.ux and e1.uy == e2.uy then
      cx, cy = (A[1] + B[1]) / 2, (A[2] + B[2]) / 2
      a0 = math.atan(A[2] - cy, A[1] - cx)
      a1 = a0 - pi
    else
      cx, cy = e2.ax, e2.ay
      a0 = math.atan(A[2] - cy, A[1] - cx)
      local ccw = (math.atan(B[2] - cy, B[1] - cx) - a0) % (2 * pi)
      local function inside(sweep)
        local m = a0 + sweep / 2
        return iskept(math.floor((cx + r * math.cos(m)) / s), math.floor((cy + r * math.sin(m)) / s))
      end
      local sweep = inside(ccw) and ccw or ccw - 2 * pi
      if not inside(ccw) and not inside(ccw - 2 * pi) then sweep = ccw end
      a1 = a0 + sweep
    end
    local path = { { "m", A[1], A[2] } }
    for _, seg in ipairs(K.arc(cx, cy, r, a0, a1)) do path[#path + 1] = seg end
    return path
  end
  local extra, used = {}, {}
  for _, e0 in ipairs(edges) do
    if not used[e0] then
      local loop, e = {}, e0
      while e and not used[e] do
        used[e] = true
        loop[#loop + 1] = e
        -- The next edge along the wall: at a pinch point, the leftmost
        -- way round the tile the wall came from.
        local prefs = { { -e.uy, e.ux }, { e.ux, e.uy }, { e.uy, -e.ux }, { -e.ux, -e.uy } }
        local nxt
        for _, p in ipairs(prefs) do
          for _, o in ipairs(outgoing[vkey(e.bx, e.by)] or {}) do
            if not used[o] and o.ux == p[1] and o.uy == p[2] then nxt = o; break end
          end
          if nxt then break end
        end
        e = nxt
      end
      for k = 1, #loop do
        local t = loop[k].tile
        extra[t] = extra[t] or {}
        extra[t][#extra[t] + 1] = hairpin(loop[k], loop[k % #loop + 1])
      end
    end
  end
  local out = {}
  for _, t in ipairs(list) do
    if iskept(t.i, t.j) then
      local arcs = { t.arcs[1].path, t.arcs[2].path }
      for _, hp in ipairs(extra[t] or {}) do arcs[#arcs + 1] = hp end
      out[#out + 1] = tile_cell(t, s, arcs)
    end
  end
  return out
end

return {
  name = "truchet",
  title = "Truchet tiles of quarter circles, turned at random into winding bands",
  tags = { "truchet", "tiles", "square" },
  roles = { "band", "accent" },
  scale = 18,
  width = 3, core = 0.5, bands = "strap",
  -- Drawn again with the field's edge as a wall under pattern_opts.reweave
  -- (ends=closed); the default under ends=auto is still cut.
  reweave = true,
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
