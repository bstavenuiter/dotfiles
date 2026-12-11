local terminal = "com.superlogical.terminal"

local function focused_dir(ctx)
  if ctx.block_id == nil then return nil end
  local result = rex.block.call(terminal, "pwd", { block_id = ctx.block_id })
  if result == nil or result.pwd == nil then return nil end
  local path = result.pwd:gsub("^file://[^/]*", "")
  return (path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function shell_quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function is_dir(path)
  local r = rex.exec({ "test", "-d", path }, { timeout = 5 })
  return r ~= nil and r.ok
end

local function find_main(dir)
  local path = dir:gsub("/+$", "")
  while path ~= "" do
    if is_dir(path .. "/.bare") then return path, path .. "/.bare" end
    if is_dir(path .. "/.git") then return path, path .. "/.git" end
    path = path:match("^(.*)/[^/]*$")
  end
end

local function default_base(git_dir)
  local r = rex.exec({ "git", "--git-dir=" .. git_dir, "symbolic-ref", "--short", "refs/remotes/origin/HEAD" },
    { timeout = 5 })
  local ref = r and r.ok and r.stdout:gsub("%s+$", "") or ""
  return ref ~= "" and ref:gsub("^origin/", "") or "main"
end

local VALET = os.getenv("HOME") .. "/.config/valet"

local function served_by_valet(main, main_name)
  local file = io.open(VALET .. "/config.json")
  if file then
    local ok, config = pcall(rex.json.decode, file:read("*a"))
    file:close()
    for _, path in ipairs(ok and type(config) == "table" and config.paths or {}) do
      if path == main then return true end
    end
  end
  local sites = rex.exec({ "ls", VALET .. "/Sites" }, { timeout = 5 })
  local suffix = "." .. main_name
  for site in ((sites and sites.stdout) or ""):gmatch("[^\n]+") do
    if site:sub(-#suffix) == suffix then return true end
  end
  return false
end

local function ask(title, value, placeholder)
  local answer, why = rex.ui.input{ title = title, value = value, placeholder = placeholder, timeout = 600 }
  if answer == nil and why ~= "cancelled" and why ~= "busy" then
    error(title .. ": no answer (" .. why .. ")", 0)
  end
  return answer
end

local function add_script(git_dir, branch, base, folder)
  local git = "git --git-dir=" .. shell_quote(git_dir)
  local b, f = shell_quote(branch), shell_quote(folder)
  return git .. " fetch origin; "
    .. "if " .. git .. " rev-parse --verify --quiet refs/heads/" .. b .. " >/dev/null; then "
    .. git .. " worktree add " .. f .. " " .. b .. "; "
    .. "elif " .. git .. " rev-parse --verify --quiet refs/remotes/origin/" .. b .. " >/dev/null; then "
    .. git .. " worktree add --track -b " .. b .. " " .. f .. " origin/" .. b .. "; "
    .. "else start=origin/" .. shell_quote(base) .. "; "
    .. git .. " rev-parse --verify --quiet \"$start\" >/dev/null || start=" .. shell_quote(base) .. "; "
    .. git .. " worktree add --no-track -b " .. b .. " " .. f .. " \"$start\"; "
    .. "fi && cd " .. f .. "; exec /bin/zsh -l"
end

rex.action{
  name     = "create_worktree",
  title    = "Create Worktree…",
  category = "Git",
  keywords = "git worktree branch new valet",
  args     = { name = "string?", valet = "string?", base = "string?", dir = "string?" },
  run      = function(ctx, args)
    local dir = args.dir or focused_dir(ctx)
    if dir == nil then error("Create worktree: no folder; focus a terminal or pass dir=", 0) end
    local main, git_dir = find_main(dir)
    if main == nil then error("Create worktree: " .. dir .. " is not in a git repo", 0) end
    local main_name = main:match("([^/]+)$")
    local default_valet = served_by_valet(main, main_name) and main_name or ""

    local name, valet, base = args.name, args.valet, args.base
    if name == nil then
      name = ask("Worktree name", nil, "Such as TICKET-1232")
      if name == nil or name == "" then return end
      valet = valet or ask("Valet name after the dot", default_valet, "Empty leaves the dot out")
      if valet == nil then return end
      base = base or ask("Start from branch", default_base(git_dir))
      if base == nil then return end
    end
    valet = valet or default_valet
    if base == nil or base == "" then base = default_base(git_dir) end

    local branch = name:find("/", 1, true) and name or ("feature/" .. name)
    local leaf = name:match("([^/]+)$")
    local folder = main .. "/" .. leaf .. (valet ~= "" and ("." .. valet) or "")

    local window, err = rex.session.new_window{
      window_label = leaf,
      layout = rex.layout.block{
        flavor  = terminal .. ".shell",
        options = { command = { "/bin/zsh", "-lc", add_script(git_dir, branch, base, folder) }, cwd = main },
      },
    }
    if window == nil then error(err, 0) end
    return { worktree = folder, branch = branch, base = base, window_id = window.window_id }
  end,
}
