local TERMINAL = "com.superlogical.terminal"
local LABEL = "sidebar"
local RATIO = 0.7
local KEY = "^(%u[%u%d]*%-%d+)"
local view_script = debug.getinfo(1, "S").source:match("^@?(.*)/init%.lua$") .. "/view.lua"

local function check(result, err)
  if err ~= nil then error(err, 0) end
  return result
end

local function shell_quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function terminal_dir(block_id)
  local result = rex.block.call(TERMINAL, "pwd", { block_id = block_id })
  if result == nil or result.pwd == nil then return nil end
  local path = result.pwd:gsub("^file://[^/]*", "")
  return (path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function work_folder(dir)
  local r = rex.exec({ "git", "rev-parse", "--show-toplevel" }, { cwd = dir, timeout = 5 })
  if r and r.ok and r.stdout ~= "" then
    return (r.stdout:gsub("%s+$", ""))
  end
  return dir
end

local function ticket_key(session_id, folder)
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    if session.session_id == session_id then
      local key = (session.label or ""):match(KEY)
      if key then return key end
    end
  end
  return folder:match("([^/]+)$"):match(KEY)
end

local function rightmost_block(node)
  while node.split do
    node = node.split.direction == "horizontal" and node.split.after or node.split.before
  end
  return node.block_id
end

rex.action{
  name     = "sidebar",
  title    = "Toggle Sidebar",
  category = "Panes",
  keywords = "notes runbooks agent markdown documents panel",
  run      = function(ctx)
    local view = check(rex.session.view{})
    local window
    for _, candidate in ipairs(view.windows) do
      if candidate.window_id == view.active_window_id then window = candidate end
    end
    local tiled
    for _, layer in ipairs(window.layers or {}) do
      if layer.kind == "tiled" then tiled = layer end
      for _, block in ipairs(layer.blocks or {}) do
        if block.label == LABEL then
          check(rex.call("block.close", { session_id = ctx.session_id, block_id = block.block_id }))
          return
        end
      end
    end

    local dir = terminal_dir(window.focused_block_id) or os.getenv("HOME")
    local folder = work_folder(dir)
    local key = ticket_key(ctx.session_id, folder) or ""
    local command = "exec rex do " .. shell_quote(view_script)
      .. " folder=" .. shell_quote(folder) .. " key=" .. shell_quote(key)
      .. " beside=" .. rightmost_block(tiled.layout) .. " ratio=" .. RATIO
    check(rex.session.new_split{
      anchor_id = tiled.layout.block_id or tiled.layout.split.split_id,
      direction = "horizontal",
      side      = "after",
      ratio     = RATIO,
      layout    = rex.layout.block{
        flavor  = TERMINAL .. ".shell",
        label   = LABEL,
        options = { command = { "/bin/zsh", "-lic", command }, cwd = folder },
      },
    })
  end,
}

rex.bind("cmd+b", "sidebar")
