-- Two measurements of the pattern touches (lua/flora/pattern_touches.lua;
-- the settings glint, herogilding, deviant and stray), run from a tree's
-- root so that its lua/ and tests/ are used (docs/testing.md):
--
--   texlua tools/touches_measure.lua timing [--patterns LIST] [--pages LIST]
--          [--scales LIST] [--keys LIST] [--out FILE]
--   texlua tools/touches_measure.lua visible [--patterns LIST] [--seeds N]
--          [--out FILE]
--
-- timing   CPU seconds (os.clock) of one page for each key and value, over
--          page sizes and scales. A row of the table is one pattern, page
--          and scale: its cell count, then the seconds of each KEY=VALUE
--          in --keys, in the order given. "off" is the page without a key.
--          A key that costs much more than "off" is the one to look at; the
--          same pattern at 0.5 and 0.25 shows how the cost grows with the
--          cell count.
-- visible  For each pattern, choice (tests/pattern_touches_suite.lua's
--          VISIBLE_OPTIONS) and key and value, over seeds 1 to N: the places
--          the report names (reported), those that show ink of their own
--          (visible, the topmost fill or stroke at the place) and the rest
--          (hidden). A pattern whose key hides places paints something
--          nobody sees.
--
-- Options, by the mode that takes them (comma-separated lists):
--   --patterns   pattern names (default: stars_8_4,kikko for timing, the
--                catalog for visible)
--   --pages      slide, a4 (default: both)
--   --scales     the pattern scale of each page (default: 1,0.5,0.25)
--   --keys       off or KEY=VALUE, KEY one of glint, herogilding, deviant,
--                stray (default: off,glint=on,glint=core,glint=cells,
--                glint=knobs,deviant=on,stray=on)
--   --seeds      for visible, how many seeds, from 1 (default 6)
--   --out FILE   write the table there (default: standard output)
--
-- The table's first line names its columns. A row whose measurement failed
-- keeps them: the count columns are empty and the last holds ERROR and the
-- message, on one line. Bad options, and a flag or a key value the mode does
-- not take, stop the run before it starts (exit status 2) and before --out
-- is opened, so a file it names keeps what it held.

package.path = "./lua/?.lua;" .. package.path

local function usage_error(msg)
  io.stderr:write("touches_measure: ", msg, "\n")
  io.stderr:write("usage: texlua tools/touches_measure.lua timing|visible [--patterns LIST] [--pages LIST] [--scales LIST] [--keys LIST] [--seeds N] [--out FILE]\n")
  os.exit(2)
end

local mode = arg[1]
if mode ~= "timing" and mode ~= "visible" then usage_error("the mode is timing or visible") end

local opts = {}
local TAKES = {
  timing = { patterns = true, pages = true, scales = true, keys = true, out = true },
  visible = { patterns = true, seeds = true, out = true },
}
local i = 2
while arg[i] do
  local name = arg[i]:match("^%-%-(%a+)$")
  if not name or not (TAKES.timing[name] or TAKES.visible[name]) then usage_error("unknown option " .. arg[i]) end
  if not TAKES[mode][name] then usage_error("--" .. name .. " is not for " .. mode) end
  if not arg[i + 1] then usage_error(arg[i] .. " needs a value") end
  opts[name] = arg[i + 1]
  i = i + 2
end

