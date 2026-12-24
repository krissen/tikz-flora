-- Reads \florasetup key lists on stdin, one a line, and prints those the
-- engine refuses (tests/link.mjs; run from the repository root).
package.path = "lua/?.lua;" .. package.path
local Settings = require("flora.settings")
local Look = require("flora.gilt_look")
for line in io.lines() do
  local ok, err = pcall(function()
    local t = Settings.parse(line)
    -- The look's keys are held to each other where the page is painted.
    Look.resolve(t.giltenv or "studio", t.giltlook)
  end)
  if not ok then print(line .. "  ->  " .. tostring(err)) end
end
