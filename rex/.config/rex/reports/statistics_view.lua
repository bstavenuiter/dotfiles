local root = debug.getinfo(1, "S").source:match("^@?(.*)/reports/statistics_view%.lua$")
package.path = root .. "/?.lua;" .. package.path
local log = require("reports.log")

local DAYS = 30
local ENV = { PATH = "/opt/homebrew/bin:/usr/local/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin") }
local TICKETS = "rex-cockpit/tickets/REX-*.md"

local ESC = "\27"
local RESET, BOLD, DIM, RED = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[31m"
local LEVELS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }

local STATS = {
  { id = "mrs_opened",      name = "MRs opened",      color = ESC .. "[32m" },
  { id = "mrs_merged",      name = "MRs merged",      color = ESC .. "[35m" },
  { id = "sessions_opened", name = "Sessions opened", color = ESC .. "[34m" },
  { id = "sessions_done",   name = "Sessions done",   color = ESC .. "[38;5;208m" },
  { id = "jira_created",    name = "Jira created",    color = ESC .. "[33m" },
  { id = "jira_done",       name = "Jira done",       color = ESC .. "[36m" },
  { id = "rex_created",     name = "REX created",     color = ESC .. "[38;5;211m" },
  { id = "rex_done",        name = "REX done",        color = ESC .. "[38;5;141m" },
}

local results = {}
local bounds = {}
local jobs = {}
local columns, rows = 80, 24

local function compute_bounds()
  local today = os.date("*t")
  bounds = {}
  for i = 0, DAYS do
    bounds[i + 1] = os.time({ year = today.year, month = today.month, day = today.day - DAYS + 1 + i, hour = 0 })
  end
end

local function per_day(moments)
  local days = {}
  for i = 1, DAYS do days[i] = 0 end
  for _, at in ipairs(moments) do
    for i = 1, DAYS do
      if at >= bounds[i] and at < bounds[i + 1] then
        days[i] = days[i] + 1
        break
      end
    end
  end
  return days
end

local function day_of(at)
  for i = 1, DAYS do
    if at >= bounds[i] and at < bounds[i + 1] then return i end
  end
end

local UTC_OFFSET = os.time() - os.time(os.date("!*t"))

local function epoch(text, utc)
  local y, mo, d, h, mi, s = text:match("^(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)")
  if y == nil then return nil end
  local local_time = os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = s })
  return utc and local_time + UTC_OFFSET or local_time
end

local function main_checkout()
  local r = rex.exec({ "git", "-C", root, "rev-parse", "--path-format=absolute", "--git-common-dir" }, { timeout = 5 })
  if r and r.ok then return (r.stdout:gsub("%s+$", ""):gsub("/[^/]+$", "")) end
end

