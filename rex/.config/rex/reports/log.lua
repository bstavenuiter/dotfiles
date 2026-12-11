local M = {}

local STATE_DIR = os.getenv("HOME") .. "/.local/state/rex-cockpit/"
local OPENED = { "time", "rex_session", "key", "folder", "claude_session" }
local FINISHED = { "time", "rex_session", "key", "folder", "claude_session", "topic" }

local function read(name, fields, from, to)
  local rows = {}
  local file = io.open(STATE_DIR .. name)
  if file == nil then return rows end
  for line in file:lines() do
    local values = {}
    for value in (line .. "\t"):gmatch("([^\t]*)\t") do values[#values + 1] = value end
    local time = tonumber(values[1])
    if time and time >= from and time < to then
      local row = {}
      for i, field in ipairs(fields) do row[field] = values[i] or "" end
      row.time = time
      rows[#rows + 1] = row
    end
  end
  file:close()
  return rows
end

function M.opened(from, to)
  return read("opened.tsv", OPENED, from, to)
end

function M.finished(from, to)
  return read("finished.tsv", FINISHED, from, to)
end

return M
