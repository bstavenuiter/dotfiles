local root = debug.getinfo(1, "S").source:match("^@?(.*)/today/view%.lua$")
package.path = root .. "/?.lua;" .. package.path
local sources = require("today.sources")
local kinds = require("sidebar.kinds")

local STATE_DIR = os.getenv("HOME") .. "/.local/state/rex-cockpit"
local SELECTED = STATE_DIR .. "/today-selected.json"
local GROUPS = {
  { kind = "MR", title = "Merge requests" },
  { kind = "Jira", title = "Jira tickets done" },
  { kind = "REX", title = "REX tickets landed" },
  { kind = "Claude", title = "Claude sessions" },
}
local TAG_WIDTH = 7

local ESC = "\27"
local RESET, BOLD, DIM, REVERSE, BLUE, RED = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[7m", ESC .. "[34m", ESC .. "[31m"

local offset = 0
local rows = {}
local errors = {}
local jobs
local lines = {}
local cursor, top = 1, 1
local columns, height = 80, 24
local notice, notice_timer

local function chars(text)
  local list = {}
  for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do list[#list + 1] = char end
  return list
end

local function fit(text, width)
  local list = chars(text)
  if #list <= width then return text .. string.rep(" ", width - #list) end
  if width <= 1 then return string.rep("…", width) end
  return table.concat(list, "", 1, width - 1) .. "…"
end

local function paint(segments, width, selected)
  local out, left = {}, width
  for _, segment in ipairs(segments) do
    if left <= 0 then break end
    local text, length = segment[1], #chars(segment[1])
    if length > left then text, length = fit(text, left), left end
    out[#out + 1] = (selected and REVERSE or "") .. segment[2] .. text .. RESET
    left = left - length
  end
  if selected and left > 0 then out[#out + 1] = REVERSE .. string.rep(" ", left) .. RESET end
  return table.concat(out)
end

local function build_lines()
  lines = {}
  for _, group in ipairs(GROUPS) do
    local list = rows[group.kind]
    lines[#lines + 1] = { group = group, count = list and #list or nil }
    for _, row in ipairs(list or {}) do lines[#lines + 1] = { row = row } end
  end
end

local function list_height()
  return math.max(1, height - 3)
end

local function first_row(from, step)
  local i = from
  while lines[i] and lines[i].row == nil do i = i + step end
  return lines[i] and i or nil
end

local function move(to)
  to = math.max(1, math.min(to, #lines))
  local step = to < cursor and -1 or 1
  cursor = first_row(to, step) or first_row(to, -step) or 1
  if cursor < top then top = cursor end
  if cursor >= top + list_height() then top = cursor - list_height() + 1 end
  top = math.max(1, math.min(top, math.max(1, #lines - list_height() + 1)))
end

local function selected_row()
  return lines[cursor] and lines[cursor].row
end

local written
local function write_selection()
  local row = selected_row()
  local selection = { block_id = rex.block_id }
  if row and row.kind == "Claude" then selection.session_id = row.session_id end
  if row and row.kind == "REX" then selection.rex_ticket = row.key end
  local text = rex.json.encode(selection)
  if text == written then return end
  written = text
  local file = io.open(SELECTED, "w")
  if file then
    file:write(text)
    file:close()
  end
end

local function day_name()
  if offset == 0 then return "Today" end
  if offset == -1 then return "Yesterday" end
  return os.date("%A %d %B", sources.day_start(offset))
end

local function segments_of(line)
  if line.group then
    local count = line.count == nil and "loading…" or tostring(line.count)
    return { { line.group.title, BOLD }, { "  " .. count, DIM } }
  end
  local row = line.row
  return {
    { "  " .. fit(row.kind, TAG_WIDTH), kinds.COLORS[row.kind] or "" },
    { os.date("%H:%M", row.at) .. "  ", DIM },
    { row.kind == "REX" and (row.key .. "  " .. row.title) or row.title, "" },
    { row.detail and ("  " .. row.detail) or "", DIM },
  }
end

local function render()
  move(cursor)
  write_selection()
  local out = { ESC .. "[H" }
  local header = { { " " .. day_name(), BOLD }, { "  " .. os.date("%Y-%m-%d", sources.day_start(offset)), DIM } }
  if jobs then header[#header + 1] = { "  fetching GitLab and Jira…", BLUE } end
  out[#out + 1] = paint(header, columns) .. ESC .. "[K\r\n"
  out[#out + 1] = paint({ { #errors > 0 and (" " .. table.concat(errors, " · ")) or "", RED } }, columns) .. ESC .. "[K\r\n"
  for i = top, top + list_height() - 1 do
    if lines[i] then out[#out + 1] = paint(segments_of(lines[i]), columns, i == cursor) end
    out[#out + 1] = ESC .. "[K\r\n"
  end
  local footer = notice and { " " .. notice, BLUE }
    or { " j/k move · enter open · [ previous day · ] next day · q close", DIM }
  out[#out + 1] = paint({ footer }, columns) .. ESC .. "[K"
  io.write(table.concat(out))
  io.flush()
end

local function flash(text)
  notice = text
  render()
  if notice_timer then notice_timer:cancel() end
  notice_timer = rex.after(4, function()
    notice = nil
    render()
  end)
end

local function load_day()
  local since, before = sources.day_start(offset), sources.day_start(offset + 1)
  local rex_tickets, problem = sources.rex_tickets(since, before)
  rows = { REX = rex_tickets, Claude = sources.sessions(since, before) }
  errors = { problem }
  jobs = sources.start_remote(offset)
  cursor, top = 1, 1
  build_lines()
  move(1)
  io.write(ESC .. "[2J")
  render()
end

rex.every(0.5, function()
  if jobs == nil or sources.running(jobs) then return end
  local done = jobs
  jobs = nil
  local result = sources.collect(done)
  rows.MR, rows.Jira = result.mrs or {}, result.tickets or {}
  for _, problem in ipairs(result.errors) do errors[#errors + 1] = problem end
  local row = selected_row()
  build_lines()
  for i, line in ipairs(lines) do
    if line.row == row then cursor = i end
  end
  render()
end)

local function activate()
  local row = selected_row()
  if row == nil then return end
  if row.url then
    rex.exec({ "open", row.url }, { timeout = 5 })
  elseif row.kind == "Claude" then
    flash("that session is closed")
  end
end

local function quit()
  os.remove(SELECTED)
  io.write(ESC .. "[?25h" .. ESC .. "[?1049l")
  io.flush()
  rex.exec({ "sh", "-c", "stty sane </dev/tty" }, { timeout = 5 })
  rex.stop(0)
end

local function handle(sequence)
  if sequence == "k" or sequence == "\27[A" then
    move(cursor - 1)
  elseif sequence == "j" or sequence == "\27[B" then
    move(cursor + 1)
  elseif sequence == "\r" or sequence == "\n" then
    return activate()
  elseif sequence == "[" then
    offset = offset - 1
    return load_day()
  elseif sequence == "]" then
    if offset == 0 then return flash("today is the last day") end
    offset = offset + 1
    return load_day()
  elseif sequence == "q" then
    return quit()
  end
  render()
end

local pending = ""
local function on_input(data)
  pending = pending .. data
  rex.after(0, function()
    while pending ~= "" do
      local sequence = pending:match("^\27%[%a")
      if sequence == nil and pending:sub(1, 1) == ESC and #pending < 3 then return end
      sequence = sequence or pending:sub(1, 1)
      pending = pending:sub(#sequence + 1)
      handle(sequence)
    end
  end)
end

local function measure()
  local size = rex.block.call("com.superlogical.terminal", "size", { block_id = rex.block_id })
  if size and (size.columns ~= columns or size.rows ~= height) then
    columns, height = size.columns, size.rows
    return true
  end
  return false
end

assert(rex.exec.start(
  { "sh", "-c", "stty -icanon -echo min 1 </dev/tty; exec dd bs=1 </dev/tty 2>/dev/null" },
  { stdout = on_input }
))

rex.exec({ "mkdir", "-p", STATE_DIR }, { timeout = 5 })
measure()
io.write(ESC .. "[?1049h" .. ESC .. "[?25l")
load_day()

rex.every(1, function()
  if measure() then
    io.write(ESC .. "[2J")
    render()
  end
end)
