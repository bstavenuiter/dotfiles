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

local function count_answers(open, answers)
  local count = 0
  for i in ipairs(open) do
    if answers[i] then count = count + 1 end
  end
  return count
end

local function next_unanswered(open, answers, after)
  for step = 1, #open do
    local i = (after + step - 1) % #open + 1
    if answers[i] == nil then return i end
  end
end

local function ask_answers(open, answers, first)
  local i = first
  while i do
    local step = open[i]
    local answer = rex.ui.input{ title = step.text, value = answers[i], confirm = "Save answer",
      placeholder = step.detail and step.detail:gsub("^%s+", "") or "Your answer" }
    if answer == nil then return end
    answers[i] = answer:match("%S") and answer or nil
    if answers[i] == nil then return end
    i = next_unanswered(open, answers, i)
  end
end

local function pick_question(open, answers, can_go_back)
  while true do
    local count = count_answers(open, answers)
    local choices = {}
    for i, step in ipairs(open) do
      choices[#choices + 1] = { id = tostring(i), title = step.text, detail = answers[i] and "answered" or nil,
        subtitle = answers[i] and ("Answer: " .. answers[i]) or "Choose to answer" }
    end
    local send = { id = "send", title = "Send " .. count .. (count == 1 and " answer" or " answers") .. " to Claude",
      subtitle = count == 0 and "Answer a question first" or nil }
    if count > 0 then table.insert(choices, 1, send) else choices[#choices + 1] = send end
    if can_go_back then choices[#choices + 1] = { id = "back", title = "Back to the steps" } end
    local choice, why = rex.ui.pick{ title = "Answer Claude's questions", items = choices }
    if choice == nil then return nil, why end
    if choice == "back" or (choice == "send" and count > 0) then return choice end
    if choice ~= "send" then ask_answers(open, answers, tonumber(choice)) end
  end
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

    local items, open = {}, {}
    for i, step in ipairs(steps) do
      if step.question then
        open[#open + 1] = step
      else
        items[#items + 1] = { id = tostring(i), title = step.text, selected = step.done,
          subtitle = step.detail and step.detail:gsub("^%s+", ""):gsub("\n%s*", " · ") }
      end
    end

    local answers, ticked, why = {}, {}, nil
    local phase = #items > 0 and "steps" or "questions"
    while true do
      if phase == "steps" then
        for _, item in ipairs(items) do item.selected = steps[tonumber(item.id)].done end
        ticked, why = rex.ui.pick{ title = "Tick off the steps you did", items = items, multiple = true,
          confirm = #open > 0 and "Tick off, then answer questions" or "Tick off" }
        if ticked == nil then return cancelled(why) end
        local done = {}
        for _, id in ipairs(ticked) do done[tonumber(id)] = true end
        for i, step in ipairs(steps) do
          if not step.question then step.done = done[i] == true end
        end
        write_steps(path, header, steps)
        if #open == 0 then return { ticked = #ticked } end
        phase = "questions"
      else
        if claude_at_prompt(ctx.session_id) == nil then
          error("Action list: Claude is not at its prompt, so its questions cannot be answered now", 0)
        end
        local choice
        choice, why = pick_question(open, answers, #items > 0)
        if choice == nil then return cancelled(why) end
        if choice == "send" then break end
        phase = "steps"
      end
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
