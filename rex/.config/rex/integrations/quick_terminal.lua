-- Quick terminal: a drop-down shell in the active tab, modelled on Ghostty's quick terminal.
-- Toggling it hides the shell without ending it, so its state survives until it is shown again.

local label = "quick"
-- Ghostty's quick-terminal-position = top with quick-terminal-size = 40%, as [x, y, w, h] fractions.
local bounds = { 0, 0, 1, 0.4 }

local function find_quick_block()
  local listing, err = rex.session.list_blocks{}
  if err ~= nil then error(err, 0) end
  for _, block in ipairs(listing.blocks) do
    if block.label == label then
      return block
    end
  end
end

local function check(_, err)
  if err ~= nil then error(err, 0) end
end

rex.action{
  name     = "quick_terminal",
  title    = "Toggle Quick Terminal",
  category = "Panes",
  keywords = "quake dropdown drop-down scratch ghostty",
  run      = function(ctx)
    local view, err = rex.session.view{}
    if err ~= nil then error(err, 0) end
    local quick = find_quick_block()

    if quick == nil then
      check(rex.session.new_layer{
        window_id = view.active_window_id,
        bounds    = bounds,
        layout    = rex.layout.block{ flavor = "com.superlogical.terminal.shell", label = label },
        focus     = true,
      })
      return
    end

    -- Visible in the active tab: hide it.
    if quick.placement == "placed" and quick.window_id == view.active_window_id then
      check(rex.session.detach_block{ block_id = quick.block_id })
      return
    end

    -- Hidden, or left in another tab: bring it to the active tab.
    if quick.placement == "placed" then
      check(rex.session.detach_block{ block_id = quick.block_id })
    end
    local window
    for _, candidate in ipairs(view.windows) do
      if candidate.window_id == view.active_window_id then
        window = candidate
      end
    end
    check(rex.session.move_block{
      block_id        = quick.block_id,
      anchor_block_id = window.focused_block_id,
      direction       = "vertical",
    })
    check(rex.session.float_block{ block_id = quick.block_id, bounds = bounds })
    check(rex.session.focus_block{ block_id = quick.block_id })
  end,
}

rex.bind("ctrl+alt+cmd+shift+f19", "quick_terminal")
