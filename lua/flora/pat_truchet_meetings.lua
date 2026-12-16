-- Truchet's hairpin meetings: where a hairpin's centreline comes within
-- the threshold T of another band's without joining it at an end.
-- Split out of pat_truchet.lua (closed_cells) so the wall laying and the
-- dropping loop there stay readable; this module owns the distance
-- search alone.
--
-- A piece is one arc or hairpin sampled as a polyline (12 points per
-- cubic, as ever). Pieces are built once per path and weakly cached by
-- the path table in the context, so a redraw or a trial drop reuses
-- them instead of resampling. Segment boxes live in flat arrays beside
-- the points: the search's inner loop reads numbers, not point tables.
--
-- `all` is the whole-field search pat_truchet drops tiles by, unchanged
-- in what it finds. `pair_entries` is the same search restricted to one
-- pair of tiles, for the trial drops: a drop changes only the changed
-- tiles' pieces, so only pairs involving them can change their answer.

local K = require("flora.pat_kit")

local M = {}

-- Counts a test can hold the search to without a wall clock: segment
-- pairs examined, whole-field searches, tile pairs searched locally,
-- and wall layouts (pat_truchet increments the last). Reset by assigning
-- 0 to the fields; the pattern page tests do.
M.counters = { segment_tests = 0, full_searches = 0, pair_searches = 0, layouts = 0 }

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

-- ctx.tile_at(i, j) is the tile at grid position i, j (nil off the
-- field); ctx.T is the meeting threshold.
function M.new(opts)
  return { T = opts.T, tile_at = opts.tile_at,
    cache = setmetatable({}, { __mode = "k" }), next_id = 0 }
end

