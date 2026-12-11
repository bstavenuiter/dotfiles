local TERMINAL = "com.superlogical.terminal"

local function waiting(session_id)
  if rex.call("session.attach", { session_id = session_id }) == nil then return false end
  local listed = rex.call("session.list_blocks", { session_id = session_id })
  for _, block in ipairs((listed and listed.blocks) or {}) do
    if block.creator_name == TERMINAL and block.block_id then
      local status = rex.block.call(TERMINAL, "program_status", { session_id = session_id, block_id = block.block_id })
      for _, record in ipairs((status and status.records) or {}) do
        if record.state == "blocked" or record.state == "done" then return true end
      end
    end
  end
  return false
end

rex.action{
  name     = "next_waiting_session",
  title    = "Next Waiting Session",
  category = "Sessions",
  keywords = "blocked done agent claude attention next jump",
  run      = function(ctx)
    local sessions = rex.call("session.list", {}).sessions or {}
    local current = 0
    for i, session in ipairs(sessions) do
      if session.session_id == ctx.session_id then current = i end
    end
    for step = 1, current == 0 and #sessions or #sessions - 1 do
      local session = sessions[(current + step - 1) % #sessions + 1]
      if waiting(session.session_id) then
        rex.client.queue("session.select", { session_id = session.session_id })
        return { session_id = session.session_id, label = session.label }
      end
    end
  end,
}

rex.bind("cmd+j", "next_waiting_session")
