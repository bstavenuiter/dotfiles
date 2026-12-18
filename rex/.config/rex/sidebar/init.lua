local TERMINAL = "com.superlogical.terminal"
local LABEL = "sidebar"
local NOTE_LABEL = "sidebar-note"
local RATIO = 0.7
local KEY = "^(%u[%u%d]*%-%d+)"
local view_script = debug.getinfo(1, "S").source:match("^@?(.*)/init%.lua$") .. "/view.lua"
local previous_focus = {}

local function check(result, err)
  if err ~= nil then error(err, 0) end
  return result
end

local function shell_quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function process_dir(block_id)
  local result = rex.block.call(TERMINAL, "process", { block_id = block_id })
  if result == nil then return nil end
  return (result.foreground and result.foreground.cwd) or (result.child and result.child.cwd)
end

local function terminal_dir(block_id)
  local result = rex.block.call(TERMINAL, "pwd", { block_id = block_id })
  if result == nil or result.pwd == nil then return process_dir(block_id) end
  local path = result.pwd:gsub("^file://[^/]*", "")
  return (path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function work_folder(dir)
  local r = rex.exec({ "git", "rev-parse", "--show-toplevel" }, { cwd = dir, timeout = 5 })
  if not (r and r.ok and r.stdout ~= "") then return dir end
  local top = r.stdout:gsub("%s+$", "")
  local ticket = dir:sub(#top + 2):match("^[^/]+")
  if ticket and ticket:match(KEY .. "$") then return top .. "/" .. ticket end
  return top
end

local function ticket_key(session_id, folder)
  local folder_key = folder:match("([^/]+)$"):match(KEY .. "$")
  if folder_key then return folder_key end
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    if session.session_id == session_id then
      local key = (session.label or ""):match(KEY)
      if key then return key end
    end
  end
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
    local tiled, open = nil, {}
    for _, layer in ipairs(window.layers or {}) do
      if layer.kind == "tiled" then tiled = layer end
      for _, block in ipairs(layer.blocks or {}) do
        if block.label == LABEL or block.label == NOTE_LABEL then open[#open + 1] = block.block_id end
      end
    end
    if #open > 0 then
      local back = previous_focus[window.window_id]
      previous_focus[window.window_id] = nil
      for _, block_id in ipairs(open) do
        if block_id == window.focused_block_id and back then
          rex.session.focus_block{ block_id = back }
        end
      end
      for _, block_id in ipairs(open) do
        check(rex.call("block.close", { session_id = ctx.session_id, block_id = block_id }))
      end
      return
    end

    local dir = terminal_dir(window.focused_block_id) or os.getenv("HOME")
    local folder = work_folder(dir)
    local key = ticket_key(ctx.session_id, folder) or ""
    local back = window.focused_block_id
    previous_focus[window.window_id] = back
    local command = "rex do " .. shell_quote(view_script)
      .. " folder=" .. shell_quote(folder) .. " key=" .. shell_quote(key)
      .. "; rex focus -s " .. shell_quote(ctx.session_id) .. " " .. shell_quote(back) .. " 2>/dev/null"
    check(rex.session.new_split{
      anchor_id = tiled.layout.block_id or tiled.layout.split.split_id,
      direction = "horizontal",
      side      = "after",
      ratio     = RATIO,
      focus     = true,
      layout    = rex.layout.block{
        flavor  = TERMINAL .. ".shell",
        label   = LABEL,
        options = { command = { "/bin/zsh", "-lic", command }, cwd = folder },
      },
    })
  end,
}

rex.bind("cmd+b", "sidebar")
