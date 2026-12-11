local HOME = os.getenv("HOME")
local REX = HOME .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
local SCRIPT = HOME .. "/.config/rex/watcher/watch.lua"
local STATE = HOME .. "/.local/state/rex-cockpit"
local PID_FILE = STATE .. "/watcher.pid"

local file = io.open(PID_FILE)
if file then
  local pid = file:read("*l")
  file:close()
  if pid and pid:match("^%d+$") then rex.exec({ "kill", pid }) end
end

rex.exec({ "mkdir", "-p", STATE })
local watcher = rex.exec.start({ "/bin/sh", "-c", 'exec "$0" do --all "$1" </dev/null >"$2" 2>&1', REX, SCRIPT, STATE .. "/watcher.log" },
  { detach = true })
if watcher then
  file = io.open(PID_FILE, "w")
  if file then
    file:write(watcher.pid, "\n")
    file:close()
  end
end
