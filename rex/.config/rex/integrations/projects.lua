-- Adds a palette action per directory in ~/code and ~/code/gcp-tf-managed that switches to a
-- session for it, creating the session in that directory when none has its name yet.
-- The list is read when the config loads, so run `rex config reload` after adding a directory.
local code_dir = os.getenv("HOME") .. "/code"

local found = rex.exec({
  "find", code_dir, code_dir .. "/gcp-tf-managed", "-mindepth", "1", "-maxdepth", "1", "-type", "d",
}, { timeout = 5 })

local function open_session(name, dir)
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    if session.label == name then
      rex.client.queue("session.select", { session_id = session.session_id })
      return { session_id = session.session_id, created = false }
    end
  end

  local session = rex.call("session.create", {
    label = name,
    initial_windows = { { layout = { block = {
      flavor = "com.superlogical.terminal.shell",
      options = { cwd = dir },
    } } } },
  })
  rex.client.queue("session.select", { session_id = session.session_id })
  return { session_id = session.session_id, created = true }
end

for dir in ((found and found.stdout) or ""):gmatch("[^\n]+") do
  local name = dir:sub(#code_dir + 2)
  rex.action{
    name     = "project_" .. name:lower():gsub("[^%w]", "_"),
    title    = "Open Session: " .. name,
    category = "Projects",
    keywords = "project code session " .. name,
    run      = function() return open_session(name, dir) end,
  }
end