local function git_log(args)
  local repo = main_checkout()
  if repo == nil then return nil, "git: no main checkout" end
  local argv = { "git", "-C", repo, "log", "--since=@" .. bounds[1] }
  for _, arg in ipairs(args) do argv[#argv + 1] = arg end
  local r, err = rex.exec(argv, { timeout = 10 })
  if r == nil then return nil, "git: " .. tostring(err) end
  if not r.ok then return nil, "git log: " .. (r.stderr:match("[^\n]+") or "failed") end
  return r.stdout
end

local function rex_created()
  local out, err = git_log({ "--format=%x00%ct", "--name-only", "--diff-filter=A", "--", TICKETS })
  if out == nil then return nil, err end
  local moments = {}
  for commit in out:gmatch("%z([^%z]*)") do
    local at = tonumber(commit:match("^(%d+)"))
    for _ in commit:gmatch("\n(rex%-cockpit/tickets/REX%-%d+%.md)") do
      moments[#moments + 1] = at
    end
  end
  return per_day(moments)
end

local function rex_done()
  local out, err = git_log({ "--format=%x00%ct", "-p", "--unified=0", "-G^Status: done", "--", TICKETS })
  if out == nil then return nil, err end
  local done = {}
  for commit in out:gmatch("%z([^%z]*)") do
    local at, file = tonumber(commit:match("^(%d+)")), nil
    for line in commit:gmatch("[^\n]+") do
      file = line:match("^%+%+%+ b/(.+)$") or file
      if file and line:match("^%+Status:%s*done%s*$") then done[file] = at end
    end
  end
  local moments = {}
  for _, at in pairs(done) do moments[#moments + 1] = at end
  return per_day(moments)
end

local function sessions()
  local from, to = bounds[1], bounds[DAYS + 1]
  local opened = {}
  for _, row in ipairs(log.opened(from, to)) do opened[#opened + 1] = row.time end
  local done, seen = {}, {}
  for _, row in ipairs(log.finished(from, to)) do
    local id = row.claude_session ~= "" and row.claude_session or row.rex_session
    local key = tostring(day_of(row.time)) .. " " .. id
    if not seen[key] then
      seen[key] = true
      done[#done + 1] = row.time
    end
  end
  return per_day(opened), per_day(done)
end

local function set(id, days, err)
  results[id] = days and { days = days } or { error = err }
end

local function count_local()
  local opened, done = sessions()
  set("sessions_opened", opened)
  set("sessions_done", done)
  set("rex_created", rex_created())
  set("rex_done", rex_done())
end

local function start(argv)
  local handle, err = rex.exec.start(argv, { env = ENV, timeout = 60, detach = true })
  return { handle = handle, err = err }
end

local function jira(jql, column)
  return start({
    "jira", "issue", "list", "-q", jql, "--plain", "--no-headers",
    "--delimiter", "|", "--columns", "key," .. column, "--paginate", "0:100",
  })
end

local function problem(name, done)
  if done.timed_out then return name .. ": no answer within 60 seconds" end
  local text = (done.stderr ~= "" and done.stderr or done.stdout):gsub("\27%[[%d;]*m", "")
  local line = text:match("[^\n]*%S[^\n]*") or ("exit " .. done.code)
  return name .. ": " .. line:gsub("^%s*", ""):gsub("^✗%s*", "")
end

local function merge_requests(done)
  local ok, mrs = pcall(rex.json.decode, (done.stdout:match("%[.*") or ""):gsub("%]%s*%[", ","))
  if not ok or type(mrs) ~= "table" then return nil, "GitLab: unreadable answer" end
  local opened, merged = {}, {}
  for _, mr in ipairs(mrs) do
    opened[#opened + 1] = epoch(mr.created_at or "", true)
    if type(mr.merged_at) == "string" then merged[#merged + 1] = epoch(mr.merged_at, true) end
  end
  return per_day(opened), per_day(merged)
end

local function jira_days(done)
  if not done.ok then
    if (done.stdout .. done.stderr):find("No result found", 1, true) then return per_day({}) end
    return nil, problem("Jira", done)
  end
  local moments = {}
  for line in done.stdout:gmatch("[^\n]+") do
    local key, at = line:match("^%s*([^|]-)%s*|%s*(.-)%s*$")
    if key and key:match("^%u[%u%d]*%-%d+$") then moments[#moments + 1] = epoch(at, false) end
  end
  return per_day(moments)
end

local REMOTE = {
  mrs = function(done)
    local opened, merged
    if done.ok then
      opened, merged = merge_requests(done)
    else
      merged = problem("GitLab", done)
    end
    if opened == nil then
      set("mrs_opened", nil, merged)
      set("mrs_merged", nil, merged)
      return
    end
    set("mrs_opened", opened)
    set("mrs_merged", merged)
  end,
  jira_created = function(done) set("jira_created", jira_days(done)) end,
  jira_done = function(done) set("jira_done", jira_days(done)) end,
}

local function count_remote()
  for _, job in pairs(jobs) do
    if job.handle and job.handle:running() then job.handle:kill() end
  end
  for _, id in ipairs({ "mrs_opened", "mrs_merged", "jira_created", "jira_done" }) do results[id] = nil end
  local since = os.date("!%Y-%m-%dT%H:%M:%SZ", bounds[1])
  jobs = {
    mrs = start({
      "glab", "api", "--paginate",
      "merge_requests?scope=created_by_me&state=all&updated_after=" .. since .. "&per_page=100",
    }),
    jira_created = jira("reporter = currentUser() AND created >= -" .. DAYS .. "d", "created"),
    jira_done = jira(
      "assignee = currentUser() AND statusCategory = Done AND statusCategoryChangedDate >= -" .. DAYS .. "d",
      "updated"
    ),
  }
end

local function collect()
  local changed = false
  for name, job in pairs(jobs) do
    if job.handle == nil then
      REMOTE[name]({ ok = false, code = -1, stdout = "", stderr = tostring(job.err) })
      jobs[name], changed = nil, true
    elseif not job.handle:running() then
      REMOTE[name](job.handle:wait())
      jobs[name], changed = nil, true
    end
  end
  return changed
end

local function chars(text)
  local n = 0
  for _ in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
  return n
end

local function pad(text, width)
  return text .. string.rep(" ", math.max(0, width - chars(text)))
end

local function total(days, last)
  local sum = 0
  for i = DAYS - last + 1, DAYS do sum = sum + days[i] end
  return sum
end

local LABEL = 17

local function day_width()
  return math.max(1, math.min(3, math.floor((columns - LABEL - 26) / DAYS)))
end

local function bar(days, color, width)
  local max = 0
  for _, n in ipairs(days) do max = math.max(max, n) end
  local out = {}
  for _, n in ipairs(days) do
    if n == 0 then
      out[#out + 1] = DIM .. string.rep("·", width) .. RESET
    else
      local level = LEVELS[math.max(1, math.ceil(n / max * #LEVELS))]
      out[#out + 1] = color .. string.rep(level, width) .. RESET
    end
  end
  return table.concat(out)
end

local function line_of(stat, width)
  local result = results[stat.id]
  local label = " " .. stat.color .. BOLD .. pad(stat.name, LABEL - 1) .. RESET
  if result == nil then
    return label .. DIM .. "counting…" .. RESET
  elseif result.error then
    return label .. RED .. result.error .. RESET
  end
  local days = result.days
  return label .. bar(days, stat.color, width)
    .. string.format("   week %s%3d%s   today %s%3d%s", stat.color, total(days, 7), RESET, stat.color, days[DAYS], RESET)
end

local function render()
  local width = day_width()
  local from = os.date("%d %b", bounds[1])
  local busy = next(jobs) ~= nil and (DIM .. "   GitLab and Jira counting…" .. RESET) or ""
  local out = {
    ESC .. "[H",
    " " .. BOLD .. "Statistics" .. RESET .. DIM .. "  last " .. DAYS .. " days, " .. from .. " to today" .. RESET .. busy,
    "",
  }
  for _, stat in ipairs(STATS) do
    out[#out + 1] = line_of(stat, width)
    out[#out + 1] = ""
  end
  local axis_width = DAYS * width
  out[#out + 1] = string.rep(" ", LABEL) .. DIM .. pad(from, axis_width - 5) .. "today" .. RESET
  out[#out + 1] = ""
  out[#out + 1] = DIM .. " r count again · q close" .. RESET
  io.write(table.concat(out, ESC .. "[K\r\n") .. ESC .. "[K" .. ESC .. "[J")
  io.flush()
end

local function refresh()
  compute_bounds()
  count_local()
  count_remote()
  render()
end

local function quit()
  for _, job in pairs(jobs) do
    if job.handle and job.handle:running() then job.handle:kill() end
  end
  io.write(ESC .. "[?25h" .. ESC .. "[?1049l")
  io.flush()
  rex.exec({ "sh", "-c", "stty sane </dev/tty" }, { timeout = 5 })
  rex.stop(0)
end

local function on_input(data)
  rex.after(0, function()
    for key in data:gmatch(".") do
      if key == "q" then return quit() end
      if key == "r" then refresh() end
    end
  end)
end

local function measure()
  local size = rex.block.call("com.superlogical.terminal", "size", { block_id = rex.block_id })
  if size and (size.columns ~= columns or size.rows ~= rows) then
    columns, rows = size.columns, size.rows
    return true
  end
  return false
end

assert(rex.exec.start(
  { "sh", "-c", "stty -icanon -echo min 1 </dev/tty; exec dd bs=1 </dev/tty 2>/dev/null" },
  { stdout = on_input }
))

measure()

rex.after(0.1, function()
  io.write(ESC .. "[?1049h" .. ESC .. "[?25l" .. ESC .. "[2J")
  refresh()
end)

rex.every(0.3, function()
  local resized = measure()
  if collect() or resized then render() end
end)
