local M = {}

local BD = "/opt/homebrew/bin/bd"
local ENV = { PATH = "/opt/homebrew/bin:/usr/local/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin") }
local MODULE_DIR = debug.getinfo(1, "S").source:match("^@?(.*)/beads%.lua$")

function M.root()
  local r = rex.exec({ "git", "rev-parse", "--path-format=absolute", "--git-common-dir" }, { cwd = MODULE_DIR, timeout = 5 })
  if r == nil or not r.ok then return nil end
  return (r.stdout:gsub("%s+$", ""):gsub("/%.git$", ""))
end

local function bd(args)
  local root = M.root()
  if root == nil then return nil, "bd: no git checkout found" end
  local argv = { BD }
  for _, arg in ipairs(args) do argv[#argv + 1] = arg end
  local r, err = rex.exec(argv, { cwd = root, env = ENV, timeout = 20 })
  if r == nil then return nil, "bd: " .. tostring(err) end
  if not r.ok then return nil, "bd " .. args[1] .. ": " .. ((r.stderr or ""):match("[^\n]+") or "failed") end
  return r.stdout
end

function M.list()
  local out, err = bd({ "list", "--all", "--json", "--limit", "0" })
  if out == nil then return nil, err end
  local ok, issues = pcall(rex.json.decode, out)
  if not ok or type(issues) ~= "table" then return nil, "bd list: no JSON" end
  return issues
end

function M.create(id, title, output, description)
  local args = { "create", "--silent", "--id", id, "--title", title, "--type", "task", "--acceptance", output }
  if description ~= "" then
    args[#args + 1] = "--description"
    args[#args + 1] = description
  end
  local out, err = bd(args)
  if out == nil then error(err, 0) end
end

return M
