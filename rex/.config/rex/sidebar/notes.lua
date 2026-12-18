local M = {}

local PRUNED = { ".git", "node_modules", "vendor" }

function M.scan(folder, key)
  local argv = { "find", "-E", folder, "-mindepth", "1", "-maxdepth", "6", "(", "-type", "d", "(" }
  for _, name in ipairs(PRUNED) do
    argv[#argv + 1] = "-name"
    argv[#argv + 1] = name
    argv[#argv + 1] = "-o"
  end
  local other_ticket = { "(", "-regex", ".*/[A-Z][A-Z0-9]*-[0-9]+[^/]*" }
  if key then
    for _, part in ipairs({ "!", "-name", key, "!", "-name", key .. "[!0-9]*" }) do
      other_ticket[#other_ticket + 1] = part
    end
  end
  other_ticket[#other_ticket + 1] = ")"
  for _, part in ipairs(other_ticket) do
    argv[#argv + 1] = part
  end
  for _, part in ipairs({ ")", "-prune", ")", "-o", "(", "-type", "f", "(", "-iname", "*.md", "-o", "-iname", "*.html", ")", "-exec", "stat", "-f", "%m %N", "{}", "+", ")" }) do
    argv[#argv + 1] = part
  end

  local result = rex.exec(argv, { timeout = 10 })
  local files = {}
  for line in ((result and result.stdout) or ""):gmatch("[^\n]+") do
    local mtime, path = line:match("^(%d+) (.+)$")
    if path then
      files[#files + 1] = { path = path, name = path:sub(#folder + 2), mtime = tonumber(mtime) }
    end
  end
  table.sort(files, function(a, b) return a.mtime > b.mtime end)
  return files
end

function M.is_runbook(file)
  return file.path:match("[^/]+$"):lower():find("runbook", 1, true) ~= nil
end

return M
