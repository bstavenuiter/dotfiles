local inbox_tickets = require("inbox.tickets")

local SHELL = "com.superlogical.terminal.shell"
local REX = os.getenv("HOME") .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"

local function shell_quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local CLAUDE_SESSIONS = os.getenv("HOME") .. "/.local/state/rex-cockpit/claude-sessions.json"

local function recorded_claude_session(key)
  local file = io.open(CLAUDE_SESSIONS)
  if file == nil then return nil end
  local ok, sessions = pcall(rex.json.decode, file:read("*a"))
  file:close()
  local entry = ok and type(sessions) == "table" and sessions[key]
  return type(entry) == "table" and entry.session_id or nil
end

local function claude_command(key)
  local new = "claude --permission-mode auto " .. shell_quote("Pick up " .. key .. ": read the ticket and restate its goal.")
  local id = recorded_claude_session(key)
  if id == nil then return new end
  return "claude --permission-mode auto --resume " .. shell_quote(id) .. " || " .. new
end

local function slug(key)
  local title = inbox_tickets.title(key) or ""
  local text = title:lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  if #text > 40 then text = text:sub(1, 40):gsub("%-[^%-]*$", "") end
  return text
end

local function choose_place(key, project)
  local places = inbox_tickets.places(key)
  if project then
    for _, place in ipairs(places) do
      if place.project == project then return place end
    end
    error("Start ticket: no project " .. project .. " takes " .. key, 0)
  end
  if #places <= 1 then return places[1] end
  local existing = {}
  for _, place in ipairs(places) do
    if inbox_tickets.exists(place.dir) then existing[#existing + 1] = place end
  end
  if #existing == 1 then return existing[1] end
  local items = {}
  for _, place in ipairs(places) do
    items[#items + 1] = { id = place.project, title = place.name, subtitle = place.dir:gsub("^" .. os.getenv("HOME"), "~"),
      icon = "folder" }
  end
  local choice, why = rex.ui.pick{ title = "Project for " .. key, items = items }
  if choice == nil then
    if why ~= "cancelled" and why ~= "busy" then error("Start ticket: " .. why, 0) end
    return nil, true
  end
  for _, place in ipairs(places) do
    if place.project == choice then return place end
  end
end

local function has_branch(repo, branch)
  local r = rex.exec({ "git", "-C", repo, "rev-parse", "--verify", "--quiet", "refs/heads/" .. branch }, { timeout = 5 })
  return r ~= nil and r.ok
end

local function worktree_command(key, place)
  local name = slug(key)
  local branch = "feature/" .. key .. (name ~= "" and ("-" .. name) or "")
  local git = "git -C " .. shell_quote(place.repo)
  local add
  if has_branch(place.repo, branch) then
    add = git .. " worktree add " .. shell_quote(place.dir) .. " " .. shell_quote(branch)
  else
    add = git .. " fetch origin " .. shell_quote(place.main_branch) .. " && " .. git .. " worktree add --no-track -b "
      .. shell_quote(branch) .. " " .. shell_quote(place.dir) .. " " .. shell_quote("origin/" .. place.main_branch)
  end
  return add .. " && cd " .. shell_quote(place.dir) .. " && ", branch
end

local function ticket_place(key, project)
  local place, cancelled = choose_place(key, project)
  if cancelled then return nil end
  if place == nil then
    return { dir = os.getenv("HOME") .. "/code", prefix = "", note = "no project file for " .. key .. ", opened in ~/code" }
  end
  if place.create then
    rex.exec({ "mkdir", "-p", place.dir }, { timeout = 5 })
    return { dir = place.dir, prefix = "", project = place.project }
  end
  if inbox_tickets.exists(place.dir) then
    return { dir = place.dir, prefix = "", project = place.project }
  end
  local prefix, branch = worktree_command(key, place)
  return { dir = place.repo, prefix = prefix, project = place.project, worktree = place.dir, branch = branch }
end

local function find_session(key)
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    local label = (session.label or ""):upper()
    if label:sub(1, #key) == key and not label:sub(#key + 1, #key + 1):match("%d") then
      return session.session_id
    end
  end
end

local function terminal_call(session_id, block_id, method, args)
  local r, err = rex.exec({ REX, "block", "call", "-s", session_id, "-b", block_id, method, rex.json.encode(args) },
    { timeout = 10 })
  if r == nil or not r.ok then
    error("rex block call " .. method .. " failed: " .. rex.json.encode({ r, err }), 0)
  end
  return rex.json.decode(r.stdout)
end

local function wait_for_line_editor(session_id, block_id)
  for _ = 1, 100 do
    if terminal_call(session_id, block_id, "input_mode", {}).canonical == false then return end
    rex.exec({ "sleep", "0.1" }, { timeout = 5 })
  end
end

local function start_session(key, dir, prefix)
  local created, err = rex.call("session.create", {
    label = key,
    initial_windows = { {
      window_label = key,
      layout = { block = { flavor = SHELL, options = { cwd = dir } } },
    } },
  })
  if created == nil then error(err, 0) end
  local block_id = created.initial_windows[1].block_ids[1]
  wait_for_line_editor(created.session_id, block_id)
  terminal_call(created.session_id, block_id, "write", { data = prefix .. claude_command(key) .. "\r" })
  return created.session_id
end

rex.action{
  name     = "ticket_start",
  title    = "Start Ticket…",
  category = "Tickets",
  keywords = "ticket start pick up jira session claude worktree",
  args     = { key = "string?", project = "string?" },
  run      = function(_, args)
    local key = args.key
    if key == nil then
      local why
      key, why = rex.ui.input{ title = "Start ticket", placeholder = "Ticket key, such as DOOZER-1264" }
      if key == nil then
        if why ~= "cancelled" and why ~= "busy" then error("Start ticket: " .. why, 0) end
        return
      end
    end
    key = key:upper():gsub("%s", "")
    if not key:match("^%u[%u%d]*%-%d+$") then error("Start ticket: not a ticket key: " .. key, 0) end

    local session_id = find_session(key)
    local result = { key = key, session_id = session_id, created = session_id == nil }
    if session_id == nil then
      local place = ticket_place(key, args.project)
      if place == nil then return end
      result.dir, result.note, result.project = place.worktree or place.dir, place.note, place.project
      result.branch = place.branch
      result.session_id = start_session(key, place.dir, place.prefix)
    end
    pcall(rex.client.queue, "session.select", { session_id = result.session_id })
    return result
  end,
}
