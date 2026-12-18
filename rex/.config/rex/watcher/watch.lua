local KEY = "^(%u[%u%d]*%-%d+)"
local STEPS = " · %d+ steps?$"
local ACTIONS = os.getenv("HOME") .. "/.local/state/rex-cockpit/actions/"

local ticket_keys = {}

local function open_steps(session_id)
  local file = io.open(ACTIONS .. session_id .. ".md")
  if file == nil then return 0 end
  local count = 0
  for line in file:lines() do
    if line:match("^%- %[ %] ") then count = count + 1 end
  end
  file:close()
  return count
end

local function with_steps(label, session_id)
  local count = open_steps(session_id)
  if count == 0 then return label end
  return label .. " · " .. count .. (count == 1 and " step" or " steps")
end

local function label_key(label)
  return (label or ""):match(KEY)
end

local function folder_key(session_id)
  local view = rex.session.view{ session_id = session_id }
  for _, window in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.creator_name == "com.superlogical.terminal" then
          local result = rex.block(block.block_id):pwd{}
          local path = result and result.pwd
          if path == nil then
            local process = rex.block(block.block_id):process{}
            path = process and ((process.foreground and process.foreground.cwd) or (process.child and process.child.cwd))
          end
          local folder = path and path:match("([^/]+)/?$")
          local key = label_key(folder)
          if key then return key end
        end
      end
    end
  end
end

local function keyed_label(key, label)
  local prefix = label:sub(1, #key):upper()
  if prefix == key and not label:sub(#key + 1, #key + 1):match("%d") then
    local rest = label:sub(#key + 1):gsub("^[%s%-_:]+", "")
    if rest == "" then return key end
    return key .. " " .. rest
  end
  return key .. " " .. label
end

local function remember(session)
  ticket_keys[session.session_id] = label_key(session.label)
end

for _, session in ipairs(rex.call("session.list", {}).sessions) do
  remember(session)
end

rex.on("session_created", function(_, ev)
  remember(ev.session)
end)

rex.on("session_destroyed", function(_, ev)
  ticket_keys[ev.session_id] = nil
end)

rex.on("session_label_changed", function(ctx, ev)
  local label = ev.label or ""
  local base = label:gsub(STEPS, "")
  local key = label_key(base) or ticket_keys[ctx.session_id] or folder_key(ctx.session_id)
  ticket_keys[ctx.session_id] = key
  if base == "" then return end
  local wanted = with_steps(key and keyed_label(key, base) or base, ctx.session_id)
  if wanted ~= label then
    rex.session.set_label{ session_id = ctx.session_id, label = wanted }
  end
end)

rex.every(2, function()
  for _, session in ipairs(rex.call("session.list", {}).sessions or {}) do
    local label = session.label or ""
    local base = label:gsub(STEPS, "")
    local wanted = with_steps(base, session.session_id)
    if base ~= "" and wanted ~= label then
      rex.session.set_label{ session_id = session.session_id, label = wanted }
    end
  end
end)
