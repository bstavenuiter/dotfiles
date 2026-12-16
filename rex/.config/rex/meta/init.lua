local SHELL = "com.superlogical.terminal.shell"
local REX = os.getenv("HOME") .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"

local module_dir = debug.getinfo(1, "S").source:match("^@?(.*)/init%.lua$")
local beads = require("meta.beads")

local function run(argv, cwd)
  local r = rex.exec(argv, { cwd = cwd, timeout = 20 })
  if r == nil or not r.ok then
    local output = r and ((r.stderr or "") .. (r.stdout or "")) or ""
    error(table.concat(argv, " ") .. " failed: " .. output, 0)
  end
  return (r.stdout:gsub("%s+$", ""))
end

local function repo_root()
  return run({ "git", "rev-parse", "--show-toplevel" }, module_dir)
end

local function read(path)
  local file = io.open(path)
  if file == nil then return nil end
  local text = file:read("*a")
  file:close()
  return text
end

local function shell_quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function tickets()
  local issues, err = beads.list()
  local list = {}
  for _, issue in ipairs(issues or {}) do
    local n = tonumber((issue.id or ""):match("^REX%-(%d+)$"))
    if n then
      list[#list + 1] = {
        key    = issue.id,
        number = n,
        title  = issue.title or issue.id,
        status = issue.status == "closed" and "done" or issue.status,
      }
    end
  end
  table.sort(list, function(a, b)
    if (a.status == "done") ~= (b.status == "done") then return a.status ~= "done" end
    return a.number > b.number
  end)
  return list, err
end

local function prompt_for(key)
  return "Work on Rex ticket " .. key .. ": read it with `bd show " .. key .. "`. "
    .. "Read rex-cockpit/CLAUDE.md first. If the ticket's intent is unclear, ask me before you change anything. "
    .. "When the desired output is met, commit, run `bd close " .. key .. "`, then run rex-land."
end

local function find_session(key)
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    local label = session.label or ""
    if label == key or label:sub(1, #key + 1) == key .. " " then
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

local function start_session(key, title, dir, command, select)
  local created, err = rex.call("session.create", {
    label = key .. " " .. title,
    initial_windows = { {
      window_label = key,
      layout = { block = { flavor = SHELL, options = { cwd = dir } } },
    } },
  })
  if created == nil then error(err, 0) end
  local block_id = created.initial_windows[1].block_ids[1]
  wait_for_line_editor(created.session_id, block_id)
  terminal_call(created.session_id, block_id, "write", { data = command .. "\r" })
  if select then
    rex.client.queue("session.select", { session_id = created.session_id })
  end
  return created.session_id
end

local function ensure_worktree(root, key)
  local dir = root .. "/.worktrees/" .. key
  if read(dir .. "/.git") then return dir end
  local branch = "rex/" .. key
  local has_branch = rex.exec({ "git", "rev-parse", "--verify", "--quiet", branch }, { cwd = root, timeout = 5 })
  if has_branch and has_branch.ok then
    run({ "git", "worktree", "add", dir, branch }, root)
  else
    run({ "git", "worktree", "add", "-b", branch, dir, "main" }, root)
  end
  return dir
end

local function ask(title, placeholder)
  local answer, why = rex.ui.input{ title = title, placeholder = placeholder, timeout = 1800 }
  if answer == nil and why ~= "cancelled" and why ~= "busy" then
    error(title .. ": no answer (" .. why .. ")", 0)
  end
  return answer
end

rex.action{
  name     = "rex_ticket_new",
  title    = "New Rex Ticket…",
  category = "Rex Cockpit",
  keywords = "ticket improve rex cockpit config self argus",
  args     = { title = "string?", output = "string?", description = "string?" },
  run      = function(_, args)
    local interactive = args.title == nil
    local title = args.title or ask("New Rex ticket: what?", "What should change in the Rex setup")
    if title == nil or title == "" then return end
    local output = args.output or ask("Desired output", "What is true when it is done")
    if output == nil then return end
    local description = args.description or (interactive and ask("Description (optional)", "More detail, or leave empty")) or ""
    if description == nil then return end

    local existing, err = tickets()
    if err then error(err, 0) end
    local highest = 0
    for _, ticket in ipairs(existing) do
      if ticket.number > highest then highest = ticket.number end
    end
    local key = "REX-" .. (highest + 1)
    beads.create(key, title, output, description)

    local dir = ensure_worktree(repo_root(), key)
    local session_id = start_session(key, title, dir, "claude " .. shell_quote(prompt_for(key)), interactive)
    return { key = key, worktree = dir, session_id = session_id }
  end,
}

rex.action{
  name     = "rex_tickets",
  title    = "Rex Tickets…",
  category = "Rex Cockpit",
  keywords = "ticket rex cockpit list open resume",
  args     = { key = "string?" },
  run      = function(_, args)
    local root = repo_root()
    local interactive = args.key == nil
    local list, err = tickets()
    if err then error(err, 0) end
    local items = {}
    for _, ticket in ipairs(list) do
      items[#items + 1] = {
        id     = ticket.key,
        title  = ticket.title,
        subtitle = ticket.key,
        detail = ticket.status,
        icon   = ticket.status == "done" and "star" or "tag",
      }
    end
    local key, why = args.key, nil
    if interactive then
      key, why = rex.ui.pick{ title = "Rex tickets", placeholder = "Filter tickets", items = items }
    end
    if key == nil then
      if why ~= "cancelled" and why ~= "busy" then error("Rex tickets: " .. why, 0) end
      return
    end

    local existing = find_session(key)
    if existing then
      if interactive then
        rex.client.queue("session.select", { session_id = existing })
      end
      return { key = key, session_id = existing }
    end

    local title = key
    for _, ticket in ipairs(list) do
      if ticket.key == key then title = ticket.title end
    end
    local dir = ensure_worktree(root, key)
    local command = "claude --continue || claude " .. shell_quote(prompt_for(key))
    return { key = key, session_id = start_session(key, title, dir, command, interactive) }
  end,
}

rex.bind("ctrl+cmd+t", "rex_ticket_new")
rex.bind("ctrl+cmd+shift+t", "rex_tickets")

return { tickets = tickets }
