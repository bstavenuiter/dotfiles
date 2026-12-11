local root = debug.getinfo(1, "S").source:match("^@?(.*)/reports/statistics_view%.lua$")
package.path = root .. "/?.lua;" .. package.path
local counts = require("reports.counts")

local DAYS = 30

local ESC = "\27"
local RESET, BOLD, DIM, RED = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[31m"
local LEVELS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
local STATS = counts.STATS

local results = {}
local bounds = {}
local jobs = {}
local columns, rows = 80, 24

local function compute_bounds()
  local today = os.date("*t")
  bounds = counts.bounds({ year = today.year, month = today.month, day = today.day - DAYS + 1 }, DAYS)
end

local function chars(text)
  local n = 0
  for _ in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
  return n
end

local function pad(text, width)
  return text .. string.rep(" ", math.max(0, width - chars(text)))
end

local function total(days, last)
  local sum = 0
  for i = DAYS - last + 1, DAYS do sum = sum + days[i] end
  return sum
end

local LABEL = 17

local function day_width()
  return math.max(1, math.min(3, math.floor((columns - LABEL - 26) / DAYS)))
end

local function bar(days, color, width)
  local max = 0
  for _, n in ipairs(days) do max = math.max(max, n) end
  local out = {}
  for _, n in ipairs(days) do
    if n == 0 then
      out[#out + 1] = DIM .. string.rep("·", width) .. RESET
    else
      local level = LEVELS[math.max(1, math.ceil(n / max * #LEVELS))]
      out[#out + 1] = color .. string.rep(level, width) .. RESET
    end
  end
  return table.concat(out)
end

local function line_of(stat, width)
  local result = results[stat.id]
  local label = " " .. stat.color .. BOLD .. pad(stat.name, LABEL - 1) .. RESET
  if result == nil then
    return label .. DIM .. "counting…" .. RESET
  elseif result.error then
    return label .. RED .. result.error .. RESET
  end
  local days = result.days
  return label .. bar(days, stat.color, width)
    .. string.format("   week %s%3d%s   today %s%3d%s", stat.color, total(days, 7), RESET, stat.color, days[DAYS], RESET)
end

local function render()
  local width = day_width()
  local from = os.date("%d %b", bounds[1])
  local busy = next(jobs) ~= nil and (DIM .. "   GitLab and Jira counting…" .. RESET) or ""
  local out = {
    ESC .. "[H",
    " " .. BOLD .. "Statistics" .. RESET .. DIM .. "  last " .. DAYS .. " days, " .. from .. " to today" .. RESET .. busy,
    "",
  }
  for _, stat in ipairs(STATS) do
    out[#out + 1] = line_of(stat, width)
    out[#out + 1] = ""
  end
  local axis_width = DAYS * width
  out[#out + 1] = string.rep(" ", LABEL) .. DIM .. pad(from, axis_width - 5) .. "today" .. RESET
  out[#out + 1] = ""
  out[#out + 1] = DIM .. " r count again · q close" .. RESET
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

local function on_input(data)
  rex.after(0, function()
    for key in data:gmatch(".") do
      if key == "q" then return quit() end
      if key == "r" then refresh() end
    end
  end)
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
end)

rex.every(0.3, function()
  local resized = measure()
  if counts.collect(bounds, results, jobs) or resized then render() end
end)
