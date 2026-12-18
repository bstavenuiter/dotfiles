local M = {}

local NOTES_DIR = os.getenv("HOME") .. "/.local/state/rex-cockpit/notes"
local ENV = { PATH = "/opt/homebrew/bin:/usr/local/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin") }
local LABEL = "sidebar-note"
local LIST_RATIO = 0.35
local LINK_FILTER = debug.getinfo(1, "S").source:match("^@?(.*)/reader%.lua$") .. "/note_links.lua"
local STYLE = [[
body { margin: 0; background: #fff; color: #1f2328;
  font: 16px/1.5 -apple-system, BlinkMacSystemFont, "Segoe UI", "Noto Sans", Helvetica, Arial, sans-serif; }
main { max-width: 980px; margin: 0 auto; padding: 24px 32px; }
h1, h2, h3, h4, h5, h6 { margin: 24px 0 16px; font-weight: 600; line-height: 1.25; }
h1 { font-size: 2em; padding-bottom: .3em; border-bottom: 1px solid #d1d9e0; }
h2 { font-size: 1.5em; padding-bottom: .3em; border-bottom: 1px solid #d1d9e0; }
h3 { font-size: 1.25em; }
h4 { font-size: 1em; }
p, ul, ol, blockquote, pre, table { margin: 0 0 16px; }
a { color: #0969da; text-decoration: none; }
a:hover { text-decoration: underline; }
code { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 85%; background: #818b981f;
  padding: .2em .4em; border-radius: 6px; }
pre { font-size: 85%; line-height: 1.45; background: #f6f8fa; padding: 16px; border-radius: 6px; overflow: auto; }
pre code { font-size: 100%; background: none; padding: 0; }
blockquote { padding: 0 1em; color: #59636e; border-left: .25em solid #d1d9e0; }
table { border-collapse: collapse; display: block; width: max-content; max-width: 100%; overflow: auto; }
th, td { border: 1px solid #d1d9e0; padding: 6px 13px; }
th { font-weight: 600; }
tr:nth-child(2n) { background: #f6f8fa; }
hr { height: .25em; border: 0; background: #d1d9e0; margin: 24px 0; }
img { max-width: 100%; }
]]

local note
local block_id, browser
local listing
local handled_url

local function decode(text)
  return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function file_url(path)
  return "file://" .. path:gsub("[^%w/%._~%-]", function(char) return string.format("%%%02X", char:byte()) end)
end

local function escape_html(text)
  return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function modified(path)
  local result = rex.exec({ "stat", "-f", "%m", path }, { timeout = 5 })
  return result and result.ok and tonumber(result.stdout) or nil
end

local function render(path)
  if path:lower():match("%.html$") then
    return { path = path, html = path, mtime = modified(path) }
  end
  local html = NOTES_DIR .. "/" .. path:gsub("[^%w%.%-]", "-") .. ".html"
  local result = rex.exec({ "pandoc", "-f", "gfm", "-t", "html", "--lua-filter", LINK_FILTER, path },
    { env = ENV, timeout = 10 })
  local body = result and result.ok and result.stdout
    or "<pre>" .. escape_html((result and result.stderr) or "pandoc did not run") .. "</pre>"
  rex.exec({ "mkdir", "-p", NOTES_DIR }, { timeout = 5 })
  local file = assert(io.open(html, "w"))
  file:write('<!doctype html><html><head><meta charset="utf-8"><title>', escape_html(path:match("[^/]+$")),
    "</title><style>", STYLE, "</style></head><body><main>", body, "</main></body></html>")
  file:close()
  return { path = path, html = html, mtime = modified(path) }
end

local function in_browser(...)
  if browser == nil then return end
  rex.exec.start({ "sh", "-c",
    'b=$1; shift; terminal-browser action --browser "$b" -- "$@" >/dev/null; terminal-browser action --browser "$b" done >/dev/null',
    "sh", browser, ... }, { env = ENV, timeout = 10, detach = true })
end

local function show()
  in_browser("eval", "location.replace(" .. rex.json.encode(file_url(note.html)) .. ")")
end

local function pane_open()
  return block_id ~= nil and rex.session.describe_block{ block_id = block_id } ~= nil
end

function M.open_in_browser(path)
  rex.exec({ "open", file_url(render(path).html) }, { timeout = 5 })
end

function M.open(path)
  note = render(path)
  if pane_open() then
    return show()
  end
  browser = nil
  local result, err = rex.session.new_split{
    anchor_id = rex.block_id,
    direction = "vertical",
    side      = "after",
    ratio     = LIST_RATIO,
    layout    = rex.layout.block{
      flavor  = "com.superlogical.terminal.shell",
      label   = LABEL,
      options = { command = { "/bin/zsh", "-lc", 'exec terminal-browser open "$0"', file_url(note.html) } },
    },
  }
  if result == nil then error(err, 0) end
  block_id = result.block_ids[1]
end

local function visit(url)
  if url == nil or url == "" or url:match("^about:") then return end
  local path = url:match("^file://[^/]*(/[^#?]*)")
  path = path and decode(path)
  if path and (path == note.html or path:sub(1, #NOTES_DIR + 1) == NOTES_DIR .. "/") then
    handled_url = nil
    if path ~= note.html then show() end
    return
  end
  local markdown = path and (path:lower():match("%.md$") or path:lower():match("%.html$"))
  if url ~= handled_url then
    handled_url = url
    if markdown then
      note = render(path)
    else
      rex.exec({ "open", url }, { timeout = 5 })
    end
  end
  if markdown then show() else in_browser("back") end
end

local function follow(output)
  local ok, data = pcall(rex.json.decode, output)
  if not ok or type(data) ~= "table" then return end
  for _, candidate in ipairs(data.browsers or {}) do
    if candidate.pane and candidate.pane.pane == block_id then
      browser = candidate.key
      for _, tab in ipairs(candidate.tabs or {}) do
        if tab.active then visit(tab.url) end
      end
    end
  end
end

function M.tick()
  if note == nil then return end
  local mtime = modified(note.path)
  if mtime and mtime ~= note.mtime then
    note = render(note.path)
    in_browser("reload")
  end
  if listing and listing:running() then return end
  local result = listing and listing:wait()
  listing = nil
  if result and result.ok then follow(result.stdout) end
  if pane_open() then
    listing = rex.exec.start({ "terminal-browser", "ls", "--all", "--json" }, { env = ENV, timeout = 10, detach = true })
  end
end

function M.close()
  if pane_open() then
    rex.call("block.close", { session_id = rex.session_id, block_id = block_id })
  end
end

return M
