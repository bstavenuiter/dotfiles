local M = {}

local function start(argv)
  local handle, err = rex.exec.start(argv, { timeout = 60 })
  return { handle = handle, err = err, name = argv[1] }
end

local function finish(job)
  if job.handle == nil then
    return nil, job.name .. ": " .. tostring(job.err)
  end
  local r = job.handle:wait()
  if r.ok then
    return r.stdout
  end
  local output = r.stderr ~= "" and r.stderr or r.stdout
  return nil, output:match("([^\n]+)\n*$") or (job.name .. " failed")
end

local function gitlab(path)
  return start({ "glab", "api", path })
end

local function decode(text, err)
  if text == nil then
    return nil, err
  end
  local value = rex.json.decode(text:match("[%[{].*") or "")
  if value == nil then
    return nil, "unreadable answer"
  end
  return value
end

local function jira_tickets(jql)
  return start({
    "jira", "issue", "list", "-q", jql, "--plain", "--no-headers",
    "--delimiter", "|", "--columns", "key,status,summary", "--paginate", "0:100",
  })
end

local function key_in(text)
  local from = 1
  while true do
    local s, e, key = text:find("([A-Z][A-Z0-9]*%-%d+)", from)
    if s == nil then
      return nil
    end
    local before, after = text:sub(s - 1, s - 1), text:sub(e + 1, e + 1)
    if not before:match("[%w]") and not after:match("[%w]") then
      return key
    end
    from = s + 1
  end
end

M.key_in = key_in

