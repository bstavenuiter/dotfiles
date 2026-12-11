local view = debug.getinfo(1, "S").source:match("^@?(.*)/statistics%.lua$") .. "/statistics_view.lua"

rex.action{
  name     = "statistics",
  title    = "Statistics",
  category = "Reports",
  keywords = "statistics stats report merge requests sessions jira tickets rex 30 days",
  run      = function(ctx)
    local _, err = rex.call("session.new_window", {
      session_id   = ctx.session_id,
      window_label = "Statistics",
      layout       = { block = {
        flavor  = "com.superlogical.terminal.shell",
        options = { command = { "/bin/zsh", "-lic", "exec rex do '" .. view .. "'" } },
      } },
    })
    if err then error(err, 0) end
  end,
}
