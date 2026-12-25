-- Which pages of a sweep are painted, where the engine paints some of them
-- alike. The rules are held by tests/test_pattern_same.lua, which fails
-- when the engine leaves one; docs/testing.md, "Pages painted once".
local M = {}

-- The grounds of `list` to sweep pattern `p` over on backdrop `bd`
-- ("light" or "dark"; nil when each page is painted on both and the two
-- are compared): the first of those that paint the same page. For a field,
-- not a perimeter band: there auto follows the cells under edge=cell.
function M.grounds(p, list, bd)
  local out, seen = {}, {}
  for _, g in ipairs(list) do
    local page = g
    if not p.ground then page = "off"
    elseif g == "on" or g == "auto" and bd == "dark" then page = "panel"
    elseif g == "auto" and bd == "light" then page = "off" end
    if not seen[page] then seen[page] = true; out[#out + 1] = g end
  end
  return out
end

-- The backdrops to sweep pattern `p` over in a sweep that reads the plan
-- and the warnings only, not the colours.
function M.backdrops(p)
  return p.ground and { "light", "dark" } or { "light" }
end

-- `list` without the edge left out (false), which in a band is the
-- pattern's own edge written out.
function M.edges(list)
  local out = {}
  for _, e in ipairs(list) do if e then out[#out + 1] = e end end
  return out
end

-- The values of the sweep's `list` that `keep` names (all without it), for
-- a mutation swept over fewer pages than the sweep: it must break pages the
-- sweep paints, so a value the sweep no longer has is an error.
function M.only(list, keep)
  if not keep then return list end
  local out, has = {}, {}
  for _, v in ipairs(list) do has[v] = true end
  for _, v in ipairs(keep) do
    if not has[v] then error("the sweep no longer has " .. tostring(v), 2) end
    out[#out + 1] = v
  end
  return out
end

return M
