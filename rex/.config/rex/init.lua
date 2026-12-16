require("integrations.gitlab")
require("integrations.projects")
require("integrations.quick_terminal")
require("integrations.lazygit")
require("integrations.open_in_browser")
require("integrations.worktree")
require("inbox")
require("tickets")
require("meta")
require("tickets.next_waiting")
require("tickets.picker")
require("watcher")
require("sidebar")
require("action_list")
require("reports.statistics")
require("reports.report")
require("today")

-- Move between panes like vim window motions; neovim keeps the key while its title has a split that way (github.com/fdarian/rex-navigator).
local terminal = "com.superlogical.terminal"

local function pane_handles(letter)
  local result, err = rex.block.call(terminal, "title", {})
  if not result then error(err, 0) end
  if result.owner == nil or (result.owner.name ~= "nvim" and result.owner.name ~= "ssh") then
    return false
  end
  local letters = result.title:match("^nvim%[([hjkl]*)%]")
  return letters ~= nil and letters:find(letter, 1, true) ~= nil
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("ctrl+" .. key, function()
    if pane_handles(key) then return false end
    local _, err = rex.session.focus_direction{ direction = direction }
    if err then error(err, 0) end
    return true
  end)
end

rex.bind("ctrl+[", function()
  local result, err = rex.block.call(terminal, "title", {})
  if not result then error(err, 0) end
  if result.owner ~= nil and result.owner.name == "nvim" then
    return false
  end
  local _, perform_err = rex.client.perform{ action = "pane.copy_mode.enter" }
  if perform_err then error(perform_err, 0) end
  return true
end)

-- Added by `annorex rex install`. Remove these lines to remove Annorex.
local annorex_file = io.open(debug.getinfo(1, "S").source:match("^@?(.*)/init%.lua$") .. "/annorex.lua")
if annorex_file then
  annorex_file:close()
  require("annorex").setup{}
  rex.bind("ctrl+shift+a", "annorex_last")
  rex.bind("ctrl+shift+f", "annorex_files")
end
