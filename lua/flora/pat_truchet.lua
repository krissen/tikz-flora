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
--         arcs or hairpins within the meeting threshold -- a band
--         width, at most 0.4 of a tile -- of another band) is
--         dropped and the wall laid again, until no two bands meet;
--         the bands keep their round form throughout.

local K = require("flora.pat_kit")
local Meetings = require("flora.pat_truchet_meetings")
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
-- contour's end pixel outright. At a free end the core ends with the
-- contour, so nothing sticks out past it. A joint carries the core
-- past at all only when every cell at it is painted in place: a cell
-- the touches turn or move (deviant, stray; pattern.lua hands
-- annotate which cells those are) has its ends elsewhere, so both
-- sides end at the contour there. Only the cell painted last
-- at a joint carries the core past it, in the paint loop's order
-- (the order the cells' paint reaches the page): that cell's core
-- covers both contour ends at the joint when it paints. In a grow
-- frame it carries the core past only when the neighbour has painted
-- by then too (its painted time with the same +0.04 the painting
-- itself uses), so no core reaches into a neighbour that is not
-- there yet, whatever the cells' birth times. (A joint within one
-- cell -- a hairpin meeting its own tile's arc -- is painted at
-- once, so that cell is its own last.) When the paint order and the
-- painted times disagree at a joint, the stream-last cell cannot
-- carry the full reach in a progression part (painted once, scaled
-- in its window, before its neighbour's part begins): it carries
-- only enough past its contour's end to cover that end's pixel
-- (CORE_EXT_LATE), so the finished joint is clean and the most a
-- growing part can show early is that much of core past the contour
-- tip, under a pixel at 400 dpi.
-- `annotate` (called by pattern.lua with the drawing's kept cells,
-- pattern.lua's paint loop) marks which ends carry the core past
-- their joint, and paint reads the marks in c.core_ext.
local CORE_EXT = 0.8
-- The reach past a joint when the paint order and the painted times
-- disagree there (see above): past the contour's own EXT end by
-- enough to cover its end pixel outright, no more.
local CORE_EXT_LATE = 0.5
local annotate_cache = {}
local function annotate(c, kept, grow, inplace)
  if annotate_cache.kept ~= kept or annotate_cache.grow ~= grow then
    local pts = {}
    for ki, k in ipairs(kept) do
      local ip = not inplace or inplace(k)
      for ai, p in ipairs(k.cell.arcs or {}) do
        local f, l = p[1], p[#p]
        pts[#pts + 1] = { { f[2], f[3] }, k.cell, ai, 1, k.painted or k.birth or 0, ki, ip }
        pts[#pts + 1] = { { l[#l - 1], l[#l] }, k.cell, ai, 2, k.painted or k.birth or 0, ki, ip }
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
    -- Per joint cluster: how many ends meet there, the last cell in
    -- the paint loop's order among them, and the latest painted time
    -- among them (the moment the last of them is painted in a grow
    -- frame, with the painting's own +0.04).
    local counts, last, lastpainted, allin, by_cell = {}, {}, {}, {}, {}
    for i, e in ipairs(pts) do
      local r = root(i)
      counts[r] = (counts[r] or 0) + 1
      e[8] = r
      if not last[r] or e[6] > last[r] then last[r] = e[6] end
      if not lastpainted[r] or e[5] > lastpainted[r] then lastpainted[r] = e[5] end
      if allin[r] == nil then allin[r] = e[7] else allin[r] = allin[r] and e[7] end
    end
    for _, e in ipairs(pts) do
      local m = by_cell[e[2]]
      if not m then m = {}; by_cell[e[2]] = m end
      local present = not grow or lastpainted[e[8]] + 0.04 <= grow
      if counts[e[8]] >= 2 and e[6] == last[e[8]] and present and allin[e[8]] then
        m[e[3] .. ":" .. e[4]] = e[5] >= lastpainted[e[8]] and CORE_EXT or CORE_EXT_LATE
      end
    end
    annotate_cache = { kept = kept, grow = grow, by_cell = by_cell }
  end
  local m = annotate_cache.by_cell[c]
  if m then
    c.core_ext = {}
    for ai = 1, #(c.arcs or {}) do
      c.core_ext[ai] = {
        m[ai .. ":1"] or EXT,
        m[ai .. ":2"] or EXT,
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
  -- Painted through a projection (turned or moved by the touches):
  -- the cell's ends are not at the joints annotate marked, so its
  -- core ends with its contour however the marks fell. (Annotate
  -- already frees the neighbours' ends at such a joint.)
  local projected = pt.projection ~= nil
  for i, p in ipairs(c.arcs) do
    contour[i] = extend_one(p, EXT, EXT)
    local ce = not projected and c.core_ext and c.core_ext[i]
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

-- The tiles over env's box, as today: one draw a tile, i then j. The
-- field's first drawing and its closed redraw (same box, same forked
-- stream) would build the identical list twice, so the last list is
-- kept and reused when box, size and stream state all match; the
-- stream is still advanced by the same draws. Only a room-less env
-- (pattern.lua's band strips, which shift the cells' paths in place
-- afterwards) always rebuilds: a shifted path must never be reused.
local tiles_cache = {}
local function tiles(env)
  local s, r = env.size, env.size / 2
  local rng = env.rng
  local cacheable = env.room ~= nil and rng ~= nil and rng.s ~= nil
  if cacheable and tiles_cache.x0 == env.x0 and tiles_cache.y0 == env.y0
    and tiles_cache.x1 == env.x1 and tiles_cache.y1 == env.y1
    and tiles_cache.size == s and tiles_cache.state == rng.s then
    for _ = 1, #tiles_cache.list do rng:next() end
    return tiles_cache.list, s
  end
  local state = cacheable and rng.s or nil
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
  if cacheable then
    tiles_cache = { x0 = env.x0, y0 = env.y0, x1 = env.x1, y1 = env.y1, size = s, state = state, list = list }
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
  if #list == 0 then return {} end
  -- Grid index by list position (the tiles are a rectangle, i then j),
  -- each tile's four sides as records shared by every layout below.
  -- tiles() lays a full rectangle, i then j: the ends are its bounds.
  local imin, jmin = list[1].i, list[1].j
  local imax, jmax = list[#list].i, list[#list].j
  local nj = jmax - jmin + 1
  local function tile_at(i, j)
    if i < imin or i > imax or j < jmin or j > jmax then return nil end
    return list[(i - imin) * nj + (j - jmin) + 1]
  end
  local function kept_at(i, j, arr)
    local t = tile_at(i, j)
    return t ~= nil and arr[t.idx] or false
  end
  local next_side_id = 0
  local function side_record(t, ni, nj2, ax, ay, bx, by, ux, uy, vax, vay, vbx, vby)
    next_side_id = next_side_id + 1
    local nidx = 0
    if ni >= imin and ni <= imax and nj2 >= jmin and nj2 <= jmax then
      nidx = (ni - imin) * nj + (nj2 - jmin) + 1
    end
    return { id = next_side_id, tile = t, nidx = nidx,
      ax = ax, ay = ay, bx = bx, by = by, mx = (ax + bx) / 2, my = (ay + by) / 2,
      ux = ux, uy = uy, vax = vax, vay = vay, vbx = vbx, vby = vby }
  end
  -- Sides in the order the wall walk has always read them.
  for idx, t in ipairs(list) do
    t.idx = idx
    local x, y = t.x, t.y
    t.sides = {
      side_record(t, t.i, t.j - 1, x, y, x + s, y, 1, 0, 2 * t.i, 2 * t.j, 2 * t.i + 2, 2 * t.j),
      side_record(t, t.i + 1, t.j, x + s, y, x + s, y + s, 0, 1, 2 * t.i + 2, 2 * t.j, 2 * t.i + 2, 2 * t.j + 2),
      side_record(t, t.i, t.j + 1, x + s, y + s, x, y + s, -1, 0, 2 * t.i + 2, 2 * t.j + 2, 2 * t.i, 2 * t.j + 2),
      side_record(t, t.i - 1, t.j, x, y + s, x, y, 0, -1, 2 * t.i, 2 * t.j + 2, 2 * t.i, 2 * t.j),
    }
  end
  -- Meeting threshold: a band width, capped at 0.4 of a tile, the
  -- pattern's own closest unjoined spacing (its two quarter circles in
  -- a tile pass 0.41 of a tile apart), so at bandwidths of 2.5 and up
  -- a hairpin is held to the pattern's spacing, not a full band width.
  local meet = Meetings.new({ T = math.min(bw, 0.4 * s), tile_at = tile_at })
  -- The wall and its hairpins for a kept set: boundary edges, loops by
  -- the right-first successor, pairs along each loop joined by a round
  -- hairpin (a circle about the corner the two ends share, radius r)
  -- on the dropped side of the wall. A hairpin depends only on its two
  -- edges and, at a corner, on which sweep lies dropped, so paths are
  -- cached by that across layouts: an unchanged pairing is the same
  -- table, which the dropping loop reads as unchanged.
  local hairpin_cache = {}
  local id_space = next_side_id + 1
  -- The boundary edges for a kept set, in side-id order (the order the
  -- loops below always read). A trial drop changes only the dropped
  -- tile's own edges and its kept neighbours' sides toward it, so the
  -- next edge list is the current one with those swapped, merged back
  -- into the same order.
  local function boundary_edges(arr)
    local edges = {}
    for _, t in ipairs(list) do
      if arr[t.idx] then
        for si = 1, 4 do
          local e = t.sides[si]
          if e.nidx == 0 or not arr[e.nidx] then edges[#edges + 1] = e end
        end
      end
    end
    return edges
  end
  local function edges_after_drop(cur_edges, candidate, arr)
    local added = {}
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nt = tile_at(candidate.i + d[1], candidate.j + d[2])
      if nt and arr[nt.idx] then
        for si = 1, 4 do
          if nt.sides[si].nidx == candidate.idx then added[#added + 1] = nt.sides[si]; break end
        end
      end
    end
    table.sort(added, function(a, b) return a.id < b.id end)
    local out, ai = {}, 1
    for _, e in ipairs(cur_edges) do
      if e.tile ~= candidate then
        while added[ai] and added[ai].id < e.id do
          out[#out + 1] = added[ai]; ai = ai + 1
        end
        out[#out + 1] = e
      end
    end
    while added[ai] do out[#out + 1] = added[ai]; ai = ai + 1 end
    return out
  end
  local function lay_out(arr, edges)
    Meetings.counters.layouts = Meetings.counters.layouts + 1
    local function hairpin(e1, e2)
      local ax1, ay1, ax2, ay2 = e1.mx, e1.my, e2.mx, e2.my
      local cx, cy, a0, a1, bit
      if e1.ux == e2.ux and e1.uy == e2.uy then
        cx, cy = (ax1 + ax2) / 2, (ay1 + ay2) / 2
        a0 = math.atan(ay1 - cy, ax1 - cx)
        a1 = a0 + pi
        bit = 0
      else
        cx, cy = e2.ax, e2.ay
        a0 = math.atan(ay1 - cy, ax1 - cx)
        local ccw = (math.atan(ay2 - cy, ax2 - cx) - a0) % (2 * pi)
        local function dropped(sw)
          local m = a0 + sw / 2
          return not kept_at(math.floor((cx + r * math.cos(m)) / s),
            math.floor((cy + r * math.sin(m)) / s), arr)
        end
        local dc = dropped(ccw)
        if not dc and not dropped(ccw - 2 * pi) then
          error(string.format("truchet hairpin at %.0f,%.0f: neither sweep lies on the dropped side", cx, cy))
        end
        a1 = a0 + (dc and ccw or ccw - 2 * pi)
        bit = dc and 0 or 1
      end
      local key = (e1.id * id_space + e2.id) * 2 + bit
      local path = hairpin_cache[key]
      if not path then
        path = { { "m", ax1, ay1 } }
        for _, seg in ipairs(K.arc(cx, cy, r, a0, a1)) do path[#path + 1] = seg end
        hairpin_cache[key] = path
      end
      return path
    end
    local outgoing = {}
    for _, e in ipairs(edges) do
      local byx = outgoing[e.vax]
      if not byx then byx = {}; outgoing[e.vax] = byx end
      local lst = byx[e.vay]
      if not lst then lst = {}; byx[e.vay] = lst end
      lst[#lst + 1] = e
    end
    local extra, used = {}, {}
    for _, e0 in ipairs(edges) do
      if not used[e0] then
        local loop, e = {}, e0
        -- The next edge along the wall: right turn first, then left,
        -- then straight. Among all edges at the vertex this successor
        -- is a permutation (at a pinch point it pairs each incoming
        -- edge with one outgoing), so the loops partition the edges.
        -- Right first keeps a hairpin off a kept tile at a pinch
        -- point: the successor then joins the two lobes' edges across
        -- a dropped diagonal tile, where the short hairpin lies on
        -- the dropped side; the left turn would send its hairpin
        -- through one lobe.
        while e do
          used[e] = true
          loop[#loop + 1] = e
          if #loop > #edges then break end
          local byx = outgoing[e.vbx]
          local outs = byx and byx[e.vby]
          local nxt
          if outs then
            for pi2 = 1, 4 do
              local px, py
              if pi2 == 1 then px, py = e.uy, -e.ux
              elseif pi2 == 2 then px, py = -e.uy, e.ux
              elseif pi2 == 3 then px, py = e.ux, e.uy
              else px, py = -e.ux, -e.uy end
              for _, o in ipairs(outs) do
                if o.ux == px and o.uy == py then nxt = o; break end
              end
              if nxt then break end
            end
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
  local kept = {}
  for _, t in ipairs(list) do kept[t.idx] = not env.blocked(t.x + r, t.y + r) end
  local cur_edges = boundary_edges(kept)
  local extra = lay_out(kept, cur_edges)
  -- While the field is only being walled in (p.walls_first) none are
  -- sought, and no tile is dropped. The walls nearly always come out the
  -- same; walls and drops bear on each other, so now and then a single
  -- tile ends up otherwise, with no band left loose.
  local ms = env.walling and {} or Meetings.all(meet, list, kept, extra)
  -- The meetings by tile pair: the dropping loop keeps this map, not
  -- just the sorted list, so a trial drop can be scored by the pairs it
  -- touches alone.
  local N = #list
  local function pkey(ta, tb)
    local lo, hi = ta.idx, tb.idx
    if lo > hi then lo, hi = hi, lo end
    return lo * (N + 1) + hi
  end
  local pair_best, pair_count = {}, #ms
  for _, m in ipairs(ms) do pair_best[pkey(m.ta, m.tb)] = m end
  local function rebuild_pairs()
    pair_best, pair_count = {}, #ms
    for _, m in ipairs(ms) do pair_best[pkey(m.ta, m.tb)] = m end
  end
  -- A trial drop, scored without a whole-field search: laying the wall
  -- out again says which tiles' hairpins changed (the candidate's arcs
  -- go with it); a meeting pair can change only if a changed tile is
  -- one of its two tiles, so the trial's count is the current count
  -- less the touched pairs that met, plus the touched pairs that meet
  -- under the trial. Untouched pairs keep their pieces, hence their
  -- entries, exactly. The winner's touched entries then become the new
  -- map, by the same argument.
  local function trial_info(candidate, trial_kept)
    local trial_edges = edges_after_drop(cur_edges, candidate, kept)
    local trial_extra = lay_out(trial_kept, trial_edges)
    local changed, changedset = { candidate }, { [candidate.idx] = candidate }
    local function mark(t)
      if not changedset[t.idx] then changedset[t.idx] = t; changed[#changed + 1] = t end
    end
    local compared = {}
    local function compare_tile(t)
      if compared[t.idx] then return end
      compared[t.idx] = true
      local A, B = extra[t], trial_extra[t]
      if A == B then return end
      if A and B and #A == #B then
        local same = true
        for i = 1, #A do
          if A[i] ~= B[i] then same = false; break end
        end
        if same then return end
      end
      mark(t)
    end
    for t in pairs(extra) do compare_tile(t) end
    for t in pairs(trial_extra) do compare_tile(t) end
    local affected = {}
    for _, X in ipairs(changed) do
      for di = -2, 2 do
        for dj = -2, 2 do
          local Y = tile_at(X.i + di, X.j + dj)
          if Y and ((kept[X.idx] and kept[Y.idx]) or (trial_kept[X.idx] and trial_kept[Y.idx])) then
            local lo, hi = X, Y
            if lo.idx > hi.idx then lo, hi = hi, lo end
            local k = lo.idx * (N + 1) + hi.idx
            if not affected[k] then affected[k] = { a = lo, b = hi } end
          end
        end
      end
    end
    local pieces_cache = {}
    local function pieces_of(t)
      local ps = pieces_cache[t]
      if not ps then ps = Meetings.pieces(meet, trial_extra, t); pieces_cache[t] = ps end
      return ps
    end
    local cur_n, trial_n = 0, 0
    for k, aff in pairs(affected) do
      if pair_best[k] then cur_n = cur_n + 1 end
      local best = nil
      if trial_kept[aff.a.idx] and trial_kept[aff.b.idx] then
        local entries = Meetings.pair_entries(meet, trial_extra, aff.a, aff.b, pieces_of)
        if #entries > 0 then trial_n = trial_n + 1; best = Meetings.best(entries) end
      end
      aff.best = best
    end
    return { kept = trial_kept, extra = trial_extra, edges = trial_edges,
      count = pair_count - cur_n + trial_n, affected = affected }
  end
  -- Meetings are taken away by dropping a tile, never by bending a
  -- band: the first meeting (by place) gives its two tiles as
  -- candidates, each is tried dropped and the one leaving fewer
  -- meetings stands (the earlier tile by place wins a tie). Every pass
  -- drops one tile, so the passes end; a tile dropped here was already
  -- a gap the hairpins reached into, and what replaces its arcs reaches
  -- no closer to the text or the paper's edge than that gap allowed.
  for _ = 1, N do
    if #ms == 0 then break end
    local m = ms[1]
    local cands = { m.ta }
    if m.tb ~= m.ta then cands[#cands + 1] = m.tb end
    table.sort(cands, function(a, b) return a.i < b.i or (a.i == b.i and a.j < b.j) end)
    local bestn, bestinfo = math.huge, nil
    for _, c in ipairs(cands) do
      local trial_kept = {}
      table.move(kept, 1, N, 1, trial_kept)
      trial_kept[c.idx] = false
      local ok, info = pcall(function() return trial_info(c, trial_kept) end)
      local n = ok and info.count or math.huge
      if n < bestn then bestn, bestinfo = n, ok and info or nil end
    end
    if not bestinfo then
      -- Every trial failed laying its wall out: drop the first
      -- candidate and let the layout raise its error here, as before.
      cur_edges = edges_after_drop(cur_edges, cands[1], kept)
      kept[cands[1].idx] = false
      extra = lay_out(kept, cur_edges)
      ms = Meetings.all(meet, list, kept, extra)
      rebuild_pairs()
    else
      kept = bestinfo.kept
      extra = bestinfo.extra
      cur_edges = bestinfo.edges
      for k, aff in pairs(bestinfo.affected) do
        if aff.best then pair_best[k] = aff.best else pair_best[k] = nil end
      end
      pair_count = bestinfo.count
      ms = {}
      for _, e in pairs(pair_best) do ms[#ms + 1] = e end
      Meetings.sorted(ms)
    end
  end
  local out = {}
  for _, t in ipairs(list) do
    if kept[t.idx] then
      local arcs = { t.arcs[1].path, t.arcs[2].path }
      for _, hp in ipairs(extra[t] or {}) do arcs[#arcs + 1] = hp end
      -- A tile with a hairpin on it reaches half a tile past the wall,
      -- its arc's control points a little further (a quarter-turn
      -- cubic's control point stands 1.14 radii out): its pad says so
      -- to the judge (see the header). Measuring the hairpins as
      -- footprint shapes instead of this pad was tried and measured:
      -- it gains one cell in one of twenty thin-field cases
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
  reweave = true, ends = "closed", walls_first = true,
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
