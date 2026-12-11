local TERMINAL = "com.superlogical.terminal"
local SCRIPT = os.getenv("HOME") .. "/.local/bin/rex-action-list"

rex.action{
  name     = "action_list",
  title    = "Action List…",
  category = "Sessions",
  keywords = "action list steps questions claude answer todo tick",
  run      = function(ctx)
    local _, err = rex.session.new_layer{
      bounds = { 0.15, 0.1, 0.7, 0.8 },
      layout = rex.layout.block{
        flavor  = TERMINAL .. ".shell",
        label   = "action list",
        options = { command = { SCRIPT, ctx.session_id } },
      },
      focus  = true,
    }
    if err ~= nil then error(err, 0) end
  end,
}

rex.bind("cmd+shift+a", "action_list")
