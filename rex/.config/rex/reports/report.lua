local view = debug.getinfo(1, "S").source:match("^@?(.*)/report%.lua$") .. "/view.lua"

rex.action{
  name     = "report",
  title    = "Report",
  category = "Reports",
  keywords = "today day week month year worked on done counts merge requests jira rex tickets claude sessions",
  run      = function(ctx)
    local _, err = rex.call("session.new_window", {
      session_id   = ctx.session_id,
      window_label = "Report",
      layout       = { block = {
        flavor  = "com.superlogical.terminal.shell",
        options = { command = { "/bin/zsh", "-lic", "exec rex do '" .. view .. "'" } },
      } },
    })
    if err then error(err, 0) end
  end,
}
