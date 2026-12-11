-- Lazygit: open lazygit in a floating pane, in the focused pane's working directory.
-- Quitting lazygit (q) closes the pane and its floating layer.

local terminal = "com.superlogical.terminal"
local bounds = { 0.05, 0.05, 0.9, 0.9 }

-- The terminal reports its directory as a file:// URL, such as file://host/Users/me/code.
local function focused_dir(ctx)
  if ctx.block_id == nil then return nil end
  local result = rex.block.call(terminal, "pwd", { block_id = ctx.block_id })
  if result == nil or result.pwd == nil then return nil end
  local path = result.pwd:gsub("^file://[^/]*", "")
  return (path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

rex.action{
  name     = "lazygit",
  title    = "Open Lazygit",
  category = "Panes",
  keywords = "git float",
  run      = function(ctx)
    local _, err = rex.session.new_layer{
      bounds = bounds,
      layout = rex.layout.block{
        flavor  = terminal .. ".shell",
        label   = "lazygit",
        options = { command = { "lazygit" }, cwd = focused_dir(ctx) },
      },
      focus  = true,
    }
    if err ~= nil then error(err, 0) end
  end,
}

rex.bind("cmd+g", "lazygit")
