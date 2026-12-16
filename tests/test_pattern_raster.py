"""Painted-pixel checks for pattern bands: texlua, pdftoppm and Pillow required.

Run python3 tests/test_pattern_raster.py from the repository root.

Truchet's joints: a band continues from cell to cell, and at every
joint the painted band must run through -- along its centreline the
core colour, along the contour's middle the band colour, in both
directions across the joint, at 100 and 400 dpi, on light and dark
backdrops. The Lua below renders the pages and prints the joints
(shared arc ends between cells, with the band's direction there) and
the colours as painted; this file samples the rasters along them.

Herogilding: every hero's page rendered with herogilding on differs
in pixels from the same page with it off.
"""

import sys
import tempfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'tools'))
import toolproc

LUA = r"""
package.path = './lua/?.lua;' .. package.path
require('flora.tune').gilt_dpi = 100
local Compose = require('flora.compose')
local Paint = require('flora.paint')
local Pdf = require('flora.pdfout')
local Settings = require('flora.settings')
local Pattern = require('flora.pattern')
local Patterns = require('flora.patterns')
local Color = require('flora.color')
local prefix = arg[1]

local function render(name, spec, line)
  Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse(line)), spec)
  Paint.reset_resources()
  local pt = Compose.page(spec)
  Pdf.write(prefix .. '-' .. name .. '.pdf', pt, spec.width, spec.height)
  return pt, spec
end

local function sample_pts(p)
  local o, cur = {}, nil
  for _, c in ipairs(p) do
    if c[1] == 'm' then
      cur = { c[2], c[3] }
      o[#o + 1] = cur
    elseif c[1] == 'c' and cur then
      local a, p1, p2, p3 = cur, { c[2], c[3] }, { c[4], c[5] }, { c[6], c[7] }
      for i = 1, 12 do
        local t, u = i / 12, 1 - i / 12
        o[#o + 1] = { u^3 * a[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t^3 * p3[1],
          u^3 * a[2] + 3 * u * u * t * p1[2] + 3 * u * t * t * p2[2] + t^3 * p3[2] }
      end
      cur = p3
    elseif c[1] == 'l' then
      cur = { c[2], c[3] }
      o[#o + 1] = cur
    end
  end
  return o
end

-- Points at the given arc-length distances from one end of a sampled
-- polyline (from the end when `backwards`), each with the polyline's
-- direction of travel there.
local function at_distances(pts, backwards, dists)
  local seq = {}
  for i = 1, #pts do seq[i] = backwards and pts[#pts - i + 1] or pts[i] end
  local out, acc, j = {}, 0, 1
  for _, want in ipairs(dists) do
    while j < #seq and acc + math.sqrt((seq[j + 1][1] - seq[j][1]) ^ 2 + (seq[j + 1][2] - seq[j][2]) ^ 2) < want do
      acc = acc + math.sqrt((seq[j + 1][1] - seq[j][1]) ^ 2 + (seq[j + 1][2] - seq[j][2]) ^ 2)
      j = j + 1
    end
    local a, b = seq[j], seq[j + 1] or seq[j]
    local seg = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
    local t = seg > 0 and math.min(1, (want - acc) / seg) or 0
    local dirx, diry = seg > 0 and (b[1] - a[1]) / seg or 1, seg > 0 and (b[2] - a[2]) / seg or 0
    if backwards then dirx, diry = -dirx, -diry end
    out[#out + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, dirx, diry }
  end
  return out
end

local function joints_of(pt)
  local ends = {}
  for ci, k in ipairs(pt.pattern.kept) do
    for _, p in ipairs(k.cell.arcs or {}) do
      local f, l = p[1], p[#p]
      ends[#ends + 1] = { { f[2], f[3] }, ci, p, true }
      ends[#ends + 1] = { { l[#l - 1], l[#l] }, ci, p, false }
    end
  end
  local parent = {}
  local function root(i)
    while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end
    return i
  end
  local grid = {}
  for i, e in ipairs(ends) do
    parent[i] = i
    local gx, gy = math.floor(e[1][1]), math.floor(e[1][2])
    for ix = gx - 1, gx + 1 do
      for iy = gy - 1, gy + 1 do
        for _, j in ipairs(grid[ix .. ',' .. iy] or {}) do
          local o = ends[j][1]
          if math.abs(o[1] - e[1][1]) < 0.2 and math.abs(o[2] - e[1][2]) < 0.2 then
            local ri, rj = root(i), root(j)
            if ri ~= rj then parent[rj] = ri end
          end
        end
      end
    end
    grid[gx .. ',' .. gy] = grid[gx .. ',' .. gy] or {}
    grid[gx .. ',' .. gy][#grid[gx .. ',' .. gy] + 1] = i
  end
  local clusters = {}
  for i, e in ipairs(ends) do
    local r = root(i)
    clusters[r] = clusters[r] or {}
    clusters[r][#clusters[r] + 1] = e
  end
  local out = {}
  local dists = { 0, 0.25, 0.5, 1, 1.5, 2 }
  for _, cl in pairs(clusters) do
    local cells, incoming, outgoing = {}, nil, nil
    for _, e in ipairs(cl) do
      cells[e[2]] = true
      if e[4] and not outgoing then outgoing = e end
      if not e[4] and not incoming then incoming = e end
    end
    local n = 0
    for _ in pairs(cells) do n = n + 1 end
    if n >= 2 and incoming and outgoing and incoming[2] ~= outgoing[2] then
      local pts = {}
      for _, q in ipairs(at_distances(sample_pts(incoming[3]), true, dists)) do pts[#pts + 1] = q end
      for _, q in ipairs(at_distances(sample_pts(outgoing[3]), false, dists)) do pts[#pts + 1] = q end
      out[#out + 1] = { cl[1][1][1], cl[1][1][2], pts }
    end
  end
  table.sort(out, function(a, b) return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]) end)
  return out
end

-- Core probes for the growth frames: at each joint between two cells, a
-- point 0.6 pt past the joint along the earlier-painted cell's band --
-- past its contour's end (0.4 pt) and inside its core's old reach
-- (0.8 pt) -- with both cells' painted times. A core-coloured pixel
-- there while the later cell is not painted yet is core sticking out
-- past the contour into empty page.
local function coreprobes(pt)
  local painted = {}
  for ci, k in ipairs(pt.pattern.kept) do painted[ci] = k.painted or k.birth or 0 end
  local ends = {}
  for ci, k in ipairs(pt.pattern.kept) do
    for _, p in ipairs(k.cell.arcs or {}) do
      local f, l = p[1], p[#p]
      ends[#ends + 1] = { { f[2], f[3] }, ci, p, true }
      ends[#ends + 1] = { { l[#l - 1], l[#l] }, ci, p, false }
    end
  end
  local parent = {}
  local function root(i)
    while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end
    return i
  end
  local grid = {}
  for i, e in ipairs(ends) do
    parent[i] = i
    local gx, gy = math.floor(e[1][1]), math.floor(e[1][2])
    for ix = gx - 1, gx + 1 do
      for iy = gy - 1, gy + 1 do
        for _, j in ipairs(grid[ix .. ',' .. iy] or {}) do
          local o = ends[j][1]
          if math.abs(o[1] - e[1][1]) < 0.2 and math.abs(o[2] - e[1][2]) < 0.2 then
            local ri, rj = root(i), root(j)
            if ri ~= rj then parent[rj] = ri end
          end
        end
      end
    end
    grid[gx .. ',' .. gy] = grid[gx .. ',' .. gy] or {}
    grid[gx .. ',' .. gy][#grid[gx .. ',' .. gy] + 1] = i
  end
  local clusters = {}
  for i, e in ipairs(ends) do
    local r = root(i)
    clusters[r] = clusters[r] or {}
    clusters[r][#clusters[r] + 1] = e
  end
  local out = {}
  for _, cl in pairs(clusters) do
    local cells, incoming, outgoing = {}, nil, nil
    for _, e in ipairs(cl) do
      cells[e[2]] = true
      if e[4] and not outgoing then outgoing = e end
      if not e[4] and not incoming then incoming = e end
    end
    local n = 0
    for _ in pairs(cells) do n = n + 1 end
    if n == 2 and incoming and outgoing and incoming[2] ~= outgoing[2] then
      local jx, jy = cl[1][1][1], cl[1][1][2]
      local pin = sample_pts(incoming[3])
      local pout = sample_pts(outgoing[3])
      local dinx, diny = pin[#pin][1] - pin[#pin - 1][1], pin[#pin][2] - pin[#pin - 1][2]
      local doutx, douty = pout[2][1] - pout[1][1], pout[2][2] - pout[1][2]
      local lin = math.sqrt(dinx * dinx + diny * diny)
      local lout = math.sqrt(doutx * doutx + douty * douty)
      if lin > 0 and lout > 0 then
        local pi, po = painted[incoming[2]], painted[outgoing[2]]
        local sx, sy
        if pi <= po then
          sx, sy = jx + dinx / lin * 0.6, jy + diny / lin * 0.6
        else
          sx, sy = jx - doutx / lout * 0.6, jy - douty / lout * 0.6
        end
        out[#out + 1] = { jx, jy, sx, sy, math.min(pi, po), math.max(pi, po) }
      end
    end
  end
  table.sort(out, function(a, b) return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]) end)
  return out
end

local truchet = Patterns.by_name.truchet
-- The light page three times, shifted by fractions of a pixel (at
-- 400 dpi), so a joint's seam artefact cannot hide behind one
-- alignment of the raster grid: the fault depends on where the
-- joint's edge falls between pixels.
local function truchet_page(name, bd, dx, dy)
  local spec = { width = 640, height = 360, seed = 7, layout = 'surround',
    text = { x0 = 190, y0 = 110, x1 = 450, y1 = 250 } }
  local line = 'pattern=truchet, colourway=tsuki-mi, edge=dissolve' .. (bd == 'dark' and ', backdrop=dark' or '')
  Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse(line)), spec)
  Paint.reset_resources()
  local pt = Paint.new({ backend = 'pdf', backdrop = Color.backdrop(spec.backdrop) })
  pt:frame(function(x, y) return x + dx, y + dy end)
  Pattern.paint(spec, pt)
  Pdf.write(prefix .. '-' .. name .. '.pdf', pt, spec.width, spec.height)
  local painter = Paint.new({ backend = 'pdf', backdrop = Color.backdrop(spec.backdrop) })
  local band = painter:ink(pt.pattern.inks.band)
  local core = painter:ink(pt.pattern.inks.accent)
  local ff = Pattern.field_factor(spec, truchet)
  local w = Pattern.band_ink({}, truchet, spec, ff, ff).width
  io.write(string.format('COLOUR %s %.4f %.4f %.4f %.4f %.4f %.4f %.3f\n', name,
    band[1], band[2], band[3], core[1], core[2], core[3], w))
  local js = joints_of(pt)
  for i = 1, #js do
    for _, q in ipairs(js[i][3]) do
      io.write(string.format('CPT %s %.2f %.2f %.4f %.4f\n', name, q[1], q[2], q[3], q[4]))
    end
  end
  io.write(string.format('JOINTS %s %d\n', name, #js))
end
truchet_page('truchet-light0', 'light', 0, 0)
truchet_page('truchet-light1', 'light', 0.045, 0.09)
truchet_page('truchet-light2', 'light', 0.09, 0.045)
truchet_page('truchet-dark', 'dark', 0, 0)

-- Growth frames of the truchet page and its progression frames, with
-- the core probes (see coreprobes): the colours as painted on the
-- finished page, the probes settled by the cells' painted times.
local function truchet_colours(name, pt, spec)
  local painter = Paint.new({ backend = 'pdf', backdrop = Color.backdrop(spec.backdrop) })
  local band = painter:ink(pt.pattern.inks.band)
  local core = painter:ink(pt.pattern.inks.accent)
  local ff = Pattern.field_factor(spec, truchet)
  local w = Pattern.band_ink({}, truchet, spec, ff, ff).width
  io.write(string.format('COLOUR %s %.4f %.4f %.4f %.4f %.4f %.4f %.3f\n', name,
    band[1], band[2], band[3], core[1], core[2], core[3], w))
  for _, q in ipairs(coreprobes(pt)) do
    io.write(string.format('PROBE %s %.2f %.2f %.2f %.2f %.4f %.4f\n', name, q[1], q[2], q[3], q[4], q[5], q[6]))
  end
end
local function truchet_grow(name, grow)
  local spec = { width = 640, height = 360, seed = 7, layout = 'surround',
    text = { x0 = 190, y0 = 110, x1 = 450, y1 = 250 } }
  Settings.to_spec(Settings.merge(Settings.from_spec(spec),
    Settings.parse('pattern=truchet, colourway=tsuki-mi, edge=dissolve')), spec)
  spec.grow = grow
  Paint.reset_resources()
  local pt = Paint.new({ backend = 'pdf', backdrop = Color.backdrop(spec.backdrop) })
  Pattern.paint(spec, pt)
  Pdf.write(prefix .. '-' .. name .. '.pdf', pt, spec.width, spec.height)
  truchet_colours(name, pt, spec)
end
truchet_grow('truchet-grow03', 0.3)
truchet_grow('truchet-grow05', 0.5)
truchet_grow('truchet-grow07', 0.7)
do
  local Prog = require('flora.progression')
  local spec = { width = 640, height = 360, seed = 7, layout = 'surround',
    text = { x0 = 190, y0 = 110, x1 = 450, y1 = 250 } }
  Settings.to_spec(Settings.merge(Settings.from_spec(spec),
    Settings.parse('pattern=truchet, colourway=tsuki-mi, edge=dissolve')), spec)
  Paint.reset_resources()
  local plan = Prog.plan(spec)
  for i, t in ipairs({ 0.3, 0.5, 0.7 }) do
    Pdf.write(prefix .. '-truchet-prog-' .. i .. '.pdf', Prog.render(plan, t), spec.width, spec.height)
    -- The frame's timeline position (its area fraction mapped through
    -- the plan's timeline, as progression.render maps it).
    local target, timeline = plan.area * t, plan.timeline
    local lo, hi = 1, #timeline
    while lo < hi do
      local mid = (lo + hi + 1) // 2
      if timeline[mid].area <= target then lo = mid else hi = mid - 1 end
    end
    local node = timeline[lo]
    local u = t == 1 and plan.finish or node.u + (target - node.area) / math.max(node.slope, 1e-12)
    io.write(string.format('PROBEU truchet-prog-%d %.4f\n', i, u))
  end
  truchet_colours('truchet-prog', plan.final, spec)
end

-- Turned and stray cells (the touches): probes 0.6 pt past each joint
-- of a turned or moved cell, along both tangent directions there. The
-- turned cell's own paint is foiled, so pure accent colour at a probe
-- can only be a neighbour's (or its own unfoiled) core reaching past
-- its contour into where the turned cell's band no longer lies.
local function devprobes(pt)
  local rep = pt.touches_report or pt.pattern.touches or {}
  local size = pt.pattern.size
  local out = {}
  -- Into the turned/moved cell from each of its four joints, along the
  -- joint's tangent (horizontal at east/west joints, vertical at
  -- north/south): a neighbour's core reaching past its contour end
  -- (0.4 pt past the joint) to 0.8 pt shows pure accent at 0.6 pt.
  local function into_cell(cx, cy)
    out[#out + 1] = { cx + size / 2 - 0.6, cy }
    out[#out + 1] = { cx - size / 2 + 0.6, cy }
    out[#out + 1] = { cx, cy + size / 2 - 0.6 }
    out[#out + 1] = { cx, cy - size / 2 + 0.6 }
  end
  for _, d in ipairs(rep.deviants or {}) do
    into_cell(d.x, d.y)
    -- The turned cell's own arc ends, rotated a quarter turn of its
    -- tile (pi/4 for a four-vertex cell) about its centre: 0.6 pt past
    -- each rotated end along its rotated tangent.
    for _, k in ipairs(pt.pattern.kept or {}) do
      if math.abs(k.cell.x - d.x) < 0.01 and math.abs(k.cell.y - d.y) < 0.01 then
        local co, si = math.cos(math.pi / 4), math.sin(math.pi / 4)
        local function rot(x, y) return (x - d.x) * co - (y - d.y) * si + d.x, (x - d.x) * si + (y - d.y) * co + d.y end
        for _, p in ipairs(k.cell.arcs or {}) do
          local pts = sample_pts(p)
          local ends = {
            { pts[1], -(pts[2][1] - pts[1][1]), -(pts[2][2] - pts[1][2]) },
            { pts[#pts], pts[#pts][1] - pts[#pts - 1][1], pts[#pts][2] - pts[#pts - 1][2] },
          }
          for _, e in ipairs(ends) do
            local l = math.sqrt(e[2] * e[2] + e[3] * e[3])
            if l > 0 then
              local ex, ey = rot(e[1][1], e[1][2])
              local dx, dy = rot(e[2] / l + d.x, e[3] / l + d.y)
              out[#out + 1] = { ex + (dx - d.x) * 0.6, ey + (dy - d.y) * 0.6 }
            end
          end
        end
      end
    end
  end
  if rep.stray then into_cell(rep.stray.x, rep.stray.y) end
  return out
end
local function truchet_dev(name, line, spec)
  Settings.to_spec(Settings.merge(Settings.from_spec(spec), Settings.parse(line)), spec)
  Paint.reset_resources()
  local pt = Paint.new({ backend = 'pdf', backdrop = Color.backdrop(spec.backdrop) })
  Pattern.paint(spec, pt)
  Pdf.write(prefix .. '-' .. name .. '.pdf', pt, spec.width, spec.height)
  truchet_colours(name, pt, spec)
  for _, q in ipairs(devprobes(pt)) do
    io.write(string.format('PROBEDEV %s %.2f %.2f\n', name, q[1], q[2]))
  end
end
truchet_dev('truchet-devon', 'pattern=truchet, colourway=tsuki-mi, edge=dissolve, deviant=on',
  { width = 640, height = 360, seed = 7, layout = 'surround', text = { x0 = 190, y0 = 110, x1 = 450, y1 = 250 } })
truchet_dev('truchet-dev4', 'pattern=truchet, colourway=tsuki-mi, edge=dissolve, deviant=4',
  { width = 640, height = 360, seed = 7, layout = 'surround', text = { x0 = 190, y0 = 110, x1 = 450, y1 = 250 } })
truchet_dev('truchet-stray', 'pattern=truchet, colourway=tsuki-mi, edge=dissolve, stray=on',
  { width = 640, height = 360, seed = 7, layout = 'surround', text = { x0 = 190, y0 = 110, x1 = 450, y1 = 250 } })
truchet_dev('truchet-devperim', 'pattern=truchet, colourway=tsuki-mi, edge=rows, deviant=on',
  { width = 640, height = 360, seed = 7, layout = 'perimeter', perimeter_width = 12,
    text = { x0 = 170, y0 = 90, x1 = 470, y1 = 270 } })

for _, hero in ipairs({ 'rosette', 'phyllotaxis', 'rose', 'guilloche', 'turned_circles', 'circle_disc', 'cosmatesque' }) do
  for _, hg in ipairs({ 'off', 'on' }) do
    local spec = { width = 360, height = 270, seed = 7, layout = 'left',
      text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 } }
    render('hero-' .. hero .. '-' .. hg, spec,
      'pattern=stars_8_4, colourway=tsuki-mi, hero=' .. hero .. ', herogilding=' .. hg)
  end
end
-- The two heroes whose surfaces herogilding must tell apart, on both
-- backdrops, with the disc and the paper/gold colours as painted.
for _, hero in ipairs({ 'cosmatesque', 'rose' }) do
  for _, bd in ipairs({ 'light', 'dark' }) do
    for _, hg in ipairs({ 'off', 'on' }) do
      local spec = { width = 360, height = 270, seed = 7, layout = 'left',
        text = { x0 = 120, y0 = 40, x1 = 330, y1 = 230 } }
      local line = 'pattern=stars_8_4, colourway=tsuki-mi, hero=' .. hero .. ', herogilding=' .. hg
        .. (bd == 'dark' and ', backdrop=dark' or '')
      local pt, sp = render('heroA-' .. hero .. '-' .. bd .. '-' .. hg, spec, line)
      local h = pt.pattern.hero
      local painter = Paint.new({ backend = 'pdf', backdrop = Color.backdrop(sp.backdrop) })
      local paper, gold = painter:ink(Paint.palette.paper), painter:ink(Paint.palette.gold)
      io.write(string.format('HEROI %s %.2f %.2f %.2f %.4f %.4f %.4f %.4f %.4f %.4f\n',
        hero .. '-' .. bd .. '-' .. hg, h[1], h[2], h[3],
        paper[1], paper[2], paper[3], gold[1], gold[2], gold[3]))
    end
  end
end
print('rendered')
"""


