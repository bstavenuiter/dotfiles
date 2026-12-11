local root = debug.getinfo(1, "S").source:match("^@?(.*)/inbox/view%.lua$")
package.path = root .. "/?.lua;" .. package.path
local sources = require("inbox.sources")

local REFRESH_SECONDS = 300
local state_dir = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/rex-inbox"
local cache_path = state_dir .. "/inbox.json"
local selected_path = state_dir .. "/selected.json"

local ESC = "\27"
local RESET, BOLD, DIM, REVERSE = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[7m"
local SECTION_COLORS = { Review = ESC .. "[35m", Work = ESC .. "[33m", ["Other MRs"] = ESC .. "[36m" }
local BLUE = ESC .. "[34m"

local inbox = { at = 0, sections = {} }
local refreshing = false
local notice = nil
local notice_timer = nil
local folded = {}
local lines = {}
local cursor, top = 1, 1
local columns, rows = 80, 24

local function read_cache()
  local file = io.open(cache_path)
  if file == nil then
    return
  end
  local cached = rex.json.decode(file:read("*a"))
  file:close()
  if type(cached) == "table" and cached.sections then
    inbox = cached
  end
end

local function write_cache()
  rex.exec({ "mkdir", "-p", state_dir }, { timeout = 5 })
  local file = io.open(cache_path, "w")
  if file then
    file:write(rex.json.encode(inbox))
    file:close()
  end
end

local function chars(text)
  local list = {}
  for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    list[#list + 1] = char
  end
  return list
end

local function fit(text, width)
  local list = chars(text)
  if #list <= width then
    return text .. string.rep(" ", width - #list)
  end
  if width <= 1 then
    return string.rep("…", width)
  end
  return table.concat(list, "", 1, width - 1) .. "…"
end

local function counts()
  local parts = {}
  for _, section in ipairs(inbox.sections) do
    if section.count ~= "" then
      parts[#parts + 1] = section.count
    end
  end
  return parts
end

local function report_status()
  local state = refreshing and "working" or "idle"
  io.write(ESC .. "]7501;state=" .. state .. ":app=inbox" .. ESC .. "\\")

  local parts = counts()
  local label = #parts > 0 and ("Inbox · " .. table.concat(parts, " · ")) or "Inbox"
  rex.session.set_label({ label = label })
end

local function build_lines()
  lines = {}
  local function add_group(section, group, path, depth)
    local inner = depth
    if group.title ~= "" then
      local key = path .. "/" .. group.title
      lines[#lines + 1] = { kind = "group", key = key, depth = depth, section = section, group = group }
      if folded[key] then
        return
      end
      path, inner = key, depth + 1
    end
    for _, row in ipairs(group.rows) do
      lines[#lines + 1] = { kind = "row", key = row.url, depth = inner + (row.nested and 1 or 0), section = section, row = row }
    end
    for _, child in ipairs(group.groups) do
      add_group(section, child, path, inner)
    end
  end
  for _, section in ipairs(inbox.sections) do
    local key = section.title
    lines[#lines + 1] = { kind = "section", key = key, depth = 0, section = section }
    if not folded[key] then
      for _, group in ipairs(section.groups) do
        add_group(section, group, key, 1)
      end
    end
  end
end

local function segments_of(line)
  local color = SECTION_COLORS[line.section.title] or ""
  local indent = string.rep("  ", line.depth)
  if line.kind == "section" then
    local arrow = folded[line.key] and "▸ " or "▾ "
    return {
      { indent .. arrow, DIM },
      { line.section.title, BOLD .. color },
      { "  " .. line.section.summary, DIM },
    }
  elseif line.kind == "group" then
    local arrow = folded[line.key] and "▸ " or "▾ "
    return { { indent .. arrow, DIM }, { line.group.title, color } }
  end
  local row = line.row
  local icon = row.kind == "ticket" and "◇ " or "⑂ "
  local status_style = DIM
  if row.kind == "ticket" and sources.rank(row.status) == 0 then
    status_style = BLUE
  end
  local reference_style = (row.kind == "mr" and row.draft) and (DIM .. color) or color
  return {
    { indent .. "  " .. icon, DIM },
    { fit(row.reference, 32 - #indent) .. "  ", reference_style },
    { fit(row.status, 20) .. "  ", status_style },
    { row.title, "" },
  }
end

local function paint(segments, width, selected)
  local out, left = {}, width
  for _, segment in ipairs(segments) do
    if left <= 0 then
      break
    end
    local text = segment[1]
    local length = #chars(text)
    if length > left then
      text, length = fit(text, left), left
    end
    out[#out + 1] = (selected and REVERSE or "") .. segment[2] .. text .. RESET
    left = left - length
  end
  if selected and left > 0 then
    out[#out + 1] = REVERSE .. string.rep(" ", left) .. RESET
  end
  return table.concat(out)
end

local function list_height()
  return math.max(1, rows - 3)
end

local function keep_cursor_visible()
  cursor = math.max(1, math.min(cursor, #lines))
  local height = list_height()
  if cursor < top then
    top = cursor
  elseif cursor >= top + height then
    top = cursor - height + 1
  end
  top = math.max(1, math.min(top, math.max(1, #lines - height + 1)))
end

local written_selection

local function session_key(line)
  if line == nil or line.kind ~= "row" then
    return nil
  end
  return line.row.kind == "ticket" and line.row.reference or sources.key_in(line.row.title)
end

local function write_selection()
  local line = lines[cursor]
  local key = line and line.kind == "row" and line.row.kind == "ticket" and line.row.reference or ""
  local selection = rex.json.encode({ block_id = rex.block_id, key = key, session_key = session_key(line) or "" })
  if selection == written_selection then
    return
  end
  written_selection = selection
  local file = io.open(selected_path, "w")
  if file then
    file:write(selection)
    file:close()
  end
end

local function render()
  keep_cursor_visible()
  write_selection()
  local out = { ESC .. "[H" }
  local updated = inbox.at > 0 and ("updated " .. os.date("%H:%M", inbox.at)) or "not fetched yet"
  local header = { { " Inbox", BOLD }, { "  " .. updated, DIM } }
  if refreshing then
    header[#header + 1] = { "  refreshing…", BLUE }
  end
  out[#out + 1] = paint(header, columns) .. ESC .. "[K\r\n" .. ESC .. "[K\r\n"
  for i = top, top + list_height() - 1 do
    local line = lines[i]
    if line then
      out[#out + 1] = paint(segments_of(line), columns, i == cursor)
    end
    out[#out + 1] = ESC .. "[K\r\n"
  end
  local footer = notice and { " " .. notice, BLUE }
    or { " j/k move · enter ticket session, open or fold · o browser · c session · space fold · r refresh · q quit", DIM }
  out[#out + 1] = paint({ footer }, columns)
  out[#out + 1] = ESC .. "[K"
  io.write(table.concat(out))
  io.flush()
end

local function selected_key()
  return lines[cursor] and lines[cursor].key
end

local function rebuild(keep_key)
  build_lines()
  for i, line in ipairs(lines) do
    if line.key == keep_key then
      cursor = i
      break
    end
  end
  render()
end

local function refresh()
  if refreshing then
    return
  end
  refreshing = true
  render()
  report_status()
  rex.after(0.05, function()
    local key = selected_key()
    inbox = sources.fetch()
    refreshing = false
    write_cache()
    rebuild(key)
    report_status()
  end)
end

local function toggle_fold(line, fold)
  if line.kind == "row" then
    return
  end
  if fold == nil then
    fold = not folded[line.key]
  end
  folded[line.key] = fold or nil
  rebuild(line.key)
end

local function flash(text)
  notice = text
  render()
  if notice_timer then
    notice_timer:cancel()
  end
  notice_timer = rex.after(6, function()
    notice = nil
    render()
  end)
end

local function open_session()
  local line = lines[cursor]
  if line ~= nil and line.kind == "row" and session_key(line) == nil then
    flash("this merge request names no ticket")
  end
end

local function open_in_browser()
  local line = lines[cursor]
  if line and line.kind == "row" then
    rex.exec({ "open", line.row.url }, { timeout = 5 })
  end
end

local function activate()
  local line = lines[cursor]
  if line == nil then
    return
  end
  if line.kind ~= "row" then
    toggle_fold(line)
  elseif line.row.kind ~= "ticket" then
    open_in_browser()
  end
end

local function quit()
  os.remove(selected_path)
  rex.session.set_label({ label = "Inbox" })
  io.write(ESC .. "]7501;state=clear" .. ESC .. "\\" .. ESC .. "[?25h" .. ESC .. "[?1049l")
  io.flush()
  rex.exec({ "sh", "-c", "stty sane </dev/tty" }, { timeout = 5 })
  rex.stop(0)
end

local KEYS = {
  ["\27[A"] = "up", ["\27[B"] = "down", ["\27[C"] = "unfold", ["\27[D"] = "fold",
  ["\27[5~"] = "page_up", ["\27[6~"] = "page_down",
  k = "up", j = "down", l = "unfold", h = "fold", g = "first", G = "last",
  ["\r"] = "activate", ["\n"] = "activate", o = "browser", c = "session",
  [" "] = "toggle", r = "refresh", q = "quit",
}

local function handle(name)
  local line = lines[cursor]
  if name == "up" then
    cursor = cursor - 1
  elseif name == "down" then
    cursor = cursor + 1
  elseif name == "page_up" then
    cursor = cursor - list_height()
  elseif name == "page_down" then
    cursor = cursor + list_height()
  elseif name == "first" then
    cursor = 1
  elseif name == "last" then
    cursor = #lines
  elseif name == "activate" then
    return activate()
  elseif name == "toggle" and line then
    return toggle_fold(line)
  elseif name == "fold" and line then
    return toggle_fold(line, true)
  elseif name == "unfold" and line then
    return toggle_fold(line, false)
  elseif name == "browser" then
    return open_in_browser()
  elseif name == "session" then
    return open_session()
  elseif name == "refresh" then
    return refresh()
  elseif name == "quit" then
    return quit()
  end
  render()
end

local pending = ""

local function process_input()
  while pending ~= "" do
    local sequence = pending:match("^\27%[%d*~") or pending:match("^\27%[%a")
    if sequence == nil and pending:sub(1, 1) == ESC and #pending < 3 then
      return
    end
    sequence = sequence or pending:sub(1, 1)
    pending = pending:sub(#sequence + 1)
    if KEYS[sequence] then
      handle(KEYS[sequence])
    end
  end
end

local function on_input(data)
  pending = pending .. data
  rex.after(0, process_input)
end

local function measure()
  local size = rex.block.call("com.superlogical.terminal", "size", { block_id = rex.block_id })
  if size and (size.columns ~= columns or size.rows ~= rows) then
    columns, rows = size.columns, size.rows
    return true
  end
  return false
end

assert(rex.exec.start(
  { "sh", "-c", "stty -icanon -echo min 1 </dev/tty; exec dd bs=1 </dev/tty 2>/dev/null" },
  { stdout = on_input }
))

read_cache()
build_lines()
measure()

rex.after(0.1, function()
  io.write(ESC .. "[?1049h" .. ESC .. "[?25l" .. ESC .. "[2J")
  render()
  report_status()
  refresh()
end)

rex.every(REFRESH_SECONDS, refresh)

rex.every(1, function()
  if measure() then
    io.write(ESC .. "[2J")
    render()
  end
end)