-- The piece for a path: sampled points, their segment boxes (stride 8:
-- x1 y1 x2 y2 minx maxx miny maxy) and the middle points keyed as the
-- joined-arcs check reads them. A path belongs to one tile and one kind
-- (a tile's own arc, or a hairpin on its owner tile), so the piece
-- carries both.
local function piece(ctx, path, tile, hairpin)
  local p = ctx.cache[path]
  if p then return p end
  -- Points, segment boxes and the middle-point set are built lazily by
  -- ensure_pts/ensure_seg below: a piece no hairpin's box reaches, or
  -- one only ever joined at an end, never pays for the parts it needs
  -- never.
  ctx.next_id = ctx.next_id + 1
  p = { id = ctx.next_id, tile = tile, hairpin = hairpin, path = path }
  ctx.cache[path] = p
  return p
end

local function ensure_pts(p)
  if p.pts then return end
  local pts = sample(p.path)
  local bb = { math.huge, math.huge, -math.huge, -math.huge }
  for _, q in ipairs(pts) do
    if q[1] < bb[1] then bb[1] = q[1] end
    if q[2] < bb[2] then bb[2] = q[2] end
    if q[1] > bb[3] then bb[3] = q[1] end
    if q[2] > bb[4] then bb[4] = q[2] end
  end
  p.pts, p.bb, p.first, p.last = pts, bb, pts[1], pts[#pts]
end

local function ensure_seg(p)
  if p.seg then return p.seg end
  ensure_pts(p)
  local pts, seg = p.pts, {}
  for i = 2, #pts do
    local a, q = pts[i - 1], pts[i]
    local b = (i - 2) * 8
    seg[b + 1] = a[1]; seg[b + 2] = a[2]; seg[b + 3] = q[1]; seg[b + 4] = q[2]
    seg[b + 5] = math.min(a[1], q[1]); seg[b + 6] = math.max(a[1], q[1])
    seg[b + 7] = math.min(a[2], q[2]); seg[b + 8] = math.max(a[2], q[2])
  end
  p.seg = seg
  return seg
end

-- A tile's pieces in drawing order: its two arcs, then its hairpins.
function M.pieces(ctx, extra, tile)
  local out = {}
  for _, a in ipairs(tile.arcs) do out[#out + 1] = piece(ctx, a.path, tile, false) end
  for _, hp in ipairs(extra[tile] or {}) do out[#out + 1] = piece(ctx, hp, tile, true) end
  return out
end

local function overlaps(H, P, T)
  ensure_pts(H); ensure_pts(P)
  return H.bb[1] - T <= P.bb[3] and P.bb[1] - T <= H.bb[3]
    and H.bb[2] - T <= P.bb[4] and P.bb[2] - T <= H.bb[4]
end

local function joined(H, P)
  ensure_pts(H); ensure_pts(P)
  local function near(p, q) return math.abs(p[1] - q[1]) < 1e-6 and math.abs(p[2] - q[2]) < 1e-6 end
  for _, p in ipairs({ H.first, H.last }) do
    for _, q in ipairs({ P.first, P.last }) do
      if near(p, q) then return true end
    end
  end
  return false
end

local function pt_seg2(qx, qy, ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  local l2 = dx * dx + dy * dy
  local t = l2 > 0 and math.max(0, math.min(1, ((qx - ax) * dx + (qy - ay) * dy) / l2)) or 0
  local px, py = ax + t * dx, ay + t * dy
  return (qx - px) ^ 2 + (qy - py) ^ 2, px, py
end

-- Whether segments a-b and c-d come within T, and a point between their
-- closest points (the crossing midpoint if they cross). The caller has
-- already rejected segment pairs whose boxes are more than T apart.
local function seg_close(ax, ay, bx, by, cx, cy, dx, dy, T)
  local function orient(ox, oy, px, py, qx, qy)
    return (px - ox) * (qy - oy) - (py - oy) * (qx - ox)
  end
  local o1, o2 = orient(cx, cy, dx, dy, ax, ay), orient(cx, cy, dx, dy, bx, by)
  local o3, o4 = orient(ax, ay, bx, by, cx, cy), orient(ax, ay, bx, by, dx, dy)
  if ((o1 > 0 and o2 < 0) or (o1 < 0 and o2 > 0)) and ((o3 > 0 and o4 < 0) or (o3 < 0 and o4 > 0)) then
    return true, (ax + cx) / 2, (ay + cy) / 2
  end
  local T2 = T * T
  local dd, px, py = pt_seg2(ax, ay, cx, cy, dx, dy)
  if dd <= T2 then return true, (px + ax) / 2, (py + ay) / 2 end
  dd, px, py = pt_seg2(bx, by, cx, cy, dx, dy)
  if dd <= T2 then return true, (px + bx) / 2, (py + by) / 2 end
  dd, px, py = pt_seg2(cx, cy, ax, ay, bx, by)
  if dd <= T2 then return true, (px + cx) / 2, (py + cy) / 2 end
  dd, px, py = pt_seg2(dx, dy, ax, ay, bx, by)
  return dd <= T2, (px + dx) / 2, (py + dy) / 2
end

-- The meeting entry for one ordered pair (hairpin H, piece P), or nil.
-- Joined arcs (a shared end) meet only in their middles: a sampled
-- point in common. Unjoined arcs meet at the first segment pair within
-- T, in H's segment order then P's.
local function entry(H, P, T)
  local ta, tb = H.tile, P.tile
  if joined(H, P) then
    -- A sampled point in common, matched by nearness at joined()'s own
    -- tolerance (K.nearset): the two samplings of one arc agree to
    -- rounding noise, where a printed "%.1f" key could still split them
    -- at a boundary (or at "-0.0"); distinct sampled points stand far
    -- past 1e-6 pt apart.
    local mid = P.mid
    if not mid then
      mid = K.nearset(1e-6)
      for j = 2, #P.pts - 1 do mid:add(P.pts[j][1], P.pts[j][2], true) end
      P.mid = mid
    end
    for j = 2, #H.pts - 1 do
      local q = H.pts[j]
      if mid:find(q[1], q[2]) then
        return { ta = ta, tb = tb, x = q[1], y = q[2] }
      end
    end
    return nil
  end
  local hs, ps = ensure_seg(H), ensure_seg(P)
  local nh, np = #H.pts - 1, #P.pts - 1
  local tested = 0
  local found
  for i = 1, nh do
    local b = (i - 1) * 8
    local ax, ay, bx, by = hs[b + 1], hs[b + 2], hs[b + 3], hs[b + 4]
    local hminx, hmaxx, hminy, hmaxy = hs[b + 5], hs[b + 6], hs[b + 7], hs[b + 8]
    for j = 1, np do
      local c = (j - 1) * 8
      tested = tested + 1
      if hminx - ps[c + 6] <= T and ps[c + 5] - hmaxx <= T
        and hminy - ps[c + 8] <= T and ps[c + 7] - hmaxy <= T then
        local close, mx, my = seg_close(ax, ay, bx, by, ps[c + 1], ps[c + 2], ps[c + 3], ps[c + 4], T)
        if close then
          found = { ta = ta, tb = tb, x = mx, y = my }
          break
        end
      end
    end
    if found then break end
  end
  M.counters.segment_tests = M.counters.segment_tests + tested
  return found
end

-- Meeting order: by place (to a tenth of a point), then by tile.
local function less(a, b)
  local ax, ay = math.floor(a.x * 10), math.floor(a.y * 10)
  local bx, by = math.floor(b.x * 10), math.floor(b.y * 10)
  if ax ~= bx then return ax < bx end
  if ay ~= by then return ay < by end
  if a.ta.i ~= b.ta.i then return a.ta.i < b.ta.i end
  if a.ta.j ~= b.ta.j then return a.ta.j < b.ta.j end
  if a.tb.i ~= b.tb.i then return a.tb.i < b.tb.i end
  return a.tb.j < b.tb.j
end

-- The entries sorted, one per tile pair (the first by place stands for
-- both tiles): the dropping loop's list.
local function sort_dedup(out)
  table.sort(out, less)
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

function M.sorted(list)
  table.sort(list, less)
  return list
end

-- The first entry by the meeting order (the earliest generated stands
-- a tie, as in the sorted list's per-pair winner for drop purposes).
function M.best(entries)
  local best = entries[1]
  for i = 2, #entries do
    if less(entries[i], best) then best = entries[i] end
  end
  return best
end

-- Every meeting in the field, sorted and deduped. Only hairpins are
-- checked (a tile's own arcs lie in their tile and meet only at their
-- joins), and only against the kept tiles within two tiles of the
-- hairpin's owner: a hairpin reaches at most a tile past its own,
-- into the corner tile, so nothing farther can meet it. Pieces are
-- built only for tiles a hairpin actually neighbours.
function M.all(ctx, tiles, kept, extra)
  M.counters.full_searches = M.counters.full_searches + 1
  local T = ctx.T
  local by_tile = {}
  local function pieces_of(t)
    local ps = by_tile[t]
    if not ps then
      ps = M.pieces(ctx, extra, t)
      by_tile[t] = ps
    end
    return ps
  end
  local hairpins = {}
  for _, t in ipairs(tiles) do
    if kept[t.idx] then
      for _, hp in ipairs(extra[t] or {}) do hairpins[#hairpins + 1] = piece(ctx, hp, t, true) end
    end
  end
  local out, seen = {}, {}
  local function seen_pair(A, B)
    local row = seen[A.id]
    if not row then row = {}; seen[A.id] = row end
    if row[B.id] then return true end
    row[B.id] = true
    return false
  end
  for _, H in ipairs(hairpins) do
    local t = H.tile
    for di = -2, 2 do
      for dj = -2, 2 do
        local nt = ctx.tile_at(t.i + di, t.j + dj)
        if nt and kept[nt.idx] then
          for _, P in ipairs(pieces_of(nt)) do
            if P ~= H and overlaps(H, P, T) then
              local A, B = H, P
              if A.tile.i > B.tile.i or (A.tile.i == B.tile.i and A.tile.j > B.tile.j) then A, B = B, A end
              if not seen_pair(A, B) then
                local e = entry(H, P, T)
                if e then out[#out + 1] = e end
              end
            end
          end
        end
      end
    end
  end
  return sort_dedup(out)
end

-- The meeting entries for one unordered tile pair, as `all` generates
-- them for that pair: a piece pair is generated from its hairpin side
-- (from the earlier tile's hairpins when both sides are hairpins, so
-- the pair is generated once; on one tile, from each hairpin in turn).
-- pieces_of, when given, supplies a tile's pieces (a trial's cache).
function M.pair_entries(ctx, extra, A, B, pieces_of)
  M.counters.pair_searches = M.counters.pair_searches + 1
  local T = ctx.T
  if A.idx > B.idx then A, B = B, A end
  local function all_pieces(t)
    if pieces_of then return pieces_of(t) end
    return M.pieces(ctx, extra, t)
  end
  local out = {}
  local function consider(X, Y)
    for _, H in ipairs(all_pieces(X)) do
      if H.hairpin then
        for _, P in ipairs(all_pieces(Y)) do
          if P ~= H and not (P.hairpin and Y.idx < X.idx) and overlaps(H, P, T) then
            local e = entry(H, P, T)
            if e then out[#out + 1] = e end
          end
        end
      end
    end
  end
  consider(A, B)
  if B ~= A then consider(B, A) end
  return out
end

return M