local function list(s)
  local t = {}
  for item in s:gmatch("[^,]+") do t[#t + 1] = item end
  return t
end

local PAGES = {
  slide = { 728, 410, { x0 = 200, y0 = 60, x1 = 528, y1 = 350 } },
  a4 = { 595, 842, { x0 = 150, y0 = 120, x1 = 445, y1 = 722 } },
}

local Settings = require("flora.settings")
local Patterns = require("flora.patterns")

local known = {}
for _, p in ipairs(Patterns.list) do known[p.name] = true end
local function patterns(default)
  local names = opts.patterns and list(opts.patterns) or default
  for _, n in ipairs(names) do
    if not known[n] then usage_error("no pattern " .. n) end
  end
  return names
end

-- The arguments of each mode are read and checked before --out is opened,
-- so that a bad one leaves a file --out names as it was.
local timing_names, timing_pages, timing_scales, timing_keys
local visible_names, visible_seeds
if mode == "timing" then
  timing_names = patterns({ "stars_8_4", "kikko" })
  timing_pages = list(opts.pages or "slide,a4")
  for _, p in ipairs(timing_pages) do
    if not PAGES[p] then usage_error("no page " .. p .. " (slide, a4)") end
  end
  timing_scales = {}
  for _, s in ipairs(list(opts.scales or "1,0.5,0.25")) do
    timing_scales[#timing_scales + 1] = tonumber(s) or usage_error("--scales: " .. s .. " is no number")
  end
  timing_keys = {}
  for _, k in ipairs(list(opts.keys or "off,glint=on,glint=core,glint=cells,glint=knobs,deviant=on,stray=on")) do
    if k == "off" then
      timing_keys[#timing_keys + 1] = { label = k }
    else
      local key, value = k:match("^(%a+)=(.+)$")
      if not key or not Settings.SPEC[key] then usage_error("--keys: " .. k .. " is not off or KEY=VALUE") end
      local ok, err = pcall(Settings.parse, k)
      if not ok then usage_error("--keys: " .. tostring(err)) end
      timing_keys[#timing_keys + 1] = { label = k, key = key, value = value }
    end
  end
else
  visible_names = patterns((function()
    local all = {}
    for _, p in ipairs(Patterns.list) do all[#all + 1] = p.name end
    return all
  end)())
  visible_seeds = tonumber(opts.seeds or 6)
  if not visible_seeds or visible_seeds < 1 or visible_seeds % 1 ~= 0 then usage_error("--seeds: a whole number of at least 1") end
end

local out = io.stdout
if opts.out then
  local f, err = io.open(opts.out, "w")
  if f then out = f else usage_error("--out: " .. tostring(err)) end
end

local function timing()
  local Compose = require("flora.compose")
  local Paint = require("flora.paint")
  local names, pages, scales, keys = timing_names, timing_pages, timing_scales, timing_keys
  local head = { "pattern", "page", "scale", "cells" }
  for _, k in ipairs(keys) do head[#head + 1] = k.label end
  out:write(table.concat(head, "\t"), "\n")
  for _, name in ipairs(names) do
    for _, page in ipairs(pages) do
      local P = PAGES[page]
      for _, scale in ipairs(scales) do
        local row, cells = { name, page, tostring(scale) }, nil
        local secs = {}
        for _, k in ipairs(keys) do
          local spec = { width = P[1], height = P[2], text = P[3], seed = 7, layout = "centered", pattern = { [name] = 1 } }
          if k.key then spec[Settings.SPEC[k.key]] = k.value end
          spec[Settings.SPEC.scale] = scale
          Paint.reset_resources()
          local t0 = os.clock()
          local pt = Compose.page(spec)
          secs[#secs + 1] = string.format("%.2f", os.clock() - t0)
          cells = pt.pattern and pt.pattern.cells
        end
        row[4] = tostring(cells)
        out:write(table.concat(row, "\t"), "\t", table.concat(secs, "\t"), "\n")
        out:flush()
      end
    end
  end
end

local function visible()
  local S = dofile("tests/pattern_touches_suite.lua")
  local names, seeds = visible_names, visible_seeds
  out:write("pattern\toption\tkey\treported\tvisible\thidden\n")
  local t0 = os.clock()
  for _, name in ipairs(names) do
    for _, opt in ipairs(S.M.VISIBLE_OPTIONS) do
      if not opt[3] or opt[3][name] then
        for _, kv in ipairs(S.M.VISIBLE_KEYS) do
          local reported, shown = 0, 0
          local err
          for seed = 1, seeds do
            local ok, n, s = pcall(S.M.visible_of, name, opt[2], "light", kv[1], kv[2], seed)
            if ok then reported, shown = reported + n, shown + s else err = tostring(n):gsub("%s+", " "):sub(1, 80) end
          end
          if err then
            out:write(string.format("%s\t%s\t%s=%s\t\t\tERROR: %s\n", name, opt[1], kv[1], kv[2], err))
          else
            out:write(string.format("%s\t%s\t%s=%s\t%d\t%d\t%d\n", name, opt[1], kv[1], kv[2], reported, shown, reported - shown))
          end
        end
      end
    end
  end
  io.stderr:write(string.format("visible: %.1f s CPU\n", os.clock() - t0))
end

if mode == "timing" then timing() else visible() end
out:close()
