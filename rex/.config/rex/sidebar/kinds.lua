local M = {}

M.COLORS = { MR = "\27[38;5;208m", Jira = "\27[94m", CI = "\27[33m", Link = "\27[90m", REX = "\27[95m", Claude = "\27[38;5;173m" }
M.WIDTH = 4

local GITLAB = {
  { "merge_requests/(%d+)", "MR", "%s!%s" },
  { "pipelines/(%d+)", "CI", "%s pipeline #%s" },
  { "jobs/(%d+)", "CI", "%s job #%s" },
}

function M.describe(url)
  local key = url:match("/browse/(%u[%u%d]*%-%d+)")
  if key then return "Jira", key end
  local project, rest = url:match("^https?://[^/]+/.-([^/]+)/%-/(.*)$")
  if project then
    for _, kind in ipairs(GITLAB) do
      local id = rest:match("^" .. kind[1] .. "%f[%D]")
      if id then return kind[2], kind[3]:format(project, id) end
    end
  end
  return "Link", (url:gsub("^https?://", ""):gsub("[?#].*$", ""):gsub("/$", ""))
end

return M
