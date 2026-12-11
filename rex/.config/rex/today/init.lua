local view = debug.getinfo(1, "S").source:match("^@?(.*)/init%.lua$") .. "/view.lua"
local SELECTED = os.getenv("HOME") .. "/.local/state/rex-cockpit/today-selected.json"

rex.action{
  name     = "today",
  title    = "Today",
  category = "Reports",
  keywords = "today worked on done merged merge requests jira rex tickets claude sessions report",
  run      = function()
    local _, err = rex.session.new_window{
      window_label = "Today",
      layout = rex.layout.block{
        flavor  = "com.superlogical.terminal.shell",
        options = { command = { "/bin/zsh", "-lic", "exec rex do '" .. view .. "'" } },
      },
    }
    if err then error(err, 0) end
  end,
}

local function session_exists(session_id)
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    if session.session_id == session_id then return true end
  end
  return false
end

local function select_session(session_id)
  local _, err = rex.client.perform{ action = "session.select", args = { session_id = session_id } }
  if err then error("Go to session: " .. err, 0) end
end

rex.bind("enter", function(ctx)
  local file = io.open(SELECTED)
  if file == nil then return false end
  local ok, selected = pcall(rex.json.decode, file:read("*a"))
  file:close()
  if not ok or type(selected) ~= "table" or selected.block_id ~= ctx.block_id then return false end
  if selected.rex_ticket then
    local result, err = rex.invoke("rex_tickets", { key = selected.rex_ticket })
    if err then error(err, 0) end
    select_session(result.session_id)
    return true
  end
  if selected.session_id and session_exists(selected.session_id) then
    select_session(selected.session_id)
    return true
  end
  return false
end)
