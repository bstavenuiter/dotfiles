local log = require("reports.log")
local beads = require("meta.beads")

local M = {}

local ENV = { PATH = "/opt/homebrew/bin:/usr/local/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin") }
local ESC = "\27"

M.STATS = {
  { id = "mrs_opened",      name = "MRs opened",      color = ESC .. "[32m" },
  { id = "mrs_merged",      name = "MRs merged",      color = ESC .. "[35m" },
  { id = "sessions_opened", name = "Sessions opened", color = ESC .. "[34m" },
  { id = "sessions_done",   name = "Sessions done",   color = ESC .. "[38;5;208m" },
  { id = "jira_created",    name = "Jira created",    color = ESC .. "[33m" },
  { id = "jira_done",       name = "Jira done",       color = ESC .. "[36m" },
  { id = "rex_created",     name = "REX created",     color = ESC .. "[38;5;211m" },
  { id = "rex_done",        name = "REX done",        color = ESC .. "[38;5;141m" },
}

function M.bounds(start, days)
  local bounds = {}
  for i = 0, days do
    bounds[i + 1] = os.time({ year = start.year, month = start.month, day = start.day + i, hour = 0 })
  end
  return bounds
end

local function day_of(bounds, at)
  for i = 1, #bounds - 1 do
    if at >= bounds[i] and at < bounds[i + 1] then return i end
  end
end

local function per_day(bounds, moments)
  local days = {}
  for i = 1, #bounds - 1 do days[i] = 0 end
  for _, at in ipairs(moments) do
    local i = day_of(bounds, at)
    if i then days[i] = days[i] + 1 end
  end
  return days
end

local UTC_OFFSET = os.time() - os.time(os.date("!*t"))

local function epoch(text, utc)
  local y, mo, d, h, mi, s = text:match("^(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)")
  if y == nil then return nil end
  local local_time = os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = s })
  return utc and local_time + UTC_OFFSET or local_time
end

