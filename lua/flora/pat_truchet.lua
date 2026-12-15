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
--         Round hairpins from opposite sides of a one-tile gap meet in
--         its middle, so a tile that gives rise to a meeting (its own
--         arcs or hairpins within a band width of another band) is
--         dropped and the wall laid again, until no two bands meet;
--         the bands keep their round form throughout.

local K = require("flora.pat_kit")
local pi = math.pi
local SCALE, WIDTH = 18, 3
-- How far past a cell's edge a band is painted flat: enough that the
-- next cell's core covers the joint however the shared point was
-- computed, at any rendering resolution.
local EXT = 0.4

-- Each arc lengthened along its end tangents, the ends kept flat
-- (cap = 0 below): a band here continues from cell to cell, and two
-- flat ends meeting exactly at a joint leave a light hairline where
-- they were rounded (a raster no-man's-land a few hundredths wide),
-- while a round cap at a cell's first point paints over the previous
-- cell's core, a dark streak across the band. Painted a little past
-- the joint, the band runs through. The core goes further than the
-- contour at a joint (CORE_EXT against EXT): where the two flat ends
-- meet, the end pixel is half contour, half of what is left, and a
-- quarter of it stays contour colour unless the core covers the
-- contour's end pixel outright. At a free end (a band ending at a
-- dropped tile, or at a neighbour not yet born while growing) the
-- core ends with the contour, so nothing sticks out past it.
-- `annotate` (called by pattern.lua with the drawing's kept cells,
-- pattern.lua's paint loop) marks which ends continue into a
-- neighbour's band, and paint reads the marks in c.core_ext.
local CORE_EXT = 0.8
local annotate_cache = {}
local function annotate(c, kept, grow)
  if annotate_cache.kept ~= kept or annotate_cache.grow ~= grow then
    local pts = {}
    for _, k in ipairs(kept) do
      if not grow or (k.birth or 0) <= grow then
        for ai, p in ipairs(k.cell.arcs or {}) do
          local f, l = p[1], p[#p]
          pts[#pts + 1] = { { f[2], f[3] }, k.cell, ai, 1 }
          pts[#pts + 1] = { { l[#l - 1], l[#l] }, k.cell, ai, 2 }
        end
      end
    end
    local parent = {}
    local function root(i)
      while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end
      return i
    end
    local grid = {}
    for i, e in ipairs(pts) do
      parent[i] = i
      local gx, gy = math.floor(e[1][1]), math.floor(e[1][2])
      for ix = gx - 1, gx + 1 do
        for iy = gy - 1, gy + 1 do
          for _, j in ipairs(grid[ix .. "," .. iy] or {}) do
            local o = pts[j][1]
            if math.abs(o[1] - e[1][1]) < 0.2 and math.abs(o[2] - e[1][2]) < 0.2 then
              local ri, rj = root(i), root(j)
              if ri ~= rj then parent[rj] = ri end
            end
          end
        end
      end
      local bk = gx .. "," .. gy
      grid[bk] = grid[bk] or {}
      grid[bk][#grid[bk] + 1] = i
    end
    local counts, by_cell = {}, {}
    for i, e in ipairs(pts) do
      local r = root(i)
      counts[r] = (counts[r] or 0) + 1
      e[5] = r
    end
    for _, e in ipairs(pts) do
      local m = by_cell[e[2]]
      if not m then m = {}; by_cell[e[2]] = m end
      m[e[3] .. ":" .. e[4]] = counts[e[5]]
    end
    annotate_cache = { kept = kept, grow = grow, by_cell = by_cell }
  end
  local m = annotate_cache.by_cell[c]
  if m then
    c.core_ext = {}
    for ai = 1, #(c.arcs or {}) do
      c.core_ext[ai] = {
        (m[ai .. ":1"] or 0) >= 2 and CORE_EXT or EXT,
        (m[ai .. ":2"] or 0) >= 2 and CORE_EXT or EXT,
      }
    end
  end
end

local function extend_one(p, e_start, e_end)
  local A = { p[1][2], p[1][3] }
  local last = p[#p]
  local B = { last[#last - 1], last[#last] }
  local function dir(from, to)
    local dx, dy = to[1] - from[1], to[2] - from[2]
    local l = math.sqrt(dx * dx + dy * dy)
    return l > 0 and { dx / l, dy / l } or { 0, 0 }
  end
  local c2 = p[2]
  local tA = dir(A, { c2[2], c2[3] })
  local tB
  if last[1] == "c" then
    tB = dir({ last[4], last[5] }, B)
  else
    local prev = p[#p - 1]
    tB = dir({ prev[#prev - 1], prev[#prev] }, B)
  end
  local q = { { "m", A[1] - tA[1] * e_start, A[2] - tA[2] * e_start }, { "l", A[1], A[2] } }
  for i = 2, #p do q[#q + 1] = p[i] end
  q[#q + 1] = { "l", B[1] + tB[1] * e_end, B[2] + tB[2] * e_end }
  return q
end

local function paint(pt, c, ink)
  if ink.bands == "line" then
    local ps = {}
    for i, p in ipairs(c.arcs) do ps[i] = extend_one(p, EXT, EXT) end
    pt:stroke(ps, ink.band, ink.linew or 0.6, 1, { many = true, cap = 0 })
    return
  end
  local contour, core = {}, {}
  for i, p in ipairs(c.arcs) do
    contour[i] = extend_one(p, EXT, EXT)
    local ce = c.core_ext and c.core_ext[i]
    core[i] = extend_one(p, ce and ce[1] or EXT, ce and ce[2] or EXT)
  end
  local W = ink.width
  pt:stroke(contour, ink.band, W, 1, { many = true, cap = 0 })
  local cw = K.core_width(W, ink.corefrac)
  if cw >= K.CORE_MIN then K.core_stroke(pt, core, ink, "accent", cw, { many = true, cap = 0 }) end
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
    paint = paint, construct = construct, annotate = annotate }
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
    out[#out + 1] = { x = a.mid[1], y = a.mid[2], group = "band " .. band[a], fixed = true, pad = EXT,
      verts = { a.p, a.mid, a.q }, arcs = { a.path }, paint = paint, construct = construct, annotate = annotate }
  end
  return out
end

-- ends=closed, the second drawing (pattern.lua's reweave): the tiles the
-- field kept, with a hairpin along the wall between dropped and kept tiles
-- joining each band that reaches the wall to the next one along it.
local function closed_cells(env)
  local list, s = tiles(env)
  local r = s / 2
  -- The band's full width at this cell size and the bandwidth key
  -- (pattern.lua puts the key in env.opts; 1 when a caller made the
  -- env without it, as the settings' default). A meeting is drawn in
  -- the paint when two centrelines come within it.
  local bwkey = (env.opts and tonumber(env.opts.bandwidth)) or 1
  local bw = s * (WIDTH / SCALE) * bwkey
  -- Where the pairing starts, drawn from the page's seed (the same draw
  -- on every redraw pattern.lua makes while walling tiles in, so the
  -- phase holds): no page pairs its corners the same way as another,
  -- and no corner is always the odd one.
  local offset = env.rng:next() < 0.5 and 0 or 1
  local function vkey(x, y) return string.format("%.0f,%.0f", x / r, y / r) end
  local function sample(path)
    local pts, cur = {}, nil
    for _, c in ipairs(path) do
      if c[1] == "m" then
        cur = { c[2], c[3] }; pts[#pts + 1] = cur
      elseif c[1] == "c" and cur then
        local a, p1, p2, p3 = cur, { c[2], c[3] }, { c[4], c[5] }, { c[6], c[7] }
        for i = 1, 12 do
          local t, u = i / 12, 1 - i / 12
          pts[#pts + 1] = { u^3 * a[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t^3 * p3[1],
            u^3 * a[2] + 3 * u * u * t * p1[2] + 3 * u * t * t * p2[2] + t^3 * p3[2] }
        end
        cur = p3
      end
    end
    return pts
  end
  local sample_cache = {}
  local function sampled(path)
    local pts = sample_cache[path]
    if not pts then
      pts = sample(path)
      sample_cache[path] = pts
    end
    return pts
  end
  -- The wall and its hairpins for a kept set: boundary edges, loops by
  -- the right-first successor, pairs along each loop joined by a round
  -- hairpin (a circle about the corner the two ends share, radius r)
  -- on the dropped side of the wall.
  local function lay_out(kept)
    local function iskept(i, j) return kept[i .. "," .. j] ~= nil end
    local function hairpin(e1, e2)
      local A, B = { e1.mx, e1.my }, { e2.mx, e2.my }
      local cx, cy, a0, a1
      if e1.ux == e2.ux and e1.uy == e2.uy then
        cx, cy = (A[1] + B[1]) / 2, (A[2] + B[2]) / 2
        a0 = math.atan(A[2] - cy, A[1] - cx)
        a1 = a0 + pi
      else
        cx, cy = e2.ax, e2.ay
        a0 = math.atan(A[2] - cy, A[1] - cx)
        local ccw = (math.atan(B[2] - cy, B[1] - cx) - a0) % (2 * pi)
        local function dropped(sw)
          local m = a0 + sw / 2
          return not iskept(math.floor((cx + r * math.cos(m)) / s), math.floor((cy + r * math.sin(m)) / s))
        end
        local sweep = dropped(ccw) and ccw or ccw - 2 * pi
        if not dropped(ccw) and not dropped(ccw - 2 * pi) then
          error(string.format("truchet hairpin at %.0f,%.0f: neither sweep lies on the dropped side", cx, cy))
        end
        a1 = a0 + sweep
      end
      local path = { { "m", A[1], A[2] } }
      for _, seg in ipairs(K.arc(cx, cy, r, a0, a1)) do path[#path + 1] = seg end
      return path
    end
    local edges, outgoing = {}, {}
    for _, t in ipairs(list) do
      if iskept(t.i, t.j) then
        local x, y = t.x, t.y
        -- Each side the kept tile has to a tile that is not kept: a
        -- directed boundary edge, the tile on its left. Its direction
        -- is whole numbers, not a quotient of coordinates: the walk
        -- compares directions for equality, and (x + s - x) / s is not
        -- always 1.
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
    local extra, used = {}, {}
    for _, e0 in ipairs(edges) do
      if not used[e0] then
        local loop, e = {}, e0
        -- The next edge along the wall: right turn first, then left,
        -- then straight round the corner. Chosen among all edges at
        -- the vertex, not only unused ones, this successor is a
        -- permutation of the boundary edges (at a pinch point it pairs
        -- each incoming edge with one outgoing), so the loops
        -- partition the edges and every loop closes where it started.
        -- Right first is what keeps a hairpin off a kept tile at a
        -- pinch point (two kept tiles meeting at a corner): the
        -- successor then joins the two lobes' edges across a dropped
        -- diagonal tile, where the short hairpin lies on the dropped
        -- side; the left turn would pair one lobe's own two edges and
        -- send its hairpin through that lobe.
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
    return extra
  end
  -- Meetings: a hairpin whose centreline comes within the threshold
  -- of another band's without joining at a shared end. The threshold
  -- is a band width, but no more than half a tile: at bandwidths where
  -- the pattern's own arcs already lie closer than a band width
  -- (bandwidth 2.5 and up), a hairpin is held to the pattern's own
  -- spacing, not asked to keep a full band width from bands the
  -- pattern itself packs tighter: the closest two unjoined arcs of
  -- the pattern itself come is a tile's two quarter circles, whose
  -- centrelines pass 0.41 of a tile apart, so the threshold is capped
  -- at 0.4 of a tile. Only hairpins are checked: a tile's own arcs lie
  -- in their tile and meet only at their joins.
  -- A hairpin reaches at most a tile past its own (into the corner
  -- tile), so only the kept tiles within two tiles of its owner can
  -- meet it; those are the pairs checked, the rest by bounding box.
  -- Two arcs that join at an end are exempt at that end, but a meeting
  -- in their middles (a sampled point in common) still counts.
  -- Sorted deterministically by place, then by tile.
  local function meetings(extra, kept)
    local T = math.min(bw, 0.4 * s)
    local by_tile, hairpins = {}, {}
    for _, t in ipairs(list) do
      if kept[t.i .. "," .. t.j] then
        local ps = {}
        local function piece(path, hairpin)
          local pts = sampled(path)
          local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
          for _, q in ipairs(pts) do
            if q[1] < x0 then x0 = q[1] end
            if q[2] < y0 then y0 = q[2] end
            if q[1] > x1 then x1 = q[1] end
            if q[2] > y1 then y1 = q[2] end
          end
          local p = { pts = pts, tile = t, hairpin = hairpin, bb = { x0, y0, x1, y1 } }
          ps[#ps + 1] = p
          if hairpin then hairpins[#hairpins + 1] = p end
          return p
        end
        for _, a in ipairs(t.arcs) do piece(a.path, false) end
        for _, hp in ipairs(extra[t] or {}) do piece(hp, true) end
        by_tile[t.i .. "," .. t.j] = ps
      end
    end
    local function near(p, q) return math.abs(p[1] - q[1]) < 1e-6 and math.abs(p[2] - q[2]) < 1e-6 end
    local function joined(A, B)
      for _, p in ipairs({ A.pts[1], A.pts[#A.pts] }) do
        for _, q in ipairs({ B.pts[1], B.pts[#B.pts] }) do if near(p, q) then return true end end
      end
      return false
    end
    local function pt_seg2(q, a, b)
      local dx, dy = b[1] - a[1], b[2] - a[2]
      local l2 = dx * dx + dy * dy
      local t = l2 > 0 and math.max(0, math.min(1, ((q[1] - a[1]) * dx + (q[2] - a[2]) * dy) / l2)) or 0
      local px, py = a[1] + t * dx, a[2] + t * dy
      return (q[1] - px) ^ 2 + (q[2] - py) ^ 2, px, py
    end
    -- Whether segments a-b and c-d come within T, and a point between
    -- their closest points. Squared distances throughout, and a
    -- bounding-box rejection first: most segment pairs are far apart.
    local function seg_close(a, b, c, d)
      if math.max(math.min(a[1], b[1]) - math.max(c[1], d[1]), math.min(c[1], d[1]) - math.max(a[1], b[1])) > T
        or math.max(math.min(a[2], b[2]) - math.max(c[2], d[2]), math.min(c[2], d[2]) - math.max(a[2], b[2])) > T then
        return false
      end
      local T2 = T * T
      local function orient(o, p, q) return (p[1] - o[1]) * (q[2] - o[2]) - (p[2] - o[2]) * (q[1] - o[1]) end
      local o1, o2, o3, o4 = orient(c, d, a), orient(c, d, b), orient(a, b, c), orient(a, b, d)
      if ((o1 > 0 and o2 < 0) or (o1 < 0 and o2 > 0)) and ((o3 > 0 and o4 < 0) or (o3 < 0 and o4 > 0)) then
        return true, (a[1] + c[1]) / 2, (a[2] + c[2]) / 2
      end
      local best, bx, by = math.huge, 0, 0
      local function consider(dd, px, py, qx, qy)
        if dd < best then best, bx, by = dd, (px + qx) / 2, (py + qy) / 2 end
      end
      local dd, px, py = pt_seg2(a, c, d); consider(dd, px, py, a[1], a[2])
      if best <= T2 then return true, bx, by end
      dd, px, py = pt_seg2(b, c, d); consider(dd, px, py, b[1], b[2])
      if best <= T2 then return true, bx, by end
      dd, px, py = pt_seg2(c, a, b); consider(dd, px, py, c[1], c[2])
      if best <= T2 then return true, bx, by end
      dd, px, py = pt_seg2(d, a, b); consider(dd, px, py, d[1], d[2])
      return best <= T2, bx, by
    end
    local function overlaps(A, B)
      return A.bb[1] - T <= B.bb[3] and B.bb[1] - T <= A.bb[3] and A.bb[2] - T <= B.bb[4] and B.bb[2] - T <= A.bb[4]
    end
    local out, seen = {}, {}
    for _, H in ipairs(hairpins) do
      local t = H.tile
      for di = -2, 2 do
        for dj = -2, 2 do
          for _, P in ipairs(by_tile[(t.i + di) .. "," .. (t.j + dj)] or {}) do
            if P ~= H and overlaps(H, P) then
              local A, B = H, P
              if A.tile.i > B.tile.i or (A.tile.i == B.tile.i and A.tile.j > B.tile.j) then A, B = B, A end
              local key = tostring(A) .. "|" .. tostring(B)
              if not seen[key] then
                seen[key] = true
                if joined(H, P) then
                  local inP = {}
                  for j = 2, #P.pts - 1 do inP[string.format("%.1f,%.1f", P.pts[j][1], P.pts[j][2])] = true end
                  for j = 2, #H.pts - 1 do
                    local k = string.format("%.1f,%.1f", H.pts[j][1], H.pts[j][2])
                    if inP[k] then
                      out[#out + 1] = { ta = H.tile, tb = P.tile, x = H.pts[j][1], y = H.pts[j][2] }
                      break
                    end
                  end
                else
                  local hit = false
                  for i = 1, #H.pts - 1 do
                    for j = 1, #P.pts - 1 do
                      local close, mx, my = seg_close(H.pts[i], H.pts[i + 1], P.pts[j], P.pts[j + 1])
                      if close then
                        out[#out + 1] = { ta = H.tile, tb = P.tile, x = mx, y = my }
                        hit = true
                        break
                      end
                    end
                    if hit then break end
                  end
                end
              end
            end
          end
        end
      end
    end
    table.sort(out, function(a, b)
      local ax, ay = math.floor(a.x * 10), math.floor(a.y * 10)
      local bx2, by2 = math.floor(b.x * 10), math.floor(b.y * 10)
      if ax ~= bx2 then return ax < bx2 end
      if ay ~= by2 then return ay < by2 end
      if a.ta.i ~= b.ta.i then return a.ta.i < b.ta.i end
      if a.ta.j ~= b.ta.j then return a.ta.j < b.ta.j end
      if a.tb.i ~= b.tb.i then return a.tb.i < b.tb.i end
      return a.tb.j < b.tb.j
    end)
    -- One meeting per tile pair: the lowest by place stands for both.
    local dedup, seenpair = {}, {}
    for _, m in ipairs(out) do
      local k = m.ta.i .. "," .. m.ta.j .. "|" .. m.tb.i .. "," .. m.tb.j
      local k2 = m.tb.i .. "," .. m.tb.j .. "|" .. m.ta.i .. "," .. m.ta.j
      if not seenpair[k] and not seenpair[k2] then
        seenpair[k] = true
        dedup[#dedup + 1] = m
      end
    end
    return dedup
  end
  local kept = {}
  for _, t in ipairs(list) do
    if not env.blocked(t.x + r, t.y + r) then kept[t.i .. "," .. t.j] = t end
  end
  -- Meetings are taken away by dropping a tile, never by bending a
  -- band: the first meeting (by place) gives its two tiles as
  -- candidates, each is tried dropped and the one leaving fewer
  -- meetings stands (the earlier tile by place wins a tie), then the
  -- walls are laid again. Every pass drops one tile, so the kept set
  -- only ever shrinks and the passes end; a tile dropped here was
  -- already a gap the hairpins reached into, and what replaces its
  -- arcs reaches no closer to the text or the paper's edge than that
  -- gap already allowed (pattern.lua walls tiles in against its gaps
  -- on every redraw in any case).
  local extra = lay_out(kept)
  for _ = 1, #list do
    local ms = meetings(extra, kept)
    if #ms == 0 then break end
    local m = ms[1]
    local cands = { m.ta }
    if m.tb ~= m.ta then cands[#cands + 1] = m.tb end
    table.sort(cands, function(a, b) return a.i < b.i or (a.i == b.i and a.j < b.j) end)
    local best, bestn = cands[1], math.huge
    for _, c in ipairs(cands) do
      local trial = {}
      for k, t in pairs(kept) do if t ~= c then trial[k] = t end end
      local ok, tms = pcall(function() return meetings(lay_out(trial), trial) end)
      local n = ok and #tms or math.huge
      if n < bestn then best, bestn = c, n end
    end
    kept[best.i .. "," .. best.j] = nil
    extra = lay_out(kept)
  end
  local out = {}
  for _, t in ipairs(list) do
    if kept[t.i .. "," .. t.j] then
      local arcs = { t.arcs[1].path, t.arcs[2].path }
      for _, hp in ipairs(extra[t] or {}) do arcs[#arcs + 1] = hp end
      -- A tile with a hairpin on it reaches half a tile past the wall,
      -- its arc's control points a little further (a quarter-turn
      -- cubic's control point stands 1.14 radii out): its pad says so
      -- to the judge (see the header). Measuring the hairpins as
      -- footprint shapes instead of this pad was tried (ORDER #7
      -- point 6): it gains one cell in one of twenty thin-field cases
      -- and none under outer=margin, the binding reach being the
      -- hairpin's own, so the pad stays.
      out[#out + 1] = tile_cell(t, s, arcs, extra[t] and r * 1.15 or EXT)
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
      out[#out + 1] = tile_cell(t, s, { t.arcs[1].path, t.arcs[2].path }, EXT)
    end
    return out
  end,
}
