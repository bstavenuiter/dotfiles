local root = debug.getinfo(1, "S").source:match("^@?(.*)/sidebar/view%.lua$")
package.path = root .. "/?.lua;" .. package.path
local notes = require("sidebar.notes")
local sections = require("sidebar.sections")
local for_you = require("sidebar.for_you")
local links = require("sidebar.links")
local reader = require("sidebar.reader")
local kinds = require("sidebar.kinds")

local REFRESH_SECONDS = 10
local FETCH_SECONDS = 60
local folder = rex.args.folder
local key = rex.args.key ~= "" and rex.args.key or nil

local ESC = "\27"
local RESET, BOLD, DIM, REVERSE = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[7m"
local RED = ESC .. "[31m"

local lines = {}
local cursor, top = 1, 1
local columns, rows = 40, 24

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

local function age(mtime)
  local seconds = os.time() - mtime
  if seconds < 3600 then return math.max(1, math.floor(seconds / 60)) .. "m" end
  if seconds < 86400 then return math.floor(seconds / 3600) .. "h" end
  return math.floor(seconds / 86400) .. "d"
end

local function wrap(text, width)
  local wrapped, line = {}, ""
  for word in text:gmatch("%S+") do
    if line ~= "" and #chars(line) + 1 + #chars(word) > width then
      wrapped[#wrapped + 1], line = line, word
    else
      line = line == "" and word or (line .. " " .. word)
    end
  end
  if line ~= "" then wrapped[#wrapped + 1] = line end
  return wrapped
end

local function build_lines()
  local context = { folder = folder, key = key, files = notes.scan(folder, key) }
  local built = {}
  for _, section in ipairs(sections) do
    local section_rows = section.rows(context)
    built[#built + 1] = { kind = "section", key = section.title, section = section, count = #section_rows }
    for _, message in ipairs(section.errors and section.errors(context) or {}) do
      for i, text in ipairs(wrap(message, math.max(1, columns - 2))) do
        built[#built + 1] = { kind = "error", key = section.title .. ":" .. message .. ":" .. i, text = text }
      end
    end
    for _, row in ipairs(section_rows) do
      built[#built + 1] = { kind = "row", key = row.path, section = section, row = row }
    end
  end
  return built
end

local function segments_of(line)
  if line.kind == "section" then
    return { { line.section.title, BOLD .. line.section.color }, { "  " .. line.count, DIM } }
  end
  if line.kind == "error" then
    return { { "  " .. line.text, RED } }
  end
  local when = age(line.row.mtime)
  local state = line.row.state and (line.row.state .. " ") or ""
  local kind = line.row.url and kinds.describe(line.row.url)
  local tag = kind and (fit(kind, kinds.WIDTH) .. " ") or ""
  return {
    { "  ", "" },
    { tag, kind and kinds.COLORS[kind] or "" },
    { fit(line.row.title, math.max(1, columns - 4 - #tag - #chars(state) - #when)) .. " ", "" },
    { state, line.section.color },
    { when, DIM },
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

local function render()
  keep_cursor_visible()
  local out = { ESC .. "[H" }
  local place = folder:gsub("^" .. os.getenv("HOME"):gsub("%p", "%%%0"), "~")
  out[#out + 1] = paint({ { " " .. (key or "Notes"), BOLD }, { "  " .. place, DIM } }, columns) .. ESC .. "[K\r\n" .. ESC .. "[K\r\n"
  for i = top, top + list_height() - 1 do
    local line = lines[i]
    if line then
      out[#out + 1] = paint(segments_of(line), columns, i == cursor)
    end
    out[#out + 1] = ESC .. "[K\r\n"
  end
  out[#out + 1] = paint({ { " j/k move · enter open · o browser · r refresh · q close", DIM } }, columns) .. ESC .. "[K"
  io.write(table.concat(out))
  io.flush()
end

local function refresh()
  local selected = lines[cursor] and lines[cursor].key
  lines = build_lines()
  for i, line in ipairs(lines) do
    if line.key == selected then
      cursor = i
      break
    end
  end
  render()
end

local function quit()
  io.write(ESC .. "[?25h" .. ESC .. "[?1049l")
  io.flush()
  rex.exec({ "sh", "-c", "stty sane </dev/tty" }, { timeout = 5 })
  reader.close()
  rex.stop(0)
end

local function open_row()
  local line = lines[cursor]
  if line == nil or line.kind ~= "row" then return end
  if line.row.url then
    rex.exec({ "open", line.row.url }, { timeout = 5 })
  else
    reader.open(line.row.path)
  end
end

local function open_row_in_browser()
  local line = lines[cursor]
  if line == nil or line.kind ~= "row" then return end
  if line.row.url then
    rex.exec({ "open", line.row.url }, { timeout = 5 })
  else
    reader.open_in_browser(line.row.path)
  end
end

local KEYS = {
  ["\r"] = "open", ["\n"] = "open", ["\27[A"] = "up", ["\27[B"] = "down", ["\27[5~"] = "page_up", ["\27[6~"] = "page_down",
  k = "up", j = "down", g = "first", G = "last", o = "browser", r = "refresh", q = "quit",
}

local function handle(name)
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
  elseif name == "open" then
    return open_row()
  elseif name == "browser" then
    return open_row_in_browser()
  elseif name == "refresh" then
    for_you.fetch(key)
    links.fetch(folder, key)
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

measure()

rex.after(0.1, function()
  io.write(ESC .. "[?1049h" .. ESC .. "[?25l" .. ESC .. "[2J")
  refresh()
  for_you.fetch(key)
  links.fetch(folder, key)
end)

rex.every(REFRESH_SECONDS, refresh)

rex.every(FETCH_SECONDS, function()
  for_you.fetch(key)
  links.fetch(folder, key)
end)

rex.every(1, function()
  reader.tick()
  local fetched = for_you.collect()
  if links.collect() or fetched then refresh() end
  if measure() then
    io.write(ESC .. "[2J")
    refresh()
  end
end)
