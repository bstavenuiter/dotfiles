local KEY = "^(%u[%u%d]*%-%d+)"

local ticket_keys = {}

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
          local folder = result and result.pwd and result.pwd:match("([^/]+)/?$")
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
  local key = label_key(label) or ticket_keys[ctx.session_id] or folder_key(ctx.session_id)
  ticket_keys[ctx.session_id] = key
  if key == nil or label == "" then return end
  local wanted = keyed_label(key, label)
  if wanted ~= label then
    rex.session.set_label{ session_id = ctx.session_id, label = wanted }
  end
end)
