local log = require("reports.log")
local for_you = require("sidebar.for_you")

local M = {}

local HOME = os.getenv("HOME")
local ENV = { PATH = "/opt/homebrew/bin:/usr/local/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin") }
local MODULE_DIR = debug.getinfo(1, "S").source:match("^@?(.*)/today/sources%.lua$")
local UTC_OFFSET = os.time() - os.time(os.date("!*t"))

function M.day_start(offset)
  local now = os.date("*t")
  return os.time({ year = now.year, month = now.month, day = now.day + offset, hour = 0 })
end

local function epoch(text, utc)
  local y, mo, d, h, mi, s = (text or ""):match("^(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)")
  if y == nil then return nil end
  local local_time = os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = s })
  return utc and local_time + UTC_OFFSET or local_time
end

local function newest_first(rows)
  table.sort(rows, function(a, b) return a.at > b.at end)
  return rows
end

local function main_checkout()
  local r = rex.exec({ "git", "rev-parse", "--path-format=absolute", "--git-common-dir" }, { cwd = MODULE_DIR, timeout = 5 })
  return r and r.ok and (r.stdout:gsub("%s+$", ""):gsub("/%.git$", "")) or nil
end

local function read(path)
  local file = io.open(path)
  if file == nil then return "" end
  local text = file:read("*a")
  file:close()
  return text
end

function M.rex_tickets(since, before)
  local root = main_checkout()
  if root == nil then return {}, "REX: no git checkout found" end
  local r = rex.exec({
    "git", "-C", root, "log", "HEAD", "--since=@" .. since, "--until=@" .. before,
    "--format=%x00%ct", "--name-only", "-G^Status: done", "--", "rex-cockpit/tickets/",
  }, { timeout = 10 })
  if r == nil or not r.ok then return {}, "REX: git log failed" end
  local rows, seen = {}, {}
  for commit in r.stdout:gmatch("%z([^%z]*)") do
    local at = tonumber(commit:match("^%s*(%d+)"))
    for key in commit:gmatch("rex%-cockpit/tickets/(REX%-%d+)%.md") do
      local text = read(root .. "/rex-cockpit/tickets/" .. key .. ".md")
      if at and not seen[key] and text:match("\nStatus: done") then
        seen[key] = true
        rows[#rows + 1] = {
          kind = "REX", key = key, at = at,
          title = text:match("^# REX%-%d+: ([^\n]+)") or key,
        }
      end
    end
  end
  return newest_first(rows)
end

function M.sessions(since, before)
  local last = {}
  for _, row in ipairs(log.finished(since, before)) do
    last[row.rex_session] = row
  end
  local rows = {}
  for session_id, row in pairs(last) do
    local folder = row.folder:gsub("^" .. HOME .. "/code/", ""):gsub("^" .. HOME, "~")
    rows[#rows + 1] = {
      kind = "Claude", key = row.key ~= "" and row.key or nil, at = row.time, session_id = session_id,
      title = row.topic ~= "" and row.topic or (row.folder:match("([^/]+)$") or folder),
      detail = row.key ~= "" and (row.key .. " · " .. folder) or folder,
    }
  end
  return newest_first(rows)
end

local function utc_time(at)
  return os.date("!%Y-%m-%dT%H:%M:%SZ", at)
end

local function start(argv)
  return rex.exec.start(argv, { env = ENV, timeout = 60, detach = true })
end

function M.start_remote(offset)
  local jql = "assignee = currentUser() AND statusCategory = Done"
    .. (" AND statusCategoryChangedDate >= startOfDay(%d) AND statusCategoryChangedDate < startOfDay(%d)"):format(offset, offset + 1)
  return {
    since   = M.day_start(offset),
    before = M.day_start(offset + 1),
    mrs     = start({ "glab", "api", "merge_requests?scope=created_by_me&state=all&per_page=100&updated_after="
      .. utc_time(M.day_start(offset)) }),
    tickets = start({
      "jira", "issue", "list", "-q", jql, "--plain", "--no-headers",
      "--delimiter", "|", "--columns", "key,updated,status,summary",
    }),
  }
end

function M.running(jobs)
  return (jobs.mrs and jobs.mrs:running()) or (jobs.tickets and jobs.tickets:running())
end

local function problem(name, done)
  if done == nil then return name .. ": could not start" end
  if done.timed_out then return name .. ": no answer within 60 seconds" end
  local text = ((done.stderr ~= "" and done.stderr) or done.stdout):gsub("\27%[[%d;]*m", "")
  return name .. ": " .. (text:match("[^\n]*%S[^\n]*") or ("exit " .. done.code)):gsub("^%s*", "")
end

local function mr_rows(out, since, before)
  local ok, mrs = pcall(rex.json.decode, out:match("%[.*") or "")
  if not ok or type(mrs) ~= "table" then return nil end
  local rows = {}
  for _, mr in ipairs(mrs) do
    local merged = epoch(mr.merged_at, true)
    local opened = mr.state ~= "closed" and epoch(mr.created_at, true) or nil
    local verb, at
    if merged and merged >= since and merged < before then
      verb, at = "merged", merged
    elseif opened and opened >= since and opened < before then
      verb, at = "opened", opened
    end
    if verb then
      rows[#rows + 1] = {
        kind = "MR", at = at, url = mr.web_url, title = mr.title,
        detail = verb .. " · " .. (mr.references.full:match("([^/]+)$") or mr.references.full),
      }
    end
  end
  return newest_first(rows)
end

local function ticket_rows(out)
  local server, rows = for_you.jira_server(), {}
  for line in out:gmatch("[^\n]+") do
    local key, updated, status, summary = line:match("^%s*([^|]-)%s*|%s*([^|]-)%s*|%s*([^|]-)%s*|%s*(.-)%s*$")
    if key and key:match("^%u[%u%d]*%-%d+$") then
      rows[#rows + 1] = {
        kind = "Jira", key = key, at = epoch(updated, false) or 0, url = server .. "/browse/" .. key,
        title = key .. "  " .. summary, detail = status,
      }
    end
  end
  return newest_first(rows)
end

function M.collect(jobs)
  local result = { errors = {} }
  local mrs = jobs.mrs and jobs.mrs:wait()
  if mrs and mrs.ok then
    result.mrs = mr_rows(mrs.stdout, jobs.since, jobs.before)
  end
  if result.mrs == nil then result.errors[#result.errors + 1] = problem("GitLab", mrs) end
  local tickets = jobs.tickets and jobs.tickets:wait()
  if tickets and tickets.ok then
    result.tickets = ticket_rows(tickets.stdout)
  elseif tickets and (tickets.stdout .. tickets.stderr):find("No result found", 1, true) then
    result.tickets = {}
  else
    result.errors[#result.errors + 1] = problem("Jira", tickets)
  end
  return result
end

return M
