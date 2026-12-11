local inbox_tickets = require("inbox.tickets")

local view = debug.getinfo(1, "S").source:match("^@?(.*)/init%.lua$") .. "/view.lua"

local previous_session

local function inbox_session()
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    if (session.label or ""):sub(1, 5) == "Inbox" then
      return session.session_id
    end
  end
end

local function create_inbox_session()
  local session = rex.call("session.create", {
    label = "Inbox",
    initial_windows = { {
      window_label = "Inbox",
      layout = { block = {
        flavor = "com.superlogical.terminal.shell",
        options = { command = { "/bin/zsh", "-lic", "exec rex do '" .. view .. "'" } },
      } },
    } },
  })
  return session.session_id
end

rex.action{
  name     = "inbox",
  title    = "Inbox",
  category = "Inbox",
  keywords = "inbox review merge requests tickets jira gitlab attention",
  run      = function(ctx)
    local inbox = inbox_session()
    if inbox ~= nil and inbox == ctx.session_id then
      if previous_session then
        rex.client.queue("session.select", { session_id = previous_session })
      end
      return
    end
    previous_session = ctx.session_id
    rex.client.queue("session.select", { session_id = inbox or create_inbox_session() })
  end,
}

rex.bind("cmd+i", "inbox")

local selected_path = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/rex-inbox/selected.json"

local function select_session(session_id)
  local _, err = rex.client.perform{ action = "session.select", args = { session_id = session_id } }
  if err then error("Go to session: " .. err, 0) end
end

local function selected_in(block_id)
  local file = io.open(selected_path)
  if file == nil then return nil end
  local ok, selected = pcall(rex.json.decode, file:read("*a"))
  file:close()
  if not ok or type(selected) ~= "table" or selected.block_id ~= block_id then return nil end
  return selected
end

rex.bind("c", function(ctx)
  local selected = selected_in(ctx.block_id)
  if selected == nil or (selected.session_key or "") == "" then
    return false
  end
  select_session(inbox_tickets.open(selected.session_key))
  return true
end)

rex.bind("enter", function(ctx)
  local selected = selected_in(ctx.block_id)
  if selected == nil or (selected.key or "") == "" then
    return false
  end
  local result, err = rex.invoke("ticket_start", { key = selected.key })
  if err then error(err, 0) end
  if result and result.session_id then
    select_session(result.session_id)
  end
  return true
end)
