local M = {}

local STATE_DIR = os.getenv("HOME") .. "/.local/state/rex-cockpit"
local ENV = { PATH = "/opt/homebrew/bin:/usr/local/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin") }
local RESOLVED = { "done", "won", "closed", "cancel", "reject" }

local jobs

local function cache_path(key)
  return STATE_DIR .. "/for-you-" .. key .. ".json"
end

local function read(key)
  local file = io.open(cache_path(key))
  if file == nil then return {} end
  local ok, cached = pcall(rex.json.decode, file:read("*a"))
  file:close()
  return ok and type(cached) == "table" and cached or {}
end

local function write(key, cached)
  rex.exec({ "mkdir", "-p", STATE_DIR }, { timeout = 5 })
  local file = io.open(cache_path(key), "w")
  if file == nil then return end
  file:write(rex.json.encode(cached))
  file:close()
end

local function names(text, key)
  return text:find("%f[%w]" .. key:gsub("%-", "%%-") .. "%f[%W]") ~= nil
end

local UTC_OFFSET = os.time() - os.time(os.date("!*t"))

local function epoch(text, utc)
  local y, mo, d, h, mi, s = text:match("^(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)")
  if y == nil then return 0 end
  local local_time = os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = s })
  return utc and local_time + UTC_OFFSET or local_time
end

local function mr_rows(out, key)
  local ok, mrs = pcall(rex.json.decode, out:match("[%[{].*") or "")
  if not ok or type(mrs) ~= "table" then return nil end
  local rows = {}
  for _, mr in ipairs(mrs) do
    if mr.state ~= "closed" and names(mr.title, key) then
      local open = mr.state == "opened"
      rows[#rows + 1] = {
        title  = (mr.references.full:match("([^/]+)$") or mr.references.full) .. " " .. mr.title,
        state  = open and (mr.draft and "draft" or "open") or mr.state,
        active = open,
        branch = mr.source_branch,
        mtime  = epoch(mr.created_at, true),
        path   = mr.web_url,
        url    = mr.web_url,
      }
    end
  end
  return rows
end

local function resolved(status, resolution)
  if resolution ~= "" then return true end
  local s = status:lower()
  for _, word in ipairs(RESOLVED) do
    if s:find(word, 1, true) then return true end
  end
  return false
end

local function ticket_rows(out, server)
  local rows = {}
  for line in out:gmatch("[^\n]+") do
    local key, status, resolution, created, summary =
      line:match("^%s*([^|]-)%s*|%s*([^|]-)%s*|%s*([^|]-)%s*|%s*([^|]-)%s*|%s*(.-)%s*$")
    if key and key:match("^%u[%u%d]*%-%d+$") then
      rows[#rows + 1] = {
        title  = key .. " " .. summary,
        state  = status:lower(),
        active = not resolved(status, resolution),
        mtime  = epoch(created, false),
        path   = server .. "/browse/" .. key,
        url    = server .. "/browse/" .. key,
      }
    end
  end
  return rows
end

function M.jira_server()
  local path = os.getenv("JIRA_CONFIG_FILE") or (os.getenv("HOME") .. "/.config/.jira/.config.yml")
  local file = io.open(path)
  if file == nil then return "" end
  local server = file:read("*a"):match("server:%s*([^\n]+)") or ""
  file:close()
  return (server:gsub('^"', ""):gsub('"%s*$', ""):gsub("/+$", ""))
end

local function start(argv)
  return rex.exec.start(argv, { env = ENV, timeout = 60, detach = true })
end

function M.fetch(key)
  if key == nil or jobs ~= nil then return end
  local jql = 'created is EMPTY OR (reporter = currentUser() AND key != %s AND (text ~ "\\"%s\\"" OR issue in linkedIssues("%s")))'
  jobs = {
    key     = key,
    mrs     = start({ "glab", "api", "merge_requests?scope=created_by_me&state=all&in=title&per_page=100&search=" .. key }),
    tickets = start({
      "jira", "issue", "list", "-q", jql:format(key, key, key), "--plain", "--no-headers",
      "--delimiter", "|", "--columns", "key,status,resolution,created,summary", "--paginate", "0:100",
    }),
  }
end

local function problem(name, done, login)
  if done.timed_out then return name .. ": no answer within 60 seconds." end
  local text = (done.stderr ~= "" and done.stderr or done.stdout):gsub("\27%[[%d;]*m", "")
  local status = text:match("(%d%d%d [%a ]-%a)[%s%p]")
  if status and (status:find("^401") or status:find("^403")) then
    return name .. ": " .. status .. ". Renew the token: " .. login
  end
  local line = text:match("[^\n]*%S[^\n]*") or ("exit " .. done.code)
  return name .. ": " .. line:gsub("^%s*", ""):gsub("^✗%s*", ""):gsub("^%a+:%s*", "")
end

local function result(handle)
  if handle == nil then return nil end
  return handle:wait()
end

function M.collect()
  if jobs == nil then return false end
  if (jobs.mrs and jobs.mrs:running()) or (jobs.tickets and jobs.tickets:running()) then return false end
  local key, cached = jobs.key, read(jobs.key)
  local mrs, tickets = result(jobs.mrs), result(jobs.tickets)
  jobs = nil
  cached.errors = cached.errors or {}
  if mrs and mrs.ok then
    cached.mrs = mr_rows(mrs.stdout, key) or cached.mrs
    cached.errors.gitlab = nil
  elseif mrs then
    cached.errors.gitlab = problem("GitLab", mrs, "glab auth login")
  end
  if tickets and tickets.ok then
    cached.tickets = ticket_rows(tickets.stdout, M.jira_server())
    cached.errors.jira = nil
  elseif tickets and (tickets.stdout .. tickets.stderr):find("No result found", 1, true) then
    cached.tickets = {}
    cached.errors.jira = nil
  elseif tickets then
    cached.errors.jira = problem("Jira", tickets, "jira init")
  end
  write(key, cached)
  return true
end

function M.errors(key)
  if key == nil then return {} end
  local errors = read(key).errors or {}
  local list = {}
  for _, source in ipairs({ "gitlab", "jira" }) do
    if type(errors[source]) == "string" then list[#list + 1] = errors[source] end
  end
  return list
end

function M.rows(key)
  if key == nil then return {} end
  local cached, rows = read(key), {}
  for _, list in ipairs({ cached.mrs or {}, cached.tickets or {} }) do
    for _, row in ipairs(list) do
      rows[#rows + 1] = row
    end
  end
  table.sort(rows, function(a, b)
    if a.active ~= b.active then return a.active end
    return a.mtime > b.mtime
  end)
  return rows
end

return M
