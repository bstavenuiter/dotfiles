local root = debug.getinfo(1, "S").source:match("^@?(.*)/reports/week_view%.lua$")
package.path = root .. "/?.lua;" .. package.path
local counts = require("reports.counts")

local ESC = "\27"
local RESET, BOLD, DIM, RED = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[31m"
local DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local LABEL, CELL = 17, 6

local offset = 0
local results = {}
local bounds = {}
local jobs = {}

local function compute_bounds()
  local today = os.date("*t")
  local since_monday = (today.wday + 5) % 7
  bounds = counts.bounds({ year = today.year, month = today.month, day = today.day - since_monday + 7 * offset }, 7)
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
  for _, n in ipairs(result.days) do
    sum = sum + n
    out[#out + 1] = n == 0 and cell("·", DIM) or cell(tostring(n), stat.color)
  end
  out[#out + 1] = "  " .. cell(tostring(sum), stat.color .. BOLD)
  return table.concat(out)
end

local function title()
  if offset == 0 then return "this week" end
  if offset == -1 then return "last week" end
  return offset < 0 and (-offset .. " weeks ago") or (offset .. " weeks ahead")
end

local function render()
  local first, last = bounds[1], bounds[7]
  local busy = next(jobs) ~= nil and (DIM .. "   GitLab and Jira counting…" .. RESET) or ""
  local head, dates = { string.rep(" ", LABEL) }, { string.rep(" ", LABEL) }
  for i, day in ipairs(DAYS) do
    head[#head + 1] = cell(day, DIM)
    dates[#dates + 1] = cell(tostring(os.date("*t", bounds[i]).day), DIM)
  end
  local out = {
    ESC .. "[H",
    " " .. BOLD .. "Week" .. RESET
      .. DIM .. "  " .. title() .. ", Mon " .. os.date("%d %b", first) .. " to Sun " .. os.date("%d %b %Y", last)
      .. RESET .. busy,
    "",
    table.concat(head) .. "  " .. cell("Total", DIM),
    table.concat(dates),
    "",
  }
  for _, stat in ipairs(counts.STATS) do
    out[#out + 1] = line_of(stat)
  end
  out[#out + 1] = ""
  out[#out + 1] = DIM .. " [ ] week back and forward · r count again · q close" .. RESET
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
  if key == "[" or key == "]" or key == "r" then refresh() end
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