local function parse_tickets(out, err)
  if out == nil then
    if err and err:find("No result found", 1, true) then
      return {}
    end
    return nil, err
  end
  local tickets = {}
  for line in out:gmatch("[^\n]+") do
    local key, status, summary = line:match("^%s*([^|]-)%s*|%s*([^|]-)%s*|%s*(.-)%s*$")
    if key and key_in(key) == key then
      tickets[#tickets + 1] = { key = key, status = status, summary = summary }
    end
  end
  return tickets
end

local function parse_sprints(out)
  local active, next_sprint, next_start = {}, nil, nil
  for line in out:gmatch("[^\n]+") do
    local cells = {}
    for cell in line:gmatch("[^\t]+") do
      local trimmed = cell:match("^%s*(.-)%s*$")
      if trimmed ~= "" then
        cells[#cells + 1] = trimmed
      end
    end
    local id, name, starts, state = cells[1], cells[2], cells[3], cells[4]
    if #cells == 4 and tonumber(id) then
      local sprint = { id = id, name = name, active = state == "active" }
      if state == "active" then
        active[#active + 1] = sprint
      elseif state == "future" and (next_start == nil or starts < next_start) then
        next_sprint, next_start = sprint, starts
      end
    end
  end
  if next_sprint then
    active[#active + 1] = next_sprint
  end
  return active
end

local function jira_config()
  local path = os.getenv("JIRA_CONFIG_FILE") or (os.getenv("HOME") .. "/.config/.jira/.config.yml")
  local file = io.open(path)
  if file == nil then
    return ""
  end
  local text = file:read("*a")
  file:close()
  return text
end

local function jira_server(config)
  local server = config:match("\nserver:%s*([^\n]+)") or config:match("^server:%s*([^\n]+)") or ""
  return (server:gsub('^"', ""):gsub('"%s*$', ""):gsub("/+$", ""))
end

local function jira_project(config)
  local block = config:match("\nproject:%s*\n(.-)\n%S") or config:match("\nproject:%s*\n(.*)$") or ""
  local key = block:match("key:%s*([^\n]+)") or ""
  return (key:gsub('"', ""):gsub("%s+$", ""))
end

function M.rank(status)
  local s = status:lower()
  if s:find("progress", 1, true) or s:find("review", 1, true) then
    return 0
  elseif s:find("hold", 1, true) or s:find("blocked", 1, true) then
    return 1
  end
  return 2
end

local function project(key)
  return key:match("^([^-]+)") or key
end

local function number(key)
  return tonumber(key:match("(%d+)$")) or 0
end

local function by_rank_then_number(a, b)
  local ra, rb = M.rank(a.status), M.rank(b.status)
  if ra ~= rb then
    return ra < rb
  end
  return number(a.key) < number(b.key)
end

local function reference(mr)
  return mr.references.full:match("([^/]+)$") or mr.references.full
end

local function mr_row(mr, status, nested)
  return {
    kind = "mr",
    reference = reference(mr),
    status = status,
    title = mr.title,
    nested = nested,
    draft = mr.draft == true,
    url = mr.web_url,
  }
end

local function review_section(mrs, err)
  if mrs == nil then
    return { title = "Review", summary = "GitLab: " .. err, count = "", review = 0, groups = {} }
  end
  local rows = {}
  for _, mr in ipairs(mrs) do
    rows[#rows + 1] = mr_row(mr, mr.author.username, false)
  end
  return {
    title = "Review",
    summary = #rows .. " for you",
    count = #rows > 0 and (#rows .. " to review") or "",
    review = #rows,
    groups = { { title = "", rows = rows, groups = {} } },
  }
end

local function work_sections(mine, jira_error, mrs, gitlab_error, server)
  mine = mine or { sprints = {}, others = {} }
  mrs = mrs or {}
  for _, entry in ipairs(mine.sprints) do
    table.sort(entry.tickets, by_rank_then_number)
  end
  table.sort(mine.others, by_rank_then_number)

  local tickets, projects, seen = {}, {}, {}
  local function collect(list)
    for _, t in ipairs(list) do
      tickets[#tickets + 1] = t
      local p = project(t.key)
      if not seen[p] then
        seen[p] = true
        projects[#projects + 1] = p
      end
    end
  end
  for _, entry in ipairs(mine.sprints) do
    collect(entry.tickets)
  end
  collect(mine.others)
  table.sort(projects)

  local in_progress = 0
  for _, t in ipairs(tickets) do
    if M.rank(t.status) == 0 then
      in_progress = in_progress + 1
    end
  end

  local linked = 0
  local function rows_of(list, p)
    local rows = {}
    for _, t in ipairs(list) do
      if project(t.key) == p then
        rows[#rows + 1] = {
          kind = "ticket",
          reference = t.key,
          status = t.status:lower(),
          title = t.summary,
          nested = false,
          url = server .. "/browse/" .. t.key,
        }
        for _, mr in ipairs(mrs) do
          if key_in(mr.title) == t.key then
            linked = linked + 1
            rows[#rows + 1] = mr_row(mr, mr.draft and "draft" or "open", true)
          end
        end
      end
    end
    return rows
  end

  local groups = {}
  for _, p in ipairs(projects) do
    local group = { title = p, rows = rows_of(mine.others, p), groups = {} }
    for _, entry in ipairs(mine.sprints) do
      local rows = rows_of(entry.tickets, p)
      if #rows > 0 then
        local state = entry.sprint.active and "active" or "next"
        group.groups[#group.groups + 1] = { title = entry.sprint.name .. " · " .. state, rows = rows, groups = {} }
      end
    end
    groups[#groups + 1] = group
  end

  local work = {
    title = "Work",
    summary = jira_error and ("Jira: " .. jira_error)
      or string.format("%d tickets · %d in progress · %d MRs", #tickets, in_progress, linked),
    count = #tickets > 0 and (#tickets .. " tickets") or "",
    groups = groups,
  }

  local keys = {}
  for _, t in ipairs(tickets) do
    keys[t.key] = true
  end
  local ready, drafts = {}, {}
  for _, mr in ipairs(mrs) do
    local key = key_in(mr.title)
    if key == nil or not keys[key] then
      local list = mr.draft and drafts or ready
      list[#list + 1] = mr_row(mr, "", false)
    end
  end
  local other_groups = {}
  if #ready > 0 then
    other_groups[#other_groups + 1] = { title = "waiting for review · " .. #ready, rows = ready, groups = {} }
  end
  if #drafts > 0 then
    other_groups[#other_groups + 1] = { title = "draft · " .. #drafts, rows = drafts, groups = {} }
  end
  local other_count = #ready + #drafts
  local other = {
    title = "Other MRs",
    summary = gitlab_error and ("GitLab: " .. gitlab_error) or (other_count .. " without an assigned ticket"),
    count = other_count > 0 and (other_count .. " other MRs") or "",
    groups = other_groups,
  }
  return work, other
end

local function my_tickets(board)
  local sprint_list = start({
    "jira", "sprint", "list", "--table", "--plain", "--no-headers",
    "--state", "future,active", "--columns", "id,name,start,state",
  })
  local others = board ~= "" and jira_tickets(
    "assignee = currentUser() AND statusCategory != Done AND project != " .. board
  ) or nil

  local out, err = finish(sprint_list)
  if out == nil then
    return nil, err
  end
  local sprints = parse_sprints(out)
  local jobs = {}
  for i, sprint in ipairs(sprints) do
    jobs[i] = jira_tickets("assignee = currentUser() AND statusCategory != Done AND sprint = " .. sprint.id)
  end

  local result = { sprints = {}, others = {} }
  for i, sprint in ipairs(sprints) do
    local tickets, terr = parse_tickets(finish(jobs[i]))
    if tickets == nil then
      return nil, terr
    end
    result.sprints[i] = { sprint = sprint, tickets = tickets }
  end
  if others then
    local tickets, terr = parse_tickets(finish(others))
    if tickets == nil then
      return nil, terr
    end
    result.others = tickets
  end
  return result
end

function M.fetch()
  local config = jira_config()
  local me = gitlab("user")
  local mine = gitlab("merge_requests?scope=created_by_me&state=opened&per_page=100")

  local user, user_err = decode(finish(me))
  local review_job = user and gitlab(
    "merge_requests?scope=all&state=opened&per_page=100&reviewer_username=" .. user.username
  )

  local tickets, jira_error = my_tickets(jira_project(config))
  local mrs, gitlab_error = decode(finish(mine))
  local review, review_err
  if review_job then
    review, review_err = decode(finish(review_job))
  else
    review_err = user_err
  end

  local work, other = work_sections(tickets, jira_error, mrs, gitlab_error, jira_server(config))
  return { at = os.time(), sections = { review_section(review, review_err), work, other } }
end

return M
