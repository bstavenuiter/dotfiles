local view = debug.getinfo(1, "S").source:match("^@?(.*)/week%.lua$") .. "/week_view.lua"

rex.action{
  name     = "week",
  title    = "Week",
  category = "Reports",
  keywords = "week month report counts merge requests sessions jira tickets rex monday sunday",
  run      = function(ctx)
    local _, err = rex.call("session.new_window", {
      session_id   = ctx.session_id,
      window_label = "Week",
      layout       = { block = {
        flavor  = "com.superlogical.terminal.shell",
        options = { command = { "/bin/zsh", "-lic", "exec rex do '" .. view .. "'" } },
      } },
    })
    if err then error(err, 0) end
  end,
}
