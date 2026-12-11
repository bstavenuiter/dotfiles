local M = {}

local HOME = os.getenv("HOME")
local PROJECTS_DIR = os.getenv("DURABLE_PROJECTS_DIR") or (HOME .. "/.config/durable/projects")
local SHELL = "com.superlogical.terminal.shell"

local function expand(path)
  return (path:gsub("^~", HOME))
end

local function exists(path)
  local r = rex.exec({ "test", "-d", path }, { timeout = 5 })
  return r ~= nil and r.ok
end

local function fill(template, key)
  return (template:gsub("{TICKET}", key):gsub("{ticket:lower}", key:lower()))
end

local function read(path)
  local file = io.open(path)
  if file == nil then
    return ""
  end
  local text = file:read("*a")
  file:close()
  return text
end

local function project_files()
  local r = rex.exec({ "find", PROJECTS_DIR, "-maxdepth", "1", "-name", "*.yaml" }, { timeout = 5 })
  local files = {}
  for path in ((r and r.stdout) or ""):gmatch("[^\n]+") do
    files[#files + 1] = path
  end
  table.sort(files)
  return files
end

local function place(text, key, path)
  local project = text:match("^id:%s*(%S+)") or text:match("\nid:%s*(%S+)") or path:match("([^/]+)%.yaml$")
  local name = text:match("\nname:%s*([^\n]+)") or project
  local workspace = text:match("\nworkspace:%s*\n%s+path:%s*(%S+)")
  if workspace then
    local item = text:match("itemDir:%s*\"?([^\"\n]+)") or "{TICKET}"
    return { project = project, name = name, dir = expand(workspace) .. "/" .. fill(item, key), create = true }
  end
  local repo = text:match("\nrepo:%s*\n%s+path:%s*(%S+)")
  if repo then
    repo = expand(repo)
    local worktree = fill(text:match("worktree:%s*\"?([^\"\n]+)") or "{TICKET}", key)
    local dir = repo:match("/main$") and (repo:gsub("/main$", "") .. "/" .. worktree) or (repo .. "/.worktrees/" .. worktree)
    local main_branch = text:match("\n%s+mainBranch:%s*\"?([^\"%s]+)") or "main"
    return { project = project, name = name, dir = dir, repo = repo, main_branch = main_branch }
  end
end

function M.places(key)
  local jira_project = key:match("^([^-]+)")
  local candidates = {}
  for _, path in ipairs(project_files()) do
    local text = read(path)
    local list = text:match("\ntickets:.-\n%s+projects:%s*%[(.-)%]") or ""
    for name in list:gmatch("[^,%s]+") do
      if name == jira_project then
        candidates[#candidates + 1] = place(text, key, path)
      end
    end
  end
  return candidates
end

M.exists = exists

function M.directory(key)
  local candidates = M.places(key)
  for _, place in ipairs(candidates) do
    if exists(place.dir) then
      return place.dir
    end
  end
  local place = candidates[1]
  if place == nil then
    return HOME .. "/code", "no project file for " .. key:match("^([^-]+)") .. ", opened in ~/code"
  end
  if place.create then
    rex.exec({ "mkdir", "-p", place.dir }, { timeout = 5 })
    return place.dir
  end
  return place.repo, "no worktree for " .. key .. " yet, opened in " .. place.repo:gsub("^" .. HOME, "~")
end

local INBOX_CACHE = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/rex-inbox/inbox.json"

function M.title(key)
  local ok, cache = pcall(rex.json.decode, read(INBOX_CACHE))
  if not ok or type(cache) ~= "table" then
    return nil
  end
  local function find(groups)
    for _, group in pairs(groups or {}) do
      for _, row in ipairs(group.rows or {}) do
        if row.kind == "ticket" and row.reference == key then
          return row.title
        end
      end
      local title = find(group.groups)
      if title then
        return title
      end
    end
  end
  for _, section in ipairs(cache.sections or {}) do
    local title = find(section.groups)
    if title then
      return title
    end
  end
end

local function pwd(block_id)
  local terminal = rex.block.call("com.superlogical.terminal", "pwd", { block_id = block_id })
  if terminal == nil or terminal.pwd == nil then
    return nil
  end
  return (terminal.pwd:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

local function find_session(key, dir)
  local sessions = rex.call("session.list", {}).sessions
  for _, session in ipairs(sessions) do
    if (session.label or ""):upper():find(key, 1, true) then
      return session.session_id
    end
  end
  if dir == nil then
    return nil
  end
  for _, session in ipairs(sessions) do
    local listed = rex.call("session.list_blocks", { session_id = session.session_id })
    for _, block in ipairs((listed and listed.blocks) or {}) do
      local cwd = block.flavor == SHELL and pwd(block.block_id)
      if cwd and (cwd == dir or cwd:sub(1, #dir + 1) == dir .. "/") then
        return session.session_id
      end
    end
  end
end

function M.open(key)
  local dir, note = M.directory(key)
  if find_session(key, not note and dir or nil) then
    return "a session for " .. key .. " already exists"
  end
  rex.call("session.create", {
    label = key,
    initial_windows = { { layout = { block = { flavor = SHELL, options = { cwd = dir } } } } },
  })
  return note and ("created session " .. key .. ": " .. note) or ("created session " .. key)
end

return M
