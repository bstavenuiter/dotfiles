local root = debug.getinfo(1, "S").source:match("^@?(.*)/reports/week_view%.lua$")
package.path = root .. "/?.lua;" .. package.path
local counts = require("reports.counts")

local ESC = "\27"
local RESET, BOLD, DIM, RED = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[31m"
local DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local MONTHS = { "January", "February", "March", "April", "May", "June",
  "July", "August", "September", "October", "November", "December" }
local LABEL, CELL = 17, 6

local mode = "week"
local offset = 0
local results = {}
local bounds = {}
local columns = {}
local jobs = {}

local function day_of_month(at)
  return tostring(os.date("*t", at).day)
end

local function week_columns()
  local today = os.date("*t")
  local since_monday = (today.wday + 5) % 7
  bounds = counts.bounds({ year = today.year, month = today.month, day = today.day - since_monday + 7 * offset }, 7)
  columns = {}
  for i, day in ipairs(DAYS) do
    columns[i] = { head = day, sub = day_of_month(bounds[i]), from = i, to = i }
  end
end

local function month_columns()
  local today = os.date("*t")
  local days = os.date("*t", os.time({ year = today.year, month = today.month + offset + 1, day = 0, hour = 0 })).day
  bounds = counts.bounds({ year = today.year, month = today.month + offset, day = 1 }, days)
  columns = {}
  local from = 1
  for i = 1, days do
    if i == days or os.date("*t", bounds[i]).wday == 1 then
      columns[#columns + 1] = { head = from == i and tostring(i) or (from .. "–" .. i), sub = "", from = from, to = i }
      from = i + 1
    end
  end
end

local function compute_bounds()
  if mode == "week" then week_columns() else month_columns() end
end

local function cell(text, color)
  local width = select(2, text:gsub("[^\128-\191]", ""))
  return string.rep(" ", CELL - width) .. (color or "") .. text .. RESET
end

local function line_of(stat)
  local result = results[stat.id]
  local label = " " .. stat.color .. BOLD .. stat.name .. string.rep(" ", LABEL - 1 - #stat.name) .. RESET
  if result == nil then
    return label .. DIM .. "counting…" .. RESET
  elseif result.error then
    return label .. RED .. result.error .. RESET
  end
  local out, sum = { label }, 0
  for _, column in ipairs(columns) do
    local n = 0
    for i = column.from, column.to do n = n + result.days[i] end
    sum = sum + n
    out[#out + 1] = n == 0 and cell("·", DIM) or cell(tostring(n), stat.color)
  end
  out[#out + 1] = "  " .. cell(tostring(sum), stat.color .. BOLD)
  return table.concat(out)
end

local function title()
  if offset == 0 then return "this " .. mode end
  if offset == -1 then return "last " .. mode end
  if offset == 1 then return "next " .. mode end
  return offset < 0 and (-offset .. " " .. mode .. "s ago") or (offset .. " " .. mode .. "s ahead")
end

local function period()
  local first = os.date("*t", bounds[1])
  if mode == "month" then return MONTHS[first.month] .. " " .. first.year end
  return "Mon " .. os.date("%d %b", bounds[1]) .. " to Sun " .. os.date("%d %b %Y", bounds[7])
end

local function render()
  local busy = next(jobs) ~= nil and (DIM .. "   GitLab and Jira counting…" .. RESET) or ""
  local head, subs = { string.rep(" ", LABEL) }, { string.rep(" ", LABEL) }
  for _, column in ipairs(columns) do
    head[#head + 1] = cell(column.head, DIM)
    subs[#subs + 1] = cell(column.sub, DIM)
  end
  local out = {
    ESC .. "[H",
    " " .. BOLD .. (mode == "week" and "Week" or "Month") .. RESET
      .. DIM .. "  " .. title() .. ", " .. period() .. RESET .. busy,
    "",
    table.concat(head) .. "  " .. cell("Total", DIM),
  }
  if mode == "week" then out[#out + 1] = table.concat(subs) end
  out[#out + 1] = ""
  for _, stat in ipairs(counts.STATS) do
    out[#out + 1] = line_of(stat)
  end
  out[#out + 1] = ""
  out[#out + 1] = DIM .. " [ ] " .. mode .. " back and forward · m " .. (mode == "week" and "month" or "week")
    .. " · r count again · q close" .. RESET
  io.write(table.concat(out, ESC .. "[K\r\n") .. ESC .. "[K" .. ESC .. "[J")
  io.flush()
end

local function refresh()
  compute_bounds()
  counts.stop(jobs)
  results = {}
  counts.count_local(bounds, results)
  jobs = counts.count_remote(bounds, results)
  render()
end

local function quit()
  counts.stop(jobs)
  io.write(ESC .. "[?25h" .. ESC .. "[?1049l")
  io.flush()
  rex.exec({ "sh", "-c", "stty sane </dev/tty" }, { timeout = 5 })
  rex.stop(0)
end

local function handle(key)
  if key == "q" then return quit() end
  if key == "[" then offset = offset - 1 end
  if key == "]" then offset = offset + 1 end
  if key == "m" then mode, offset = mode == "week" and "month" or "week", 0 end
  if key == "[" or key == "]" or key == "m" or key == "r" then refresh() end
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

assert(rex.exec.start(
  { "sh", "-c", "stty -icanon -echo min 1 </dev/tty; exec dd bs=1 </dev/tty 2>/dev/null" },
  { stdout = on_input }
))

rex.after(0.1, function()
  io.write(ESC .. "[?1049h" .. ESC .. "[?25l" .. ESC .. "[2J")
  refresh()
end)

rex.every(0.3, function()
  if counts.collect(bounds, results, jobs) then render() end
end)