def raster(path, dpi):
    png = str(path.with_suffix('')) + f'-{dpi}'
    toolproc.run(['pdftoppm', '-r', str(dpi), '-singlefile', '-png', str(path), png], check=True, capture_output=True)
    with Image.open(png + '.png') as image:
        return image.convert('RGB')


def dist(a: tuple[float, float, float], b: tuple[float, float, float]) -> float:
    return sum((x - y) ** 2 for x, y in zip(a, b)) ** 0.5


def pixel(image, px: int, py: int) -> tuple[float, float, float]:
    raw = image.getpixel((px, py))
    assert isinstance(raw, tuple)
    return (raw[0] / 255, raw[1] / 255, raw[2] / 255)


def main():
    toolproc.install()
    failures = []
    with tempfile.TemporaryDirectory(prefix='flora-pattern-raster-') as directory:
        root = Path(directory)
        script = root / 'render.lua'
        script.write_text(LUA)
        out = toolproc.run(['texlua', str(script), str(root / 'page')], check=True, capture_output=True, text=True)
        colours: dict[str, tuple[tuple[float, float, float], tuple[float, float, float], float]] = {}
        joints: dict[str, list[tuple[float, float, float, float]]] = {}
        hero_info: dict[str, tuple[float, float, float, tuple[float, float, float], tuple[float, float, float]]] = {}
        probes: dict[str, list[tuple[float, float, float, float, float, float]]] = {}
        probe_u: dict[str, float] = {}
        devprobes: dict[str, list[tuple[float, float]]] = {}
        for line in out.stdout.splitlines():
            parts = line.split()
            if not parts:
                continue
            if parts[0] == 'HEROI':
                hero_info[parts[1]] = (float(parts[2]), float(parts[3]), float(parts[4]),
                                       (float(parts[5]), float(parts[6]), float(parts[7])),
                                       (float(parts[8]), float(parts[9]), float(parts[10])))
            elif parts[0] == 'COLOUR':
                colours[parts[1]] = (
                    (float(parts[2]), float(parts[3]), float(parts[4])),
                    (float(parts[5]), float(parts[6]), float(parts[7])),
                    float(parts[8]),
                )
            elif parts[0] == 'CPT':
                joints.setdefault(parts[1], []).append((float(parts[2]), float(parts[3]), float(parts[4]), float(parts[5])))
            elif parts[0] == 'PROBE':
                probes.setdefault(parts[1], []).append(
                    (float(parts[2]), float(parts[3]), float(parts[4]),
                     float(parts[5]), float(parts[6]), float(parts[7])))
            elif parts[0] == 'PROBEU':
                probe_u[parts[1]] = float(parts[2])
            elif parts[0] == 'PROBEDEV':
                devprobes.setdefault(parts[1], []).append((float(parts[2]), float(parts[3])))
        # (variant name, page shift in pt): the light page at three
        # subpixel shifts, the dark page unshifted.
        variants = [('light0', 0.0, 0.0), ('light1', 0.045, 0.09), ('light2', 0.09, 0.045), ('dark', 0.0, 0.0)]
        for bd, dx, dy in variants:
            band_col, core_col, band_w = colours[f'truchet-{bd}']
            # A point near the paper's edge is on a band bleeding off
            # the page or turning at the field's edge, not on a joint
            # between two painted cells in the field: only interior
            # centreline points, a tile clear of the edges, evenly
            # spread over the page.
            interior = [j for j in joints.get(f'truchet-{bd}', []) if 20 <= j[0] <= 620 and 20 <= j[1] <= 340]
            stride = max(1, len(interior) // 800)
            js = interior[::stride][:800]
            if not js:
                failures.append(f'truchet {bd}: no joints reported')
                continue
            for dpi in (100, 400):
                image = raster(root / f'page-truchet-{bd}.pdf', dpi)
                # The PDFs are in TeX points (72.27 per inch), as in
                # tests/test_progression_raster.py.
                scale = dpi / 72.27
                # Tolerances: at 400 dpi a centreline pixel inside the
                # core is the core colour pure (worst 0.002 with the
                # core extended past the contour), and a joint whose
                # ends only just meet leaves a quarter of contour
                # colour in the end pixel (0.07-0.10 away) -- 0.06
                # keeps that red with margin both ways. At 100 dpi a
                # centreline pixel straddling the core's edge mixes
                # toward the contour (worst 0.35 with the fix); a
                # streak is the contour colour itself (0.42 away).
                core_tol = 0.38 if dpi == 100 else 0.06
                contour_tol = 0.30
                bad = []
                worst_core = worst_contour = 0.0
                for (x0, y0, tx, ty) in js:
                    x, y = x0 + dx, y0 + dy
                    px = round(x * scale)
                    py = round((360 - y) * scale)
                    if 0 <= px < image.width and 0 <= py < image.height:
                        got = pixel(image, px, py)
                        d = dist(got, core_col)
                        worst_core = max(worst_core, d)
                        if d > core_tol:
                            bad.append((round(x, 1), round(y, 1), 'core', [round(v, 2) for v in got]))
                    for side in (-1, 1):
                        off = side * 0.375 * band_w
                        px = round((x - ty * off) * scale)
                        py = round((360 - (y + tx * off)) * scale)
                        if 0 <= px < image.width and 0 <= py < image.height:
                            if dpi == 100:
                                # The contour band is about a pixel wide
                                # here: the closest pixel in the 3x3 block
                                # around the point must be the band's.
                                got = min(
                                    (pixel(image, qx, qy) for qx in range(max(0, px - 1), min(image.width, px + 2))
                                     for qy in range(max(0, py - 1), min(image.height, py + 2))),
                                    key=lambda c: dist(c, band_col))
                            else:
                                got = pixel(image, px, py)
                            d = dist(got, band_col)
                            worst_contour = max(worst_contour, d)
                            if d > contour_tol:
                                bad.append((round(x, 1), round(y, 1), ('contour', side), [round(v, 2) for v in got]))
                print(f'worst truchet {bd} {dpi} dpi: core {worst_core:.3f} (tol {core_tol}), contour {worst_contour:.3f} (tol {contour_tol})')
                if bad:
                    failures.append(f'truchet {bd} {dpi} dpi: {len(bad)} samples off the band (worst core {worst_core:.3f}, contour {worst_contour:.3f}), first {bad[:4]}')
        for hero in ('rosette', 'phyllotaxis', 'rose', 'guilloche', 'turned_circles', 'circle_disc', 'cosmatesque'):
            off = raster(root / f'page-hero-{hero}-off.pdf', 100)
            on = raster(root / f'page-hero-{hero}-on.pdf', 100)
            po, pn = off.tobytes(), on.tobytes()
            changed = sum(1 for i in range(0, len(po), 3) if max(abs(po[i] - pn[i]), abs(po[i + 1] - pn[i + 1]), abs(po[i + 2] - pn[i + 2])) > 8)
            if changed < 50:
                failures.append(f'herogilding {hero}: only {changed} pixels changed at 100 dpi')

        # Which surfaces may turn gold, counted in the hero
        # disc at 100 dpi: the cosmatesque hero's holes are paper and
        # stay paper (only its gilded lines add gold, ~300 px; gilding
        # the holes added ~1240 and took ~720 paper px away), while the
        # rose's tracery strokes turn gold by the thousand (~4150 px).
        def disc_counts(name):
            image = raster(root / f'page-heroA-{name}.pdf', 100)
            cx, cy, r, paper, gold = hero_info[name]
            scale = 100 / 72.27
            px, py, rad = round(cx * scale), round((270 - cy) * scale), r * scale
            goldn = papern = 0
            for yy in range(max(0, int(py - rad)), min(image.height, int(py + rad) + 1)):
                for xx in range(max(0, int(px - rad)), min(image.width, int(px + rad) + 1)):
                    if (xx - px) ** 2 + (yy - py) ** 2 <= rad * rad:
                        c = pixel(image, xx, yy)
                        if dist(c, gold) < 0.25:
                            goldn += 1
                        if dist(c, paper) < 0.25:
                            papern += 1
            return goldn, papern

        for bd in ('light', 'dark'):
            g_off, p_off = disc_counts(f'cosmatesque-{bd}-off')
            g_on, p_on = disc_counts(f'cosmatesque-{bd}-on')
            if g_on - g_off > 600:
                failures.append(f'herogilding cosmatesque {bd}: gold grew by {g_on - g_off} px in the hero disc (its paper holes gilded; its lines alone add ~300)')
            if bd == 'light' and p_off - p_on > 150:
                failures.append(f'herogilding cosmatesque {bd}: paper pixels fell by {p_off - p_on} in the hero disc (its holes stopped being paper)')
            rg_off, _ = disc_counts(f'rose-{bd}-off')
            rg_on, _ = disc_counts(f'rose-{bd}-on')
            if rg_on - rg_off < 2000:
                failures.append(f'herogilding rose {bd}: gold grew by only {rg_on - rg_off} px in the hero disc (its tracery not gilded)')
        # Core past the contour while the neighbour is unpainted:
        # at 400 dpi, a probe 0.6 pt past a joint along
        # the earlier cell's band must not be pure core colour (within
        # 0.06, as the finished page's centreline is; a construction
        # line along the same centreline is a different colour further
        # off) in a frame where only the earlier cell has painted
        # (grow: it paints at painted+0.04; progression: its part runs
        # painted..+0.08 in timeline time u, the frame's own u printed
        # by the renderer).
        def core_bad(name, image, t, earlier_offset, later_offset):
            _band, core_col, _w = colours[name]
            scale = 400 / 72.27
            bad = []
            tried = 0
            for (_jx, _jy, sx, sy, earlier, later) in probes.get(name, []):
                if earlier + earlier_offset <= t and later + later_offset > t:
                    tried += 1
                    px, py = round(sx * scale), round((360 - sy) * scale)
                    if 0 <= px < image.width and 0 <= py < image.height and dist(pixel(image, px, py), core_col) < 0.06:
                        bad.append((round(sx, 1), round(sy, 1)))
            return tried, bad

        for name, g in (('truchet-grow03', 0.3), ('truchet-grow05', 0.5), ('truchet-grow07', 0.7)):
            image = raster(root / f'page-{name}.pdf', 400)
            tried, bad = core_bad(name, image, g, 0.04, 0.04)
            print(f'core probes {name}: {tried} joints with only the earlier cell painted, {len(bad)} cores past the contour')
            if bad:
                failures.append(f'truchet {name}: {len(bad)} cores past the contour at grow {g} (first {bad[:4]})')
        for i in (1, 2, 3):
            u = probe_u[f'truchet-prog-{i}']
            image = raster(root / f'page-truchet-prog-{i}.pdf', 400)
            tried, bad = core_bad('truchet-prog', image, u, 0.08, 0.0)
            print(f'core probes truchet-prog-{i} (u={u:.3f}): {tried} joints with only the earlier cell painted, {len(bad)} cores past the contour')
            if bad:
                failures.append(f'truchet progression frame {i} (u={u:.3f}): {len(bad)} cores past the contour (first {bad[:4]})')

        # Free ends at a turned or moved cell: pure accent colour 0.6 pt
        # past any of its joints, along either tangent, is a core
        # reaching past its contour into where that cell's band no
        # longer lies (its own paint there is foiled another colour).
        for name in ('truchet-devon', 'truchet-dev4', 'truchet-stray', 'truchet-devperim'):
            _band, core_col, _w = colours[name]
            image = raster(root / f'page-{name}.pdf', 400)
            scale = 400 / 72.27
            pts = devprobes.get(name, [])
            bad = []
            for (sx, sy) in pts:
                px, py = round(sx * scale), round((360 - sy) * scale)
                if 0 <= px < image.width and 0 <= py < image.height and dist(pixel(image, px, py), core_col) < 0.06:
                    bad.append((round(sx, 1), round(sy, 1)))
            print(f'deviant probes {name}: {len(pts)} probes, {len(bad)} cores past the contour at turned/moved joints')
            if not pts:
                failures.append(f'truchet {name}: no turned or stray cell was placed (probe would be vacuous)')
            if bad:
                failures.append(f'truchet {name}: {len(bad)} cores past the contour at turned/moved joints (first {bad[:4]})')
    if failures:
        for f in failures:
            print('FAIL:', f, file=sys.stderr)
        return 1
    print('pattern raster: ok')
    return 0


if __name__ == '__main__':
    sys.exit(main())
