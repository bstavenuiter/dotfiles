local root = debug.getinfo(1, "S").source:match("^@?(.*)/reports/view%.lua$")
package.path = root .. "/?.lua;" .. package.path
local day = require("today.day")
local periods = require("reports.periods")
local trend = require("reports.trend")

local ESC = "\27"
local HINT = "d/w/m/y/t day week month year trend · q close"
local MODES = { d = "day", w = "week", m = "month", y = "year", t = "trend" }

local current
local columns, height = 80, 24

local function switch(mode)
  if current then current.close() end
  current = mode == "day" and day or mode == "trend" and trend or periods
  io.write(ESC .. "[2J")
  current.open{ mode = mode, hint = HINT, columns = columns, height = height }
end

local function quit()
  current.close()
  io.write(ESC .. "[?25h" .. ESC .. "[?1049l")
  io.flush()
  rex.exec({ "sh", "-c", "stty sane </dev/tty" }, { timeout = 5 })
  rex.stop(0)
end

local function handle(sequence)
  if sequence == "q" then return quit() end
  if MODES[sequence] then return switch(MODES[sequence]) end
  current.handle(sequence)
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

measure()
io.write(ESC .. "[?1049h" .. ESC .. "[?25l")
switch("day")

rex.every(0.3, function()
  current.tick()
end)

rex.every(1, function()
  if measure() then
    io.write(ESC .. "[2J")
    current.resize(columns, height)
  end
end)