local function rex_tickets(bounds)
  local issues, err = beads.list()
  if issues == nil then return nil, nil, err end
  local created, done = {}, {}
  for _, issue in ipairs(issues) do
    created[#created + 1] = epoch(issue.created_at or "", true)
    if issue.status == "closed" then done[#done + 1] = epoch(issue.closed_at or "", true) end
  end
  return per_day(bounds, created), per_day(bounds, done)
end

local function sessions(bounds)
  local from, to = bounds[1], bounds[#bounds]
  local opened = {}
  for _, row in ipairs(log.opened(from, to)) do opened[#opened + 1] = row.time end
  local done, seen = {}, {}
  for _, row in ipairs(log.finished(from, to)) do
    local id = row.claude_session ~= "" and row.claude_session or row.rex_session
    local key = tostring(day_of(bounds, row.time)) .. " " .. id
    if not seen[key] then
      seen[key] = true
      done[#done + 1] = row.time
    end
  end
  return per_day(bounds, opened), per_day(bounds, done)
end

local function set(results, id, days, err)
  results[id] = days and { days = days } or { error = err }
end

function M.count_local(bounds, results)
  local opened, done = sessions(bounds)
  set(results, "sessions_opened", opened)
  set(results, "sessions_done", done)
  local rex_created, rex_done, err = rex_tickets(bounds)
  set(results, "rex_created", rex_created, err)
  set(results, "rex_done", rex_done, err)
end

local function start(argv)
  local handle, err = rex.exec.start(argv, { env = ENV, timeout = 60, detach = true })
  return { handle = handle, err = err }
end

local JIRA_EACH_QUERY = [[
columns=$1
shift
for jql in "$@"; do
  if ! out=$(jira issue list -q "$jql" --plain --no-headers --delimiter "|" --columns "$columns" --paginate 0:100 2>&1); then
    case $out in *"No result found"*) continue ;; esac
    printf '%s\n' "$out" >&2
    exit 1
  fi
  printf '%s\n' "$out"
done
]]

local function month_windows(first, last)
  local windows, from = {}, first
  while from < last do
    local t = os.date("*t", from)
    local to = math.min(os.time({ year = t.year, month = t.month + 1, day = 1, hour = 0 }), last)
    windows[#windows + 1] = { os.date("%Y-%m-%d", from), os.date("%Y-%m-%d", to) }
    from = to
  end
  return windows
end

local function jira(bounds, column, query)
  local argv = { "sh", "-c", JIRA_EACH_QUERY, "sh", "key," .. column }
  for _, window in ipairs(month_windows(bounds[1], bounds[#bounds])) do
    argv[#argv + 1] = query(window[1], window[2])
  end
  return start(argv)
end

local function problem(name, done)
  if done.timed_out then return name .. ": no answer within 60 seconds" end
  local text = (done.stderr ~= "" and done.stderr or done.stdout):gsub("\27%[[%d;]*m", "")
  local line = text:match("[^\n]*%S[^\n]*") or ("exit " .. done.code)
  return name .. ": " .. line:gsub("^%s*", ""):gsub("^✗%s*", "")
end

local function merge_requests(bounds, done)
  local ok, mrs = pcall(rex.json.decode, (done.stdout:match("%[.*") or ""):gsub("%]%s*%[", ","))
  if not ok or type(mrs) ~= "table" then return nil, "GitLab: unreadable answer" end
  local opened, merged = {}, {}
  for _, mr in ipairs(mrs) do
    opened[#opened + 1] = epoch(mr.created_at or "", true)
    if type(mr.merged_at) == "string" then merged[#merged + 1] = epoch(mr.merged_at, true) end
  end
  return per_day(bounds, opened), per_day(bounds, merged)
end

local function jira_days(bounds, done)
  if not done.ok then
    if (done.stdout .. done.stderr):find("No result found", 1, true) then return per_day(bounds, {}) end
    return nil, problem("Jira", done)
  end
  local moments = {}
  for line in done.stdout:gmatch("[^\n]+") do
    local key, at = line:match("^%s*([^|]-)%s*|%s*(.-)%s*$")
    if key and key:match("^%u[%u%d]*%-%d+$") then moments[#moments + 1] = epoch(at, false) end
  end
  return per_day(bounds, moments)
end

local REMOTE = {
  mrs = function(bounds, results, done)
    local opened, merged
    if done.ok then
      opened, merged = merge_requests(bounds, done)
    else
      merged = problem("GitLab", done)
    end
    if opened == nil then
      set(results, "mrs_opened", nil, merged)
      set(results, "mrs_merged", nil, merged)
      return
    end
    set(results, "mrs_opened", opened)
    set(results, "mrs_merged", merged)
  end,
  jira_created = function(bounds, results, done) set(results, "jira_created", jira_days(bounds, done)) end,
  jira_done = function(bounds, results, done) set(results, "jira_done", jira_days(bounds, done)) end,
}

function M.stop(jobs)
  for _, job in pairs(jobs) do
    if job.handle and job.handle:running() then job.handle:kill() end
  end
end

function M.count_remote(bounds, results)
  for _, id in ipairs({ "mrs_opened", "mrs_merged", "jira_created", "jira_done" }) do results[id] = nil end
  local since = os.date("!%Y-%m-%dT%H:%M:%SZ", bounds[1])
  return {
    mrs = start({
      "glab", "api", "--paginate",
      "merge_requests?scope=created_by_me&state=all&updated_after=" .. since .. "&per_page=100",
    }),
    jira_created = jira(bounds, "created", function(from, to)
      return 'reporter = currentUser() AND created >= "' .. from .. '" AND created < "' .. to .. '"'
    end),
    jira_done = jira(bounds, "updated", function(from, to)
      return 'assignee = currentUser() AND statusCategory = Done AND statusCategoryChangedDate >= "' .. from
        .. '" AND statusCategoryChangedDate < "' .. to .. '"'
    end),
  }
end

function M.collect(bounds, results, jobs)
  local changed = false
  for name, job in pairs(jobs) do
    if job.handle == nil then
      REMOTE[name](bounds, results, { ok = false, code = -1, stdout = "", stderr = tostring(job.err) })
      jobs[name], changed = nil, true
    elseif not job.handle:running() then
      REMOTE[name](bounds, results, job.handle:wait())
      jobs[name], changed = nil, true
    end
  end
  return changed
end

return M
