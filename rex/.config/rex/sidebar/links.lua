local kinds = require("sidebar.kinds")

local M = {}

local HOME = os.getenv("HOME")
local STATE_DIR = HOME .. "/.local/state/rex-cockpit"
local CLAUDE_SESSIONS = STATE_DIR .. "/claude-sessions.json"
local ENV = { PATH = "/opt/homebrew/bin:/usr/local/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin") }
local FILTER = [[select(.type=="assistant") | .timestamp as $t | .message.content[]? | select(.type=="text") | .text
  | scan("https?://[^\\s<>\"'`()\\[\\]{}|\\\\^]+") | "\($t)\t\(.)"]]
local SCRIPT = [[f="$1"; [ -f "$f" ] || f=$(ls -t "$2"/*.jsonl 2>/dev/null | head -1); [ -n "$f" ] || exit 0; exec jq -r "$3" "$f"]]

local job

local function cache_path(name)
  return STATE_DIR .. "/links-" .. name .. ".json"
end

local function read_json(path)
  local file = io.open(path)
  if file == nil then return nil end
  local ok, value = pcall(rex.json.decode, file:read("*a"))
  file:close()
  return ok and type(value) == "table" and value or nil
end

local function projects_dir(folder)
  return HOME .. "/.claude/projects/" .. folder:gsub("[^%w]", "-")
end

local function transcript(key)
  local sessions = key and read_json(CLAUDE_SESSIONS)
  local entry = sessions and sessions[key]
  if type(entry) ~= "table" or entry.session_id == nil or entry.cwd == nil then return "" end
  return projects_dir(entry.cwd) .. "/" .. entry.session_id .. ".jsonl"
end

local UTC_OFFSET = os.time() - os.time(os.date("!*t"))

local function epoch(text)
  local y, mo, d, h, mi, s = text:match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  if y == nil then return 0 end
  return os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = s }) + UTC_OFFSET
end

function M.name(folder, key)
  return key or folder:gsub("[^%w]", "-")
end

local function command(folder, key)
  return { "sh", "-c", SCRIPT, "sh", transcript(key), projects_dir(folder), FILTER }
end

local function parse(stdout)
  local seen = {}
  for when, url in stdout:gmatch("([^\t\n]+)\t([^\n]+)") do
    url = url:gsub("[%.,;:!%?%*_]+$", "")
    if #url > #"https://" then
      seen[url] = math.max(seen[url] or 0, epoch(when))
    end
  end
  return seen
end

function M.fetch(folder, key)
  if job ~= nil then return end
  job = {
    name   = M.name(folder, key),
    handle = rex.exec.start(command(folder, key), { env = ENV, timeout = 30, detach = true }),
  }
end

function M.collect()
  if job == nil or (job.handle and job.handle:running()) then return false end
  local name, result = job.name, job.handle and job.handle:wait()
  job = nil
  if result == nil or not result.ok then return false end
  local seen = parse(result.stdout)
  rex.exec({ "mkdir", "-p", STATE_DIR }, { timeout = 5 })
  local file = io.open(cache_path(name), "w")
  if file == nil then return false end
  file:write(rex.json.encode(seen))
  file:close()
  return true
end

function M.newest(folder, key)
  local result = rex.exec(command(folder, key), { env = ENV, timeout = 10 })
  local newest, newest_time
  for url, when in pairs(parse((result and result.stdout) or "")) do
    if newest_time == nil or when > newest_time then newest, newest_time = url, when end
  end
  return newest
end

local function decode(text)
  return (text:gsub("%+", " "):gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function new_merge_request_branch(url)
  local query = url:match("/%-/merge_requests/new%?(.*)$")
  if query == nil then return nil end
  for pair in query:gmatch("[^&]+") do
    local name, value = pair:match("^([^=]*)=(.*)$")
    if name and decode(name) == "merge_request[source_branch]" then return decode(value) end
  end
end

local function listed(url, for_you_rows)
  for _, row in ipairs(for_you_rows) do
    if row.url and url:sub(1, #row.url) == row.url then
      local rest = url:sub(#row.url + 1)
      if rest == "" or rest:match("^[/#?]") then return true end
    end
  end
  return false
end

local function made(url, for_you_rows)
  local branch = new_merge_request_branch(url)
  if branch == nil then return false end
  for _, row in ipairs(for_you_rows) do
    if row.branch == branch then return true end
  end
  return false
end

function M.rows(folder, key, for_you_rows)
  local rows = {}
  for url, mtime in pairs(read_json(cache_path(M.name(folder, key))) or {}) do
    if not listed(url, for_you_rows) and not made(url, for_you_rows) then
      local _, title = kinds.describe(url)
      rows[#rows + 1] = { title = title, mtime = mtime, path = url, url = url }
    end
  end
  table.sort(rows, function(a, b) return a.mtime > b.mtime end)
  return rows
end

return M
