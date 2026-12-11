-- GitLab integration: actions that work on the git repository of the focused pane.

-- The Rex server's PATH has no Homebrew, where glab lives.
local glab_env = { PATH = "/opt/homebrew/bin:" .. (os.getenv("PATH") or "") }

local function pane_directory(block_id)
  local terminal = rex.block.call("com.superlogical.terminal", "pwd", { block_id = block_id })
  if terminal == nil or terminal.pwd == nil then
    error("the focused pane has not reported its directory", 0)
  end
  return (terminal.pwd:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

local function git(dir, ...)
  local r = rex.exec({ "git", ... }, { cwd = dir, timeout = 5 })
  if r == nil or not r.ok then
    error(dir .. " is not a git repository with a remote", 0)
  end
  return (r.stdout:gsub("%s+$", ""))
end

local function url_encode(text)
  return (text:gsub("[^%w%-%._~]", function(char)
    return string.format("%%%02X", string.byte(char))
  end))
end

-- Opens the merge request for the branch checked out in the focused pane.
-- When the branch has no merge request yet, opens GitLab's "new merge request" page for it.
rex.action{
  name     = "open_mr",
  title    = "Open Merge Request for Current Branch",
  category = "GitLab",
  keywords = "git gitlab mr merge request glab",
  run      = function(ctx)
    local dir = pane_directory(ctx.block_id)
    local branch = git(dir, "rev-parse", "--abbrev-ref", "HEAD")
    if branch == "HEAD" then
      error("the pane is on a detached HEAD, not a branch", 0)
    end

    local url
    local mr = rex.exec({ "glab", "mr", "view", branch, "-F", "json" }, { cwd = dir, timeout = 15, env = glab_env })
    if mr ~= nil and mr.ok then
      local view = rex.json.decode(mr.stdout:match("{.*}") or "")
      url = view and view.web_url
    end

    local created = url == nil
    if created then
      local project = git(dir, "remote", "get-url", "origin")
        :gsub("%.git$", "")
        :gsub("^git@([^:]+):", "https://%1/")
        :gsub("^ssh://git@([^/]+)/", "https://%1/")
      url = project .. "/-/merge_requests/new?merge_request%5Bsource_branch%5D=" .. url_encode(branch)
    end

    rex.exec({ "open", url }, { timeout = 5 })
    return { branch = branch, url = url, created = created }
  end,
}
