local meta = require("meta")

local inbox_cache = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/rex-inbox/inbox.json"

local function inbox_tickets()
  local file = io.open(inbox_cache)
  if file == nil then return {} end
  local ok, cache = pcall(rex.json.decode, file:read("*a"))
  file:close()
  if not ok or type(cache) ~= "table" then return {} end

  local list = {}
  local function walk(groups)
    for _, group in pairs(groups or {}) do
      for _, row in ipairs(group.rows or {}) do
        if row.kind == "ticket" and row.reference then list[#list + 1] = row end
      end
      walk(group.groups)
    end
  end
  for _, section in ipairs(cache.sections or {}) do walk(section.groups) end
  return list
end

local function items()
  local list, seen = {}, {}
  local function add(key, title, detail)
    if seen[key] then return end
    seen[key] = true
    list[#list + 1] = { id = key, title = title, subtitle = key, detail = detail, icon = "tag" }
  end
  for _, row in ipairs(inbox_tickets()) do
    add(row.reference, row.title or row.reference, row.status)
  end
  for _, ticket in ipairs(meta.tickets(meta.repo_root())) do
    if ticket.status ~= "done" then add(ticket.key, ticket.title, ticket.status) end
  end
  return list
end

local function find_session(key)
  for _, session in ipairs(rex.call("session.list", {}).sessions) do
    local label = (session.label or ""):upper()
    if label:sub(1, #key) == key and not label:sub(#key + 1, #key + 1):match("%d") then
      return session.session_id
    end
  end
end

local function go_to(key)
  local session_id = find_session(key)
  if session_id then
    rex.client.queue("session.select", { session_id = session_id })
    return { key = key, session_id = session_id }
  end
  local result, err = rex.invoke("ticket_start", { key = key })
  if err and err:find("defines no action", 1, true) then
    error("No session for " .. key .. ", and there is no action ticket_start yet", 0)
  end
  if err then error(err, 0) end
  return result
end

rex.action{
  name     = "ticket_picker",
  title    = "Tickets…",
  category = "Tickets",
  keywords = "ticket jira rex key go session pick",
  run      = function()
    local choice, why = rex.ui.pick{
      title       = "Tickets",
      placeholder = "Filter tickets, or type a full key",
      items       = items(),
      allow_other = true,
    }
    if choice == nil then
      if why ~= "cancelled" and why ~= "busy" then error("Tickets: " .. why, 0) end
      return
    end
    local key = choice
    if type(choice) == "table" then
      key = (choice.text or ""):gsub("^%s+", ""):gsub("%s+$", ""):upper()
      if not key:match("^%u[%u%d]*%-%d+$") then
        error("Not a ticket key: " .. (choice.text or ""), 0)
      end
    end
    return go_to(key)
  end,
}

rex.bind("cmd+k", "ticket_picker")
