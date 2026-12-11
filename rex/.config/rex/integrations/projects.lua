local TERMINAL = "com.superlogical.terminal"
local code_dir = os.getenv("HOME") .. "/code"

local function folders()
  local found = rex.exec({
    "find", "-L", code_dir, code_dir .. "/gcp-tf-managed", "-mindepth", "1", "-maxdepth", "1", "-type", "d",
  }, { timeout = 2 })
  local list = {}
  for dir in ((found and found.stdout) or ""):gmatch("[^\n]+") do
    list[#list + 1] = { dir = dir, name = dir:sub(#code_dir + 2) }
  end
  table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
  return list
end

local function path_of(pwd)
  local path = pwd:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
  return (path:gsub("/$", ""))
end

local function inside(path, dir)
  return path == dir or path:sub(1, #dir + 1) == dir .. "/"
end

local function block_paths(session_id)
  if rex.call("session.attach", { session_id = session_id }) == nil then return {} end
  local paths = {}
  local listed = rex.call("session.list_blocks", { session_id = session_id })
  for _, block in ipairs((listed and listed.blocks) or {}) do
    if block.creator_name == TERMINAL and block.block_id then
      local result = rex.block.call(TERMINAL, "pwd", { session_id = session_id, block_id = block.block_id })
      if result and result.pwd then paths[#paths + 1] = path_of(result.pwd) end
    end
  end
  return paths
end

local function deepest_folder(path, list)
  local best
  for _, folder in ipairs(list) do
    if inside(path, folder.dir) and (best == nil or #folder.dir > #best.dir) then best = folder end
  end
  return best
end

local function sessions_by_folder(list)
  local matches = {}
  local function offer(folder, session, rank)
    local current = matches[folder.dir]
    if current == nil or rank > current.rank then
      matches[folder.dir] = { session = session, rank = rank }
    end
  end
  for _, session in ipairs(rex.call("session.list", {}).sessions or {}) do
    for _, path in ipairs(block_paths(session.session_id)) do
      local folder = deepest_folder(path, list)
      if folder then offer(folder, session, path == folder.dir and 3 or 1) end
    end
    for _, folder in ipairs(list) do
      if session.label == folder.name then offer(folder, session, 2) end
    end
  end
  return matches
end

local function open_session(folder, match)
  if match then
    rex.client.queue("session.select", { session_id = match.session.session_id })
    return { session_id = match.session.session_id, created = false }
  end
  local session = rex.call("session.create", {
    label = folder.name,
    initial_windows = { { layout = { block = {
      flavor = "com.superlogical.terminal.shell",
      options = { cwd = folder.dir },
    } } } },
  })
  rex.client.queue("session.select", { session_id = session.session_id })
  return { session_id = session.session_id, created = true }
end

rex.action{
  name     = "folder_jump",
  title    = "Folders…",
  category = "Projects",
  keywords = "project code folder directory session jump open",
  run      = function()
    local list = folders()
    local matches = sessions_by_folder(list)
    local items = {}
    for _, folder in ipairs(list) do
      local match = matches[folder.dir]
      items[#items + 1] = {
        id     = folder.dir,
        title  = folder.name,
        icon   = "folder",
        detail = match and match.session.label or nil,
      }
    end
    local choice, why = rex.ui.pick{ title = "Folders", placeholder = "Filter folders in ~/code", items = items }
    if choice == nil then
      if why ~= "cancelled" and why ~= "busy" then error("Folders: " .. why, 0) end
      return
    end
    for _, folder in ipairs(list) do
      if folder.dir == choice then return open_session(folder, matches[folder.dir]) end
    end
  end,
}

rex.bind("cmd+j", "folder_jump")
