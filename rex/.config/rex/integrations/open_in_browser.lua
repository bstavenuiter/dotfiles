local for_you = require("sidebar.for_you")
local links = require("sidebar.links")

local TERMINAL = "com.superlogical.terminal"
local KEY = "^(%u[%u%d]*%-%d+)"
local HOME = os.getenv("HOME")
local VALET = HOME .. "/.config/valet"
local ENV = { PATH = "/opt/homebrew/bin:/usr/local/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin") }

local function process_dir(block_id)
  local result = rex.block.call(TERMINAL, "process", { block_id = block_id })
  if result == nil then return nil end
  return (result.foreground and result.foreground.cwd) or (result.child and result.child.cwd)
end

local function pane_dir(block_id)
  local result = rex.block.call(TERMINAL, "pwd", { block_id = block_id })
  if result == nil or result.pwd == nil then return process_dir(block_id) end
  local path = result.pwd:gsub("^file://[^/]*", "")
  return (path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function terminal_dir(block_id)
  local dir = pane_dir(block_id)
  if dir == nil then
    error("the focused pane has not reported its folder", 0)
  end
  return dir
end

local function work_folder(dir)
  local r = rex.exec({ "git", "rev-parse", "--show-toplevel" }, { cwd = dir, timeout = 5 })
  if r and r.ok and r.stdout ~= "" then
    return (r.stdout:gsub("%s+$", ""))
  end
  return dir
end

local function session_label(session_id)
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    if session.session_id == session_id then return session.label or "" end
  end
  return ""
end

local function tab_label(block_id)
  for _, window in ipairs(rex.session.view{}.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.block_id == block_id then return window.label or "" end
      end
    end
  end
  return ""
end

local function folder_key(dir)
  local name = dir and dir:match("([^/]+)/*$")
  return name and name:match(KEY)
end

local function ticket_key(ctx, dir)
  return tab_label(ctx.block_id):match(KEY)
    or folder_key(dir)
    or folder_key(dir and work_folder(dir))
    or session_label(ctx.session_id):match(KEY)
end

local function open(url)
  rex.exec({ "open", url }, { timeout = 5 })
  return { url = url }
end

rex.action{
  name     = "open_jira_ticket",
  title    = "Open Jira Ticket",
  category = "Open in browser",
  keywords = "jira ticket issue browser key",
  run      = function(ctx)
    local key = ticket_key(ctx, pane_dir(ctx.block_id))
    if key == nil then
      error("the tab label, the folder name and the session label have no ticket key", 0)
    end
    local server = for_you.jira_server()
    if server == "" then
      error("the jira CLI config has no server", 0)
    end
    return open(server .. "/browse/" .. key)
  end,
}

rex.action{
  name     = "open_last_link",
  title    = "Open Last Link",
  category = "Open in browser",
  keywords = "link url claude newest browser",
  run      = function(ctx)
    local dir = terminal_dir(ctx.block_id)
    local url = links.newest(work_folder(dir), ticket_key(ctx, dir))
    if url == nil then
      error("Claude printed no link in this session", 0)
    end
    return open(url)
  end,
}

local function read_json(path)
  local file = io.open(path)
  if file == nil then return nil end
  local ok, value = pcall(rex.json.decode, file:read("*a"))
  file:close()
  return ok and type(value) == "table" and value or nil
end

local function exists(path)
  local file = io.open(path)
  if file then file:close() end
  return file ~= nil
end

local function trimmed(path)
  return (path:gsub("(.)/+$", "%1"))
end

local function linked_sites()
  local result = rex.exec({ "sh", "-c",
    'for f in "$1"/*; do [ -L "$f" ] && printf "%s\\t%s\\n" "${f##*/}" "$(readlink "$f")"; done; exit 0',
    "sh", VALET .. "/Sites" }, { env = ENV, timeout = 5 })
  local sites = {}
  for name, target in ((result and result.stdout) or ""):gmatch("([^\t\n]+)\t([^\n]+)") do
    sites[trimmed(target)] = name
  end
  return sites
end

local function valet_site(dir, parked)
  local sites = linked_sites()
  local path = trimmed(dir)
  while path ~= "" and path ~= "/" do
    if sites[path] then return sites[path] end
    local parent, name = path:match("^(.*)/([^/]+)$")
    if parked[parent] then return name end
    path = parent
  end
end

rex.action{
  name     = "open_app_in_browser",
  title    = "Open App in Browser",
  category = "Open in browser",
  keywords = "valet laravel site app test browser",
  run      = function(ctx)
    local dir = terminal_dir(ctx.block_id)
    local config = read_json(VALET .. "/config.json")
    if config == nil then
      error("Valet has no config in " .. VALET, 0)
    end
    local parked = {}
    for _, path in ipairs(config.paths or {}) do parked[trimmed(path)] = true end
    local site = valet_site(dir, parked)
    if site == nil then
      error(dir .. " is not a linked or parked Valet site", 0)
    end
    local host = site .. "." .. (config.tld or "test")
    local secure = exists(VALET .. "/Certificates/" .. host .. ".crt")
    return open((secure and "https://" or "http://") .. host)
  end,
}
