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
  local new = "claude " .. shell_quote("Pick up " .. key .. ": read the ticket and restate its goal.")
  local id = recorded_claude_session(key)
  if id == nil then return new end
  return "claude --resume " .. shell_quote(id) .. " || " .. new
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

local function start_session(key, dir)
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
  terminal_call(created.session_id, block_id, "write", { data = claude_command(key) .. "\r" })
  return created.session_id
end

rex.action{
  name     = "ticket_start",
  title    = "Start Ticket…",
  category = "Tickets",
  keywords = "ticket start pick up jira session claude worktree",
  args     = { key = "string?" },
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
      local dir, note = inbox_tickets.directory(key)
      result.dir, result.note = dir, note
      result.session_id = start_session(key, dir)
    end
    rex.client.queue("session.select", { session_id = result.session_id })
    return result
  end,
}
