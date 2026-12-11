local TERMINAL = "com.superlogical.terminal"
local DIR = os.getenv("HOME") .. "/.local/state/rex-cockpit/actions/"

local function read_steps(path)
  local file = io.open(path)
  if file == nil then return {}, {} end
  local header, steps = {}, {}
  for line in file:lines() do
    local mark, text = line:match("^%- %[([ xX])%] (.*)$")
    if mark then
      local question = text:match("^%?%s*(.*)$")
      steps[#steps + 1] = { done = mark ~= " ", text = question or text, question = question ~= nil, raw = text }
    elseif #steps > 0 and line:match("^%s+%S") then
      local step = steps[#steps]
      step.detail = step.detail and (step.detail .. "\n" .. line) or line
    elseif #steps == 0 then
      header[#header + 1] = line
    end
  end
  file:close()
  return header, steps
end

local function write_steps(path, header, steps)
  local lines = {}
  for _, line in ipairs(header) do lines[#lines + 1] = line end
  for _, step in ipairs(steps) do
    lines[#lines + 1] = "- [" .. (step.done and "x" or " ") .. "] " .. step.raw
    if step.detail then lines[#lines + 1] = step.detail end
  end
  local file = io.open(path .. ".tmp", "w")
  if file == nil then error("Action list: cannot write " .. path, 0) end
  file:write(table.concat(lines, "\n"), "\n")
  file:close()
  os.rename(path .. ".tmp", path)
end

local function claude_at_prompt(session_id)
  local listed = rex.call("session.list_blocks", { session_id = session_id })
  for _, block in ipairs((listed and listed.blocks) or {}) do
    if block.creator_name == TERMINAL and block.block_id then
      local status = rex.block.call(TERMINAL, "program_status", { session_id = session_id, block_id = block.block_id })
      for _, record in ipairs((status and status.records) or {}) do
        if record.effective_app == "claude-code" and (record.state == "idle" or record.state == "done") then
          return block.block_id
        end
      end
    end
  end
end

local function cancelled(why)
  if why ~= "cancelled" and why ~= "busy" then error("Action list: " .. tostring(why), 0) end
end

rex.action{
  name     = "action_list",
  title    = "Action List…",
  category = "Sessions",
  keywords = "action list steps questions claude answer todo tick",
  run      = function(ctx)
    local path = DIR .. ctx.session_id .. ".md"
    local header, steps = read_steps(path)
    if #steps == 0 then error("Action list: no steps wait on you in this session", 0) end

    local items = {}
    for i, step in ipairs(steps) do
      items[i] = { id = tostring(i), title = (step.question and "? " or "") .. step.text,
        subtitle = step.detail and step.detail:gsub("^%s+", ""):gsub("\n%s*", " · "), selected = step.done }
    end
    local questions = false
    for _, step in ipairs(steps) do questions = questions or (step.question and not step.done) end
    local ticked, why = rex.ui.pick{ title = "Tick off the steps you did", items = items, multiple = true,
      confirm = questions and "Tick off, then answer questions" or "Tick off" }
    if ticked == nil then return cancelled(why) end
    local done = {}
    for _, id in ipairs(ticked) do done[tonumber(id)] = true end
    for i, step in ipairs(steps) do step.done = done[i] == true end
    write_steps(path, header, steps)

    local open = {}
    for _, step in ipairs(steps) do
      if not step.done and step.question then open[#open + 1] = step end
    end
    if #open == 0 then return { ticked = #ticked } end
    if claude_at_prompt(ctx.session_id) == nil then
      return { ticked = #ticked, note = "Claude is not at its prompt, so no answers were asked" }
    end

    local answers = {}
    while true do
      local count = 0
      local choices = {}
      for i, step in ipairs(open) do
        if answers[i] then count = count + 1 end
        choices[#choices + 1] = { id = tostring(i), title = step.text, detail = answers[i] and "answered" or nil,
          subtitle = answers[i] and ("Answer: " .. answers[i]) or "Choose to answer" }
      end
      if count > 0 then
        table.insert(choices, 1, { id = "send", title = "Send " .. count .. (count == 1 and " answer" or " answers")
          .. " to Claude", detail = "send" })
      end
      local choice
      choice, why = rex.ui.pick{ title = "Answer Claude's questions", items = choices }
      if choice == nil then return cancelled(why) end
      if choice == "send" then break end
      local step = open[tonumber(choice)]
      local answer
      answer, why = rex.ui.input{ title = step.text, value = answers[tonumber(choice)],
        placeholder = step.detail and step.detail:gsub("^%s+", "") or "Your answer", confirm = "Save answer" }
      if answer ~= nil then answers[tonumber(choice)] = answer:match("%S") and answer or nil end
    end
    local message = {}
    for i, step in ipairs(open) do
      if answers[i] then message[#message + 1] = "Q: " .. step.text .. "\nA: " .. answers[i] end
    end

    local block_id = claude_at_prompt(ctx.session_id)
    if block_id == nil then error("Action list: Claude is not at its prompt; the answers were not sent", 0) end
    local _, err = rex.block.call(TERMINAL, "input", { session_id = ctx.session_id, block_id = block_id,
      parts = { { paste = table.concat(message, "\n\n") }, { key = "enter" } } })
    if err then error("Action list: " .. tostring(err), 0) end
    return { ticked = #ticked, answered = #message }
  end,
}

rex.bind("cmd+shift+a", "action_list")
