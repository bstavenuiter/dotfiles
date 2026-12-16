local counts = require("reports.counts")

local M = {}

local ESC = "\27"
local RESET, BOLD, DIM, RED = ESC .. "[0m", ESC .. "[1m", ESC .. "[2m", ESC .. "[31m"
local DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local MONTHS = { "January", "February", "March", "April", "May", "June",
  "July", "August", "September", "October", "November", "December" }
local NAMES = { week = "Week", month = "Month", year = "Year" }
local LEVELS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
local LABEL, CELL = 17, 6

local mode = "week"
local offset = 0
local hint = ""
local results = {}
local bounds = {}
local columns = {}
local jobs = {}
local width = 80
local cell_width, with_graph = CELL, true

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

local function year_columns()
  local year = os.date("*t").year + offset
  columns = {}
  local from = 1
  for month = 1, 12 do
    local to = from - 1 + os.date("*t", os.time({ year = year, month = month + 1, day = 0, hour = 0 })).day
    columns[month] = { head = MONTHS[month]:sub(1, 3), sub = "", from = from, to = to }
    from = to + 1
  end
  bounds = counts.bounds({ year = year, month = 1, day = 1 }, from - 1)
end

local function compute_bounds()
  if mode == "week" then week_columns()
  elseif mode == "month" then month_columns()
  else year_columns() end
end

local function fit_cells()
  local count = #columns
  cell_width = math.max(4, math.min(CELL, math.floor((width - LABEL - 5 - count) / (count + 1))))
  with_graph = LABEL + (count + 1) * cell_width + 5 + count <= width
end

local function cell(text, color)
  local length = select(2, text:gsub("[^\128-\191]", ""))
  return string.rep(" ", cell_width - length) .. (color or "") .. text .. RESET
end

local function graph(values, color)
  local max = 0
  for _, n in ipairs(values) do max = math.max(max, n) end
  local out = {}
  for _, n in ipairs(values) do
    out[#out + 1] = n == 0 and (DIM .. "·" .. RESET) or (color .. LEVELS[math.max(1, math.ceil(n / max * #LEVELS))] .. RESET)
  end
  return table.concat(out)
end

local function line_of(stat)
  local result = results[stat.id]
  local label = " " .. stat.color .. BOLD .. stat.name .. string.rep(" ", LABEL - 1 - #stat.name) .. RESET
  if result == nil then
    return label .. DIM .. "counting…" .. RESET
  elseif result.error then
    return label .. RED .. result.error .. RESET
  end
  local out, values, sum = { label }, {}, 0
  for _, column in ipairs(columns) do
    local n = 0
    for i = column.from, column.to do n = n + result.days[i] end
    sum = sum + n
    values[#values + 1] = n
    out[#out + 1] = n == 0 and cell("·", DIM) or cell(tostring(n), stat.color)
  end
  out[#out + 1] = "  " .. cell(tostring(sum), stat.color .. BOLD)
  if with_graph then out[#out + 1] = "   " .. graph(values, stat.color) end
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
  if mode == "year" then return tostring(first.year) end
  if mode == "month" then return MONTHS[first.month] .. " " .. first.year end
  return "Mon " .. os.date("%d %b", bounds[1]) .. " to Sun " .. os.date("%d %b %Y", bounds[7])
end

local function render()
  fit_cells()
  local busy = next(jobs) ~= nil and (DIM .. "   GitLab and Jira counting…" .. RESET) or ""
  local head, subs = { string.rep(" ", LABEL) }, { string.rep(" ", LABEL) }
  for _, column in ipairs(columns) do
    head[#head + 1] = cell(column.head, DIM)
    subs[#subs + 1] = cell(column.sub, DIM)
  end
  local out = {
    ESC .. "[H",
    " " .. BOLD .. NAMES[mode] .. RESET .. DIM .. "  " .. title() .. ", " .. period() .. RESET .. busy,
    "",
    table.concat(head) .. "  " .. cell("Total", DIM),
  }
  if mode == "week" then out[#out + 1] = table.concat(subs) end
  out[#out + 1] = ""
  for _, stat in ipairs(counts.STATS) do
    out[#out + 1] = line_of(stat)
  end
  out[#out + 1] = ""
  out[#out + 1] = DIM .. " [ ] " .. mode .. " · r count again · " .. hint .. RESET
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
  mode, offset, hint, width = opts.mode, 0, opts.hint, opts.columns
  refresh()
end

function M.handle(key)
  if key == "[" then offset = offset - 1 end
  if key == "]" then offset = offset + 1 end
  if key == "[" or key == "]" or key == "r" then refresh() end
end

function M.tick()
  if counts.collect(bounds, results, jobs) then render() end
end

function M.resize(new_width)
  width = new_width
  render()
end

function M.close()
  counts.stop(jobs)
  jobs = {}
end

return M
