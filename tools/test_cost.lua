-- Where one test file's CPU goes, split the way the heavy tests are built
-- (docs/testing.md):
--
--   texlua tools/test_cost.lua [options] TESTFILE
--
-- Run from the repository root, as tools/test.sh runs a test. Every
-- --period virtual-machine instructions the CPU seconds since the last
-- sample (os.clock) are given to the class of the function then running:
--
--   mutation   the engine is changed: an item named mutant: or caught: is
--              open, or a module of the engine was loaded again from
--              changed source, or one of its functions differs from how it
--              stood when the tool started. It ends when the change does:
--              code after the last mutation is not mutation, nor a sweep
--              after a mutant: item has closed. A mutation inside another
--              item stays in that item's row, but is still mutation.
--   paint      the innermost Lua function is in lua/flora/paint.lua, pdfout,
--              brush or raster: the page's drawing operations.
--   checks     the innermost Lua function is in tests/: the invariants'
--              own measuring (overlaps, distances).
--   layout     any other function in lua/flora: layout, plan, geometry.
--   tool       this tool's own work (digesting a page).
--
-- The classes add up to the CPU of the run. Two overlays are counted from the
-- calls of the pages' builders (--wrap, default flora.compose.page,
-- flora.compose.flora_band and flora.pattern.perimeter_band), outside
-- mutation: "repeat" is the seconds of calls whose arguments (tables
-- without a metatable, by value) were seen in an earlier call, the same
-- field set up again; "equal" the seconds of calls that painted the same
-- body as an earlier call with other arguments (flora.compose.page only), a
-- cell proving what another proves. The suites that use tests/split.lua are
-- also divided by item (a pattern, a mutation, a block): "phases". An item
-- is open from the if that selects it to the end of that if; a page painted
-- outside any item is under "pattern:NAME", from the spec's pattern, and
-- time under no item at all is "(outside items)".
--
-- A builder called inside another (a page whose painting calls the band's)
-- keeps a line of its own, nested calls included, so its seconds can hold
-- another line's; the totals (the TSV row) count each page once, from the
-- outermost builder call only.
--
-- The report names the number of pages built, the distinct argument sets,
-- the seconds in each class and overlay, the phases and the --top N
-- functions (default 12) of lua/flora that take most seconds by themselves
-- and including their callees; a line of totals (--tsv) takes the three
-- dearest of each. A phase is the last item of tests/split.lua started and
-- lasts until the next one starts: code that runs after the file's last
-- item is counted to it, so after its last mutation it is mutation. With
-- --tsv FILE the line is appended to FILE (the columns are named on its
-- first line).
--
-- Options:
--   --period N   instructions between samples (default 10000)
--   --wrap LIST  comma-separated MODULE.FN to count as a page's builder
--   --out FILE   write the report there (default: stderr)
--   --tsv FILE   append the totals line there
--   --top N      phases and functions listed (default 12)
--
-- The test runs as it does under tools/test.sh; it is slower by the hook,
-- some 30 to 60 per cent. A bad option stops the run before it starts
-- (exit status 2), and before --out or --tsv is opened: a file they name
-- keeps what it held.

package.path = "./lua/?.lua;" .. package.path

local function usage_error(msg)
  io.stderr:write("test_cost: ", msg, "\n")
  io.stderr:write("usage: texlua tools/test_cost.lua [--period N] [--wrap LIST] [--out FILE] [--tsv FILE] [--top N] TESTFILE\n")
  os.exit(2)
end

local opts = { period = 10000, top = 12, wrap = "flora.compose.page,flora.compose.flora_band,flora.pattern.perimeter_band" }
local target
local i = 1
while arg[i] do
  local a = arg[i]
  local name = a:match("^%-%-(%a+)$")
  if name and (name == "period" or name == "top" or name == "wrap" or name == "out" or name == "tsv") then
    if not arg[i + 1] then usage_error(a .. " needs a value") end
    opts[name] = arg[i + 1]
    i = i + 2
  elseif a:sub(1, 1) == "-" then
    usage_error("unknown option " .. a)
  elseif not target then
    target = a
    i = i + 1
  else
    usage_error("one test file only")
  end
end
if not target then usage_error("no test file") end
opts.period, opts.top = tonumber(opts.period), tonumber(opts.top)
if not opts.period or opts.period < 1 or opts.period % 1 ~= 0 then usage_error("--period: a whole number of at least 1") end
if not opts.top or opts.top < 1 or opts.top % 1 ~= 0 then usage_error("--top: a whole number of at least 1") end
local chunk, load_err = loadfile(target)
if not chunk then
  usage_error(tostring(load_err))
  return
end
local function open_for(kind, path)
  local f, err = io.open(path, kind)
  if not f then usage_error(path .. ": " .. tostring(err)) end
  return f
end
-- Every flag is checked before any file is opened: a bad --wrap must not
-- empty the file --out names.
for name in opts.wrap:gmatch("[^,]+") do
  local mod, fn = name:match("^(.+)%.([^.]+)$")
  local ok, M = false, nil
  if mod then ok, M = pcall(require, mod) end
  if not (ok and type(M) == "table" and type(M[fn]) == "function") then usage_error("--wrap: no function " .. name) end
end
local out_file = opts.out and open_for("w", opts.out)
local tsv_file = opts.tsv and open_for("a", opts.tsv)
local tsv_new = tsv_file and tsv_file:seek("end") == 0

local clock, getinfo = os.clock, debug.getinfo

-- The engine's modules as they stand: what a mutation changes.
local WATCHED = { "flora.pattern", "flora.band", "flora.frames", "flora.compose", "flora.paint", "flora.pattern_touches",
  "flora.pattern_hero", "flora.patterns", "flora.layout", "flora.pat_celtic" }
local snap = {}
for _, name in ipairs(WATCHED) do
  local ok, M = pcall(require, name)
  if ok and type(M) == "table" then
    local fields = {}
    for k, v in pairs(M) do
      if type(v) ~= "table" then fields[k] = v end
    end
    snap[name] = { module = M, fields = fields }
  end
end
local paint_mt = getmetatable(require("flora.paint").new({ backend = "pdf" }))
local paint_index = {}
for k, v in pairs(paint_mt and paint_mt.__index or {}) do paint_index[k] = v end

-- Whether a module of the engine has been replaced whole (a mutation that
-- loads the changed source), or, with fields, whether any function or value
-- in it differs from the baseline. Paint is compared only outside a page:
-- a test wraps its methods round each page and restores them after.
local nesting = 0
local function engine_changed(fields)
  for _, name in ipairs(WATCHED) do
    local s = snap[name]
    if s then
      if package.loaded[name] ~= s.module then return true end
      if fields and name ~= "flora.paint" then
        for k, v in pairs(s.fields) do
          if s.module[k] ~= v then return true end
        end
      end
    end
  end
  if fields and nesting == 0 then
    local idx = paint_mt and paint_mt.__index
    if idx then
      for k, v in pairs(paint_index) do
        if idx[k] ~= v then return true end
      end
    end
  end
  return false
end

-- An item of tests/split.lua is open from the if that selects it to that
-- if's end; the end is read from the source. The items are a stack, the
-- innermost first, and one is dropped when its if has ended.
local items = {}
local active = nil        -- the innermost open item's name
local page_pattern = nil  -- "pattern:NAME" while a page's builder runs
local mutated = false

-- A file's text, read once, and the if blocks in it.
local texts, blocks = {}, {}
local function source_of(path)
  if texts[path] == nil then
    local f = io.open(path)
    texts[path] = f and f:read("a") or false
    if f then f:close() end
  end
  return texts[path] or nil
end

-- Lua's tokens, as far as matching a block's end needs them: names, with
-- strings and comments skipped whole.
local function tokens(text)
  local out, pos, line, n = {}, 1, 1, #text
  local function count(from, to)
    local _, breaks = text:sub(from, to):gsub("\n", "")
    line = line + breaks
  end
  while pos <= n do
    local c = text:sub(pos, pos)
    if c == "\n" then line = line + 1; pos = pos + 1
    elseif c:match("%s") then pos = pos + 1
    elseif text:sub(pos, pos + 1) == "--" then
      local eq = text:match("^%-%-%[(=*)%[", pos)
      if eq then
        local close = "]" .. eq .. "]"
        local j = text:find(close, pos, true)
        local stop = j and j + #close - 1 or n
        count(pos, stop)
        pos = stop + 1
      else
        pos = text:find("\n", pos, true) or n + 1
      end
    elseif c == "[" and text:match("^%[=*%[", pos) then
      local eq = text:match("^%[(=*)%[", pos)
      local close = "]" .. eq .. "]"
      local j = text:find(close, pos + #eq + 2, true)
      local stop = j and j + #close - 1 or n
      count(pos, stop)
      out[#out + 1] = { v = "string", line = line }
      pos = stop + 1
    elseif c == '"' or c == "'" then
      local j = pos + 1
      while j <= n do
        local ch = text:sub(j, j)
        if ch == "\\" then j = j + 2 elseif ch == c then break else j = j + 1 end
      end
      count(pos, j)
      out[#out + 1] = { v = "string", line = line }
      pos = j + 1
    elseif c:match("[%a_]") then
      local j = pos
      while text:sub(j + 1, j + 1):match("[%w_]") do j = j + 1 end
      out[#out + 1] = { v = text:sub(pos, j), line = line }
      pos = j + 1
    else
      out[#out + 1] = { v = c, line = line }
      pos = pos + 1
    end
  end
  return out
end

-- The if blocks of a file: { h0, h1, last }, the header's first and last
-- lines (an elseif's too) and the line of the end that closes it.
local function if_blocks(text)
  local out, stack = {}, {}
  for _, t in ipairs(tokens(text)) do
    local v = t.v
    local top = stack[#stack]
    if v == "if" then
      stack[#stack + 1] = { kind = "if", h0 = t.line, h1 = t.line }
    elseif v == "then" or v == "elseif" then
      if top and top.kind == "if" then top.h1 = t.line end
    elseif v == "for" or v == "while" then
      stack[#stack + 1] = { kind = "loop" }
    elseif v == "do" then
      if not (top and top.kind == "loop") then stack[#stack + 1] = { kind = "do" } end
    elseif v == "function" then
      stack[#stack + 1] = { kind = "function" }
    elseif v == "repeat" then
      stack[#stack + 1] = { kind = "repeat" }
    elseif v == "until" then
      if top and top.kind == "repeat" then stack[#stack] = nil end
    elseif v == "end" then
      local b = table.remove(stack)
      if b and b.kind == "if" then out[#out + 1] = { h0 = b.h0, h1 = b.h1, last = t.line } end
    end
  end
  return out
end

-- The line on which the if that holds `line` ends, or nil.
local function block_last(src, line)
  if blocks[src] == nil then
    local text = source_of(src)
    blocks[src] = text and if_blocks(text) or false
  end
  local best
  for _, b in ipairs(blocks[src] or {}) do
    if b.h0 <= line and line <= b.h1 and (not best or b.h0 > best.h0) then best = b end
  end
  return best and best.last
end

local function open_item(name, info)
  local src = info.source:match("^@(.*)$")
  local last = src and block_last(src, info.currentline)
  if last then items[#items + 1] = { name = name, first = info.currentline, last = last, func = info.func } end
end

-- The pattern a page is painted for, from the spec the builder is given.
local function pattern_of(...)
  local spec = ...
  if type(spec) ~= "table" then return nil end
  local pat = spec.pattern
  if type(pat) == "string" then return "pattern:" .. pat end
  if type(pat) == "table" then
    local best, weight
    for k, v in pairs(pat) do
      local w = type(k) == "string" and (tonumber(v) or 0) or nil
      if w and (not weight or w > weight) then best, weight = k, w end
    end
    if best then return "pattern:" .. best end
  end
end

local function mutated_now()
  if active and (active:find("^mutant:") or active:find("^caught:")) then return true end
  return engine_changed(true)
end

local PAINT_FILES = { "/flora/paint.lua", "/flora/pdfout.lua", "/flora/brush.lua", "/flora/raster.lua" }
local function class_of(src)
  for _, f in ipairs(PAINT_FILES) do
    if src:find(f, 1, true) then return "paint" end
  end
  if src:find("tests/", 1, true) then return "checks" end
  return "layout"
end

local secs = { mutation = 0, paint = 0, checks = 0, layout = 0, tool = 0 }
local phases = {}
local in_tool, samples = 0, 0
local self_f, incl_f = {}, {}
local last = clock()
local self_src = getinfo(1, "S").source

local function hook()
  local now = clock()
  local dt = now - last
  last = now
  samples = samples + 1
  if samples % 25 == 0 then
    -- The innermost item whose selecting frame is still in its if; the ones
    -- whose if has ended are dropped.
    active = nil
    while #items > 0 do
      local it = items[#items]
      local line
      for lvl = 2, 80 do
        local s = getinfo(lvl, "Sfl")
        if not s then break end
        if s.func == it.func then line = s.currentline; break end
      end
      if line and line >= it.first and line <= it.last then active = it.name; break end
      items[#items] = nil
    end
    mutated = mutated_now()
  end
  local cls
  local fkey
  local lvl = 2
  local info
  repeat
    info = getinfo(lvl, "S")
    lvl = lvl + 1
  until not info or info.what ~= "C"
  if in_tool > 0 then
    cls = "tool"
  elseif mutated then
    cls = "mutation"
  else
    cls = info and class_of(info.source) or "layout"
  end
  secs[cls] = secs[cls] + dt
  local label = active or page_pattern or "(outside items)"
  phases[label] = (phases[label] or 0) + dt
  if info and info.source ~= self_src then
    local d = getinfo(lvl - 1, "Sn")
    fkey = string.format("%s:%d %s", d.short_src, d.linedefined, d.name or "?")
    self_f[fkey] = (self_f[fkey] or 0) + dt
    -- Inclusive: every Lua function of lua/flora on the stack, once.
    local seen, l = {}, lvl - 1
    while l < 80 do
      local s = getinfo(l, "Sn")
      if not s then break end
      if s.what ~= "C" and s.short_src:find("lua/flora/", 1, true) then
        local k = string.format("%s:%d %s", s.short_src, s.linedefined, s.name or "?")
        if not seen[k] then
          seen[k] = true
          incl_f[k] = (incl_f[k] or 0) + dt
        end
      end
      l = l + 1
    end
  end
end

-- A stable text of a call's arguments: tables without a metatable by value
-- with sorted keys, everything else by type (objects such as the page being
-- painted are left out).
local function ser(v, buf, depth)
  local t = type(v)
  if t == "table" then
    if getmetatable(v) or depth > 8 then buf[#buf + 1] = "<obj>" return end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
      local ta, tb = type(a), type(b)
      if ta ~= tb then return ta < tb end
      if ta == "number" or ta == "string" then return a < b end
      return tostring(a) < tostring(b)
    end)
    buf[#buf + 1] = "{"
    for _, k in ipairs(keys) do
      if type(k) == "table" or type(k) == "function" then buf[#buf + 1] = "<k>" else buf[#buf + 1] = tostring(k) .. "=" end
      ser(v[k], buf, depth + 1)
      buf[#buf + 1] = ","
    end
    buf[#buf + 1] = "}"
  elseif t == "number" then
    buf[#buf + 1] = string.format("%.9g", v)
  elseif t == "function" or t == "thread" or t == "userdata" then
    buf[#buf + 1] = "<" .. t .. ">"
  else
    buf[#buf + 1] = tostring(v)
  end
end

local builders = {}
local based = false
local rebaseline
-- (nesting, above: how many builder calls are on the stack; the outermost
-- one is what the totals count, a nested call only its own builder's line.)
for name in opts.wrap:gmatch("[^,]+") do
  local mod, fn = name:match("^(.+)%.([^.]+)$")
  local ok, M = false, nil
  if mod then ok, M = pcall(require, mod) end
  if not (ok and type(M) == "table" and type(M[fn]) == "function") then usage_error("--wrap: no function " .. name) end
  local b = { name = name, calls = 0, secs = 0, seen = {}, distinct = 0, repeat_secs = 0, repeat_calls = 0, bodies = {}, equal_secs = 0, equal_calls = 0, mut_calls = 0, mut_secs = 0,
    outer_calls = 0, distinct_outer = 0, rep_outer_n = 0, rep_outer_s = 0, eq_outer_n = 0, eq_outer_s = 0, mut_outer = 0 }
  builders[#builders + 1] = b
  local orig, depth = M[fn], 0
  -- The wrapper is installed before the snapshot of the module is taken
  -- below, so that it does not itself count as a mutation.
  M[fn] = function(...)
    if depth > 0 then return orig(...) end
    if not based then
      based = true
      rebaseline()
    end
    depth = depth + 1
    nesting = nesting + 1
    local outermost = nesting == 1
    -- Only the outermost call refreshes the mutation flag: a nested builder
    -- must not change it for the call it runs in.
    if outermost then mutated = mutated_now() end
    local was_mutated = mutated
    local saved_pattern = page_pattern
    if outermost then page_pattern = pattern_of(...) end
    local buf = {}
    in_tool = in_tool + 1
    for n = 1, select("#", ...) do ser((select(n, ...)), buf, 0) buf[#buf + 1] = ";" end
    local key = md5.sumhexa(table.concat(buf))
    in_tool = in_tool - 1
    local t0 = clock()
    local r = table.pack(pcall(orig, ...))
    local dt = clock() - t0
    depth = depth - 1
    nesting = nesting - 1
    page_pattern = saved_pattern
    b.calls = b.calls + 1
    b.secs = b.secs + dt
    if outermost then b.outer_calls = b.outer_calls + 1 end
    if was_mutated then
      b.mut_calls, b.mut_secs = b.mut_calls + 1, b.mut_secs + dt
      if outermost then b.mut_outer = b.mut_outer + 1 end
    else
      if b.seen[key] then
        b.repeat_calls, b.repeat_secs = b.repeat_calls + 1, b.repeat_secs + dt
        if outermost then b.rep_outer_n, b.rep_outer_s = b.rep_outer_n + 1, b.rep_outer_s + dt end
      else
        b.seen[key] = true
        b.distinct = b.distinct + 1
        if outermost then b.distinct_outer = b.distinct_outer + 1 end
        if name == "flora.compose.page" and r[1] and type(r[2]) == "table" and r[2].body then
          in_tool = in_tool + 1
          local okb, body = pcall(r[2].body, r[2])
          in_tool = in_tool - 1
          if okb then
            local bk = md5.sumhexa(body)
            if b.bodies[bk] then
              b.equal_calls, b.equal_secs = b.equal_calls + 1, b.equal_secs + dt
              if outermost then b.eq_outer_n, b.eq_outer_s = b.eq_outer_n + 1, b.eq_outer_s + dt end
            else
              b.bodies[bk] = true
            end
          end
        end
      end
    end
    if not r[1] then error(r[2], 0) end
    return table.unpack(r, 2, r.n)
  end
end
-- The baseline is taken again at the first page's builder call: what a test
-- installs when it loads (a wrapper that logs every fill, say) is how the
-- engine stands for it, not a mutation.
--
-- Paint is the exception: a test wraps Paint.fill and Paint.stroke round a
-- page and restores them after it (pattern_protect, pattern_reach,
-- pattern_matrix), so the first page call runs inside such a wrapper, and
-- taking the paint baseline there would take the wrapper for the engine.
-- Paint's methods are compared through paint_index, taken when the tool
-- starts, and flora.paint's own fields are left as they were then.
rebaseline = function(refresh_paint)
  for _, name in ipairs(WATCHED) do
    local s = snap[name]
    if s then
      s.module = package.loaded[name] or s.module
      if name ~= "flora.paint" then
        s.fields = {}
        for k, v in pairs(s.module) do
          if type(v) ~= "table" then s.fields[k] = v end
        end
      end
    end
  end
  if refresh_paint then
    local idx = paint_mt and paint_mt.__index
    paint_index = {}
    for k, v in pairs(idx or {}) do paint_index[k] = v end
  end
end
rebaseline(true)

-- The items of tests/split.lua: a selected item is open for the rest of its if.
local real_dofile = dofile
dofile = function(path, ...)
  local r = real_dofile(path, ...)
  if path == "tests/split.lua" and type(r) == "table" and r.new then
    local new = r.new
    r.new = function(...)
      local S = new(...)
      local mine, once = S.mine, S.once
      S.mine = function(item)
        local m = mine(item)
        if m then open_item(item, getinfo(2, "Sfl")) end
        return m
      end
      S.once = function(item)
        local m = once(item)
        if m then open_item(item, getinfo(2, "Sfl")) end
        return m
      end
      return S
    end
  end
  return r
end

local cpu0 = clock()
local reported = false
local function report(ended)
  if reported then return end
  reported = true
  debug.sethook()
  local total = clock() - cpu0
  local buf = {}
  local function w(...) buf[#buf + 1] = table.concat({ ... }) end
  w(string.format("test_cost: %s, %.1f s CPU, %s\n", target, total, ended))
  w(string.format("classes (s): layout %.1f, paint %.1f, checks %.1f, mutation %.1f, tool %.1f\n", secs.layout, secs.paint, secs.checks, secs.mutation, secs.tool))
  local pages, distinct, rep_s, rep_n, eq_s, eq_n, mut_n = 0, 0, 0, 0, 0, 0, 0
  for _, b in ipairs(builders) do
    w(string.format("%s: %d calls (%.1f s), %d distinct, %d repeated outside mutation (%.1f s), %d equal-body (%.1f s), %d in mutation (%.1f s)\n",
      b.name, b.calls, b.secs, b.distinct, b.repeat_calls, b.repeat_secs, b.equal_calls, b.equal_secs, b.mut_calls, b.mut_secs))
    pages, distinct = pages + b.outer_calls, distinct + b.distinct_outer
    rep_s, rep_n, eq_s, eq_n, mut_n = rep_s + b.rep_outer_s, rep_n + b.rep_outer_n, eq_s + b.eq_outer_s, eq_n + b.eq_outer_n, mut_n + b.mut_outer
  end
  local function rows(title, tbl, n)
    local t = {}
    for k, v in pairs(tbl) do t[#t + 1] = { k, v } end
    table.sort(t, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    w("\n== " .. title .. "\n")
    for r = 1, math.min(n, #t) do w(string.format("%8.1f s  %s\n", t[r][2], t[r][1])) end
    return t
  end
  rows("phases (items of tests/split.lua; the sweep is the patterns' own)", phases, opts.top)
  local sf = rows("functions of lua/flora and tests, by self", self_f, opts.top)
  local inc = rows("functions of lua/flora, with callees", incl_f, opts.top)
  local text = table.concat(buf)
  if out_file then
    out_file:write(text)
    out_file:close()
  else
    io.stderr:write(text)
  end
  if tsv_file then
    local function top3(t)
      local names = {}
      for n = 1, math.min(3, #t) do names[#names + 1] = string.format("%s %.1f", t[n][1], t[n][2]) end
      return table.concat(names, " | ")
    end
    if tsv_new then
      tsv_file:write("test\tcpu\tpages\tdistinct\trepeat_n\trepeat_s\tequal_n\tequal_s\tmutated_pages\tlayout\tpaint\tchecks\tmutation\ttool\ttop_self\ttop_inclusive\tended\n")
    end
    tsv_file:write(string.format("%s\t%.1f\t%d\t%d\t%d\t%.1f\t%d\t%.1f\t%d\t%.1f\t%.1f\t%.1f\t%.1f\t%.1f\t%s\t%s\t%s\n",
      target, total, pages, distinct, rep_n, rep_s, eq_n, eq_s, mut_n, secs.layout, secs.paint, secs.checks, secs.mutation, secs.tool,
      top3(sf), top3(inc), ended))
    tsv_file:close()
  end
end

local exit = os.exit
rawset(os, "exit", function(code, ...)
  report("ended by os.exit(" .. tostring(code == nil and true or code) .. ")")
  return exit(code, ...)
end)

arg = { [0] = target }
debug.sethook(hook, "", opts.period)
last = clock()
local ok, err = pcall(chunk)
debug.sethook()
report(ok and "completed" or "stopped by an error")
if not ok then
  io.stderr:write(tostring(err), "\n")
  exit(1)
end
