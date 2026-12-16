local counts = require("reports.counts")

local M = {}

local ESC = "\27"
local RESET, BOLD, DIM, RED = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[31m"
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local LINES = { "mrs_merged", "mrs_opened", "jira_done", "sessions_done" }
local WEEKS, SHIFT, LABEL = 26, 4, 17
local DOTS = { { 0x01, 0x02, 0x04, 0x40 }, { 0x08, 0x10, 0x20, 0x80 } }

local offset = 0
local hint = ""
local width, height = 80, 24
local results = {}
local bounds = {}
local jobs = {}

local function compute_bounds()
  local today = os.date("*t")
  local since_monday = (today.wday + 5) % 7
  local first = today.day - since_monday - 7 * WEEKS + 7 * SHIFT * offset
  bounds = counts.bounds({ year = today.year, month = today.month, day = first }, 7 * WEEKS)
end

local function stat_of(id)
  for _, stat in ipairs(counts.STATS) do
    if stat.id == id then return stat end
  end
end

local function weekly(days)
  local values = {}
  for week = 1, WEEKS do
    local n = 0
    for i = 7 * (week - 1) + 1, 7 * week do n = n + days[i] end
    values[week] = n
  end
  return values
end

local function x_of(week, dots)
  return WEEKS == 1 and 0 or math.floor((week - 1) * (dots - 1) / (WEEKS - 1) + 0.5)
end

local function braille(bits)
  return string.char(0xE2, 0xA0 + math.floor(bits / 64), 0x80 + bits % 64)
end

local function chart(values, chars, rows)
  local dots_x, dots_y = chars * 2, rows * 4
  local max = 0
  for _, n in ipairs(values) do max = math.max(max, n) end
  local cells = {}
  local function plot(x, y)
    local key = math.floor(y / 4) * chars + math.floor(x / 2)
    cells[key] = cells[key] or {}
    cells[key][DOTS[x % 2 + 1][y % 4 + 1]] = true
  end
  local function y_of(n)
    return dots_y - 1 - (max == 0 and 0 or math.floor(n / max * (dots_y - 1) + 0.5))
  end
  for week = 1, WEEKS do
    local x0, y0 = x_of(week, dots_x), y_of(values[week])
    local x1, y1 = x0, y0
    if week < WEEKS then x1, y1 = x_of(week + 1, dots_x), y_of(values[week + 1]) end
    local steps = math.max(math.abs(x1 - x0), math.abs(y1 - y0), 1)
    for s = 0, steps do
      plot(math.floor(x0 + (x1 - x0) * s / steps + 0.5), math.floor(y0 + (y1 - y0) * s / steps + 0.5))
    end
  end
  local lines = {}
  for row = 0, rows - 1 do
    local out = {}
    for column = 0, chars - 1 do
      local bits = 0
      for bit in pairs(cells[row * chars + column] or {}) do bits = bits + bit end
      out[#out + 1] = bits == 0 and " " or braille(bits)
    end
    lines[#lines + 1] = table.concat(out)
  end
  return lines, max
end

local function pad(text, length)
  return text .. string.rep(" ", length - #text)
end

local function axis(chars)
  local out, last = {}, -1
  for week = 1, WEEKS do
    local monday = os.date("*t", bounds[7 * (week - 1) + 1])
    local previous = week > 1 and os.date("*t", bounds[7 * (week - 2) + 1]) or nil
    local at = math.min(math.floor(x_of(week, chars * 2) / 2), chars - 3)
    if (previous == nil or previous.month ~= monday.month) and at > last then
      out[#out + 1] = string.rep(" ", at - last - 1) .. MONTHS[monday.month]
      last = at + 2
    end
  end
  return table.concat(out)
end

local function section(id, chars, rows)
  local stat = stat_of(id)
  local result = results[id]
  local name = " " .. stat.color .. BOLD .. pad(stat.name, LABEL - 1) .. RESET
  local lines = {}
  if result == nil or result.error then
    lines[1] = name .. (result and (RED .. result.error) or (DIM .. "counting…")) .. RESET
    for row = 2, rows do lines[row] = "" end
    return lines
  end
  local values = weekly(result.days)
  local graph, max = chart(values, chars, rows)
  local sum = 0
  for _, n in ipairs(values) do sum = sum + n end
  local side = {
    name,
    " " .. DIM .. pad("max " .. max .. "/wk", LABEL - 1) .. RESET,
    " " .. DIM .. pad(string.format("avg %.1f/wk", sum / WEEKS), LABEL - 1) .. RESET,
  }
  for row = 1, rows do
    lines[row] = (side[row] or string.rep(" ", LABEL)) .. stat.color .. graph[row] .. RESET
  end
  return lines
end

local function title()
  if offset == 0 then return "the last " .. WEEKS .. " full weeks" end
  return WEEKS .. " full weeks, " .. (-offset * SHIFT) .. " weeks earlier"
end

local function render()
  local chars = math.max(WEEKS, width - LABEL - 2)
  local rows = math.max(2, math.min(6, math.floor((height - 6) / #LINES) - 1))
  local busy = next(jobs) ~= nil and (DIM .. "   GitLab and Jira counting…" .. RESET) or ""
  local out = {
    ESC .. "[H",
    " " .. BOLD .. "Trend" .. RESET .. DIM .. "  " .. title() .. ", Mon " .. os.date("%d %b %Y", bounds[1])
      .. " to Sun " .. os.date("%d %b %Y", bounds[#bounds - 1]) .. RESET .. busy,
    "",
  }
  for _, id in ipairs(LINES) do
    for _, line in ipairs(section(id, chars, rows)) do out[#out + 1] = line end
    out[#out + 1] = ""
  end
  out[#out] = string.rep(" ", LABEL) .. DIM .. axis(chars) .. RESET
  out[#out + 1] = ""
  out[#out + 1] = DIM .. " [ ] " .. SHIFT .. " weeks · r count again · " .. hint .. RESET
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

function M.open(opts)
  offset, hint, width, height = 0, opts.hint, opts.columns, opts.height
  refresh()
end

function M.handle(key)
  if key == "[" then offset = offset - 1 end
  if key == "]" and offset < 0 then offset = offset + 1 end
  if key == "[" or key == "]" or key == "r" then refresh() end
end

function M.tick()
  if counts.collect(bounds, results, jobs) then render() end
end

function M.resize(new_width, new_height)
  width, height = new_width, new_height
  render()
end

function M.close()
  counts.stop(jobs)
  jobs = {}
end

return M
