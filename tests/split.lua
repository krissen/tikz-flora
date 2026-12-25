-- A test too heavy for one file, split across several (test_X_1.lua,
-- test_X_2.lua, ...): each part runs its share of the sweep and of the
-- checks, and every item of the whole runs in exactly one part, so the
-- parts together make the checks the whole made.
--
--   local S = dofile("tests/split.lua").new(part, parts, suite)
--   S.run("mutant:no keep", function() ... end)
--
-- An item wraps its own work, so that its time is its own. The items of a
-- suite, with the CPU seconds each weighs, are its lines of
-- tests/split_weights.tsv (suite, item, seconds), which
-- tools/split_log.py weights writes from logged runs. They are given to
-- the parts heaviest first, each to the part with the least so far, so the
-- plan is the same in every part. An item that is not listed is an error:
-- a new mutation or pattern gets a line there, its seconds a guess until
-- the next logged run. Items that are not worth a place of their own are
-- run by part 1 (S.once).
--
-- FLORA_SPLIT_LIST=1 names, on stderr, each item this part runs, so that
-- the parts' lists can be compared with the whole's (parts = 1).
--
-- FLORA_SPLIT_LOG=FILE adds to FILE, tab-separated: "time", suite, item,
-- CPU seconds for each item run; "fail", suite, mutation, failure for each
-- failure a mutation gave (S.caught); and "checks", suite, part, how many
-- checks the part made. tools/split_log.py compares two such logs.
local Split = {}

local WEIGHTS = "tests/split_weights.tsv"

local function weights_of(suite)
  local items = {}
  for line in io.lines(WEIGHTS) do
    local s, item, seconds = line:match("^([^\t]+)\t([^\t]+)\t([%d.]+)$")
    assert(s, "split: not a line of " .. WEIGHTS .. ": " .. line)
    if s == suite then items[#items + 1] = { item, tonumber(seconds) } end
  end
  return items
end

-- A test that is not split (parts = 1) and only wants S.caught names no
-- items: its suite has no lines.
function Split.new(part, parts, suite)
  local load, owner = {}, {}
  for i = 1, parts do load[i] = 0 end
  local items = weights_of(suite)
  for _, w in ipairs(items) do
    assert(owner[w[1]] == nil, "split: " .. w[1] .. " is listed twice")
    owner[w[1]] = false
  end
  table.sort(items, function(a, b)
    if a[2] ~= b[2] then return a[2] > b[2] end
    return a[1] < b[1]
  end)
  for _, w in ipairs(items) do
    local best = 1
    for i = 2, parts do if load[i] < load[best] then best = i end end
    owner[w[1]] = best
    load[best] = load[best] + w[2]
  end
  local S = { part = part, parts = parts, first = part == 1, load = load }
  local list = os.getenv("FLORA_SPLIT_LIST")
  local verbose = os.getenv("FLORA_MATRIX_VERBOSE")
  local path = os.getenv("FLORA_SPLIT_LOG")
  local out = path and assert(io.open(path, "a"))
  -- Unbuffered: a line is one write, so parts that run at once can share FILE.
  if out then out:setvbuf("no") end
  local function log(kind, what, value)
    if out then out:write(table.concat({ kind, suite, what, (value:gsub("%s", " ")) }, "\t") .. "\n") end
  end
  local ran = {}

  -- Runs `fn` when the item is this part's.
  function S.run(item, fn)
    local o = owner[item]
    if o == nil then error("split: no weight for " .. suite .. " " .. item .. " in " .. WEIGHTS, 2) end
    if ran[item] then error("split: " .. item .. " is run twice", 2) end
    ran[item] = true
    if o ~= part then return end
    if list then io.stderr:write(string.format("SPLIT part %d: %s\n", part, item)) end
    local t0 = os.clock()
    fn()
    log("time", item, string.format("%.1f", os.clock() - t0))
  end

  -- The proof that a sweep sees mutation `what`: the failures it gave, of
  -- which there must be one (or, with `hits`, one that names the invariant
  -- broken: how many do); nil when the sweep stopped with an error.
  function S.caught(H, what, failures, msg, hits)
    for _, f in ipairs(failures or {}) do
      log("fail", what, type(f) == "table" and table.concat(f, " | ") or f)
    end
    local n = failures and (hits or #failures) or -1
    H.check(n > 0, msg)
    if verbose then print(string.format("mutation %s: %d of %d failures", what, n, failures and #failures or -1)) end
  end

  -- A check that every part makes on its own share (that its sweep had the
  -- cells it should): part 1 counts it, the others only report it when it
  -- fails, so the whole makes it once.
  function S.check(H, cond, msg)
    if S.first then H.check(cond, msg) elseif not cond then H.check(false, msg) end
  end

  -- At the end of the test: every item given to this part was asked for. An
  -- item that nothing in the test asks about would be run by no part.
  function S.finish(H)
    local lost = {}
    for item, o in pairs(owner) do
      if o == part and not ran[item] then lost[#lost + 1] = item end
    end
    table.sort(lost)
    for _, item in ipairs(lost) do H.check(false, "split: nothing in the test runs " .. item) end
    log("checks", tostring(part), tostring(H.checks))
  end

  -- Items run by part 1 only (checks too small to weigh).
  function S.once(item)
    if list and S.first then io.stderr:write(string.format("SPLIT part %d: %s\n", part, item)) end
    return S.first
  end

  return S
end

return Split
