local root = debug.getinfo(1, "S").source:match("^@?(.*)/today/worked_on%.lua$")
package.path = root .. "/?.lua;" .. package.path
local sources = require("today.sources")
local for_you = require("sidebar.for_you")

local offset = tonumber(rex.args.offset) or 0
local since, before = sources.day_start(offset), sources.day_start(offset + 1)
local server = for_you.jira_server()
local items, errors = {}, {}

local tickets, problem = sources.rex_tickets(since, before)
if problem then errors[#errors + 1] = problem end
for _, ticket in ipairs(tickets) do
  items[#items + 1] = { kind = "argus-ticket", key = ticket.key, title = ticket.title, detail = "done", at = ticket.at }
end

for _, session in ipairs(sources.sessions(since, before)) do
  local url = session.key and not session.key:match("^REX%-") and server ~= "" and (server .. "/browse/" .. session.key) or nil
  items[#items + 1] = {
    kind = "session", key = session.key, title = session.title, detail = session.detail, url = url, at = session.at,
  }
end

print(rex.json.encode({ date = os.date("%Y-%m-%d", since), items = items, errors = errors }))
